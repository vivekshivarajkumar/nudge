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
  }
  /**
   * Returns the row, or null when there is no room. Safe to retry. One sender
   * may only fill a fifth of a queue, so a flood cannot block everyone else.
   */
  add(owner, sender, mid, body) {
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
      owner, sender, mid, body, Date.now(),
    );
    return { seq: Number(row.seq), sender, mid, body };
  }
  after(owner, seq) {
    return this.sql(
      'SELECT * FROM queue WHERE owner = ? AND seq > ? ORDER BY seq LIMIT 100', owner, seq,
    );
  }
  /** Sent up to `seq` but not confirmed yet. */
  unconfirmed(owner, seq) {
    return this.sql('SELECT seq FROM queue WHERE owner = ? AND seq <= ?', owner, seq).map((r) =>
      Number(r.seq),
    );
  }
  ack(owner, seq) {
    this.sql('DELETE FROM queue WHERE owner = ? AND seq = ?', owner, seq);
  }
  sweep() {
    this.sql('DELETE FROM queue WHERE at < ?', Date.now() - this.ttl);
  }
  get empty() {
    return this.sql('SELECT 1 FROM queue LIMIT 1').length === 0;
  }
}
