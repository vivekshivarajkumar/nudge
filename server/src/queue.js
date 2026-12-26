import { createHash } from 'node:crypto';

// Pseudonyms only. Someone who knows the public IDs can still test a pair.
const tag = (...parts) => createHash('sha256').update(JSON.stringify(parts)).digest('hex');
const mailbox = id => tag('mailbox', id);
const hour = 3600000;

/**
 * Messages wait here, still encrypted, until the phone confirms them.
 * `sql(query, ...values)` runs one statement and returns its rows.
 */
export class Queue {
  constructor(sql, { maxQueue, queueDays }) {
    this.sql = sql;
    this.max = maxQueue;
    this.ttl = queueDays * 86_400_000;
    sql(`CREATE TABLE IF NOT EXISTS queue (
      seq INTEGER PRIMARY KEY AUTOINCREMENT,
      owner TEXT NOT NULL, sender TEXT NOT NULL, mid TEXT NOT NULL,
      body TEXT NOT NULL, at INTEGER NOT NULL,
      UNIQUE (owner, sender, mid)
    )`);
    // Migrate existing mailboxes without changing delivery sequence numbers.
    for (;;) {
      const rows = sql('SELECT seq, owner, sender, mid, at FROM queue WHERE length(owner) = 72 LIMIT 100');
      if (!rows.length) break;
      for (const { seq, owner, sender, mid, at } of rows) {
        sql('UPDATE queue SET owner = ?, sender = ?, mid = ?, at = ? WHERE seq = ?',
          mailbox(owner), tag(owner, sender), tag(owner, sender, mid), Math.floor(at / hour) * hour, seq);
      }
    }
  }
  /**
   * Returns the row, or null when there is no room. Safe to retry. One sender
   * may only fill a fifth of a queue, so a flood cannot block everyone else.
   */
  add(owner, sender, mid, body) {
    mid = tag(owner, sender, mid);
    sender = tag(owner, sender);
    owner = mailbox(owner);
    const [old] = this.sql(
      'SELECT seq FROM queue WHERE owner = ? AND sender = ? AND mid = ?', owner, sender, mid,
    );
    if (old) return { seq: Number(old.seq), sender, mid, body, repeat: true };
    const [all] = this.sql('SELECT COUNT(*) AS n FROM queue WHERE owner = ?', owner);
    if (all.n >= this.max) return null;
    const [own] = this.sql(
      'SELECT COUNT(*) AS n FROM queue WHERE owner = ? AND sender = ?', owner, sender,
    );
    if (own.n >= Math.ceil(this.max / 5)) return null;
    const [row] = this.sql(
      'INSERT INTO queue (owner, sender, mid, body, at) VALUES (?, ?, ?, ?, ?) RETURNING seq',
      owner, sender, mid, body, Math.floor(Date.now() / hour) * hour,
    );
    return { seq: Number(row.seq), sender, mid, body };
  }
  after(owner, seq) {
    return this.sql(
      'SELECT * FROM queue WHERE owner = ? AND seq > ? ORDER BY seq LIMIT 100', mailbox(owner), seq,
    );
  }
  /** Sent up to `seq` but not confirmed yet. */
  unconfirmed(owner, seq) {
    return this.sql('SELECT seq FROM queue WHERE owner = ? AND seq <= ?', mailbox(owner), seq).map((r) =>
      Number(r.seq),
    );
  }
  ack(owner, seq) {
    this.sql('DELETE FROM queue WHERE owner = ? AND seq = ?', mailbox(owner), seq);
  }
  sweep() {
    this.sql('DELETE FROM queue WHERE at < ?', Date.now() - this.ttl);
  }
  get empty() {
    return this.sql('SELECT 1 FROM queue LIMIT 1').length === 0;
  }
}
