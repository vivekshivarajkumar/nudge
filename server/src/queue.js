import { createHash, timingSafeEqual } from 'node:crypto';

// Pseudonyms only. Someone who knows the public IDs can still test a pair.
const tag = (...parts) => createHash('sha256').update(JSON.stringify(parts)).digest('hex');
const mailbox = id => tag('mailbox', id);
const hour = 3600000;
// Stand in for the sender of mail that does not say who wrote it.
const FRIEND = 'friend', INVITE = 'invite';
// Only ever a month, and doors nobody came back to are forgotten.
const thisMonth = () => Math.floor(Date.now() / (30 * 24 * hour));
const DOOR_MONTHS = 6;

/**
 * Messages wait here, still encrypted, until the phone confirms them.
 * `sql(query, ...values)` runs one statement and returns its rows.
 */
export class Queue {
  constructor(sql, { maxQueue, queueDays }) {
    this.max = maxQueue;
    this.ttl = queueDays * 86_400_000;
    const [table] = sql("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'queue'");
    this.made = false;
    // Nothing is made on disk for an ID that only gets knocked on.
    this.sql = (query, ...values) => (this.made ? sql(query, ...values) : []);
    this.make = () => {
      if (this.made) return;
      this.made = true;
      sql(`CREATE TABLE IF NOT EXISTS queue (
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        owner TEXT NOT NULL, sender TEXT NOT NULL, mid TEXT NOT NULL,
        body TEXT NOT NULL, at INTEGER NOT NULL,
        UNIQUE (owner, sender, mid)
      )`);
      sql(`CREATE TABLE IF NOT EXISTS door (
        owner TEXT PRIMARY KEY, friends TEXT NOT NULL, invites TEXT NOT NULL, month INTEGER NOT NULL
      )`);
    };
    if (!table) return;
    this.make();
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
  /** SHA-256 of the keys that open this phone's door: for friends, and for invites. */
  setDoor(owner, friends, invites) {
    this.make();
    this.sql(
      `INSERT INTO door (owner, friends, invites, month) VALUES (?, ?, ?, ?)
       ON CONFLICT (owner) DO UPDATE SET friends = excluded.friends, invites = excluded.invites, month = excluded.month
       WHERE friends <> excluded.friends OR invites <> excluded.invites OR month <> excluded.month`,
      mailbox(owner), friends, invites, thisMonth(),
    );
  }
  /** Whose key it is: FRIEND, INVITE or null. */
  opens(owner, door) {
    const [row] = this.sql('SELECT friends, invites FROM door WHERE owner = ?', mailbox(owner));
    if (!row) return null;
    const given = createHash('sha256').update(Buffer.from(door, 'base64url')).digest();
    const same = (hash) => timingSafeEqual(given, Buffer.from(hash, 'hex'));
    return same(row.friends) ? FRIEND : same(row.invites) ? INVITE : null;
  }
  /**
   * Returns the row. Safe to retry. Three fifths are only for friends' unsigned
   * mail, which counts together: null when that is full. IDs cost nothing, so
   * everybody else shares the other two, whoever they say they are. One sender,
   * or all mail through invite links, gets one fifth.
   */
  add(owner, sender, mid, body) {
    this.make();
    const friend = sender === FRIEND, friends = tag(owner, FRIEND);
    mid = tag(owner, sender, mid);
    sender = tag(owner, sender);
    owner = mailbox(owner);
    const [old] = this.sql(
      'SELECT seq FROM queue WHERE owner = ? AND sender = ? AND mid = ?', owner, sender, mid,
    );
    if (old) return { seq: Number(old.seq), sender, mid, body, repeat: true };
    if (friend) {
      const [own] = this.sql(
        'SELECT COUNT(*) AS n FROM queue WHERE owner = ? AND sender = ?', owner, sender,
      );
      if (own.n >= Math.ceil((this.max * 3) / 5)) return null;
    }
    const [row] = this.sql(
      'INSERT INTO queue (owner, sender, mid, body, at) VALUES (?, ?, ?, ?, ?) RETURNING seq',
      owner, sender, mid, body, Math.floor(Date.now() / hour) * hour,
    );
    if (!friend) this.#makeRoom(owner, sender, friends);
    return { seq: Number(row.seq), sender, mid, body };
  }
  /**
   * Strangers are never told that there is no room. They could fill it, and
   * room again would mean that the phone was online. Instead the oldest message
   * of whoever has the most here makes way. Phones repeat their requests.
   */
  #makeRoom(owner, sender, friends) {
    this.sql(
      `DELETE FROM queue WHERE seq IN (
         SELECT seq FROM queue WHERE owner = ? AND sender = ? ORDER BY seq DESC LIMIT -1 OFFSET ?)`,
      owner, sender, Math.ceil(this.max / 5),
    );
    this.sql(
      `DELETE FROM queue WHERE seq IN (
         SELECT MIN(seq) FROM queue WHERE owner = ? AND sender <> ? GROUP BY sender
         HAVING (SELECT COUNT(*) FROM queue WHERE owner = ? AND sender <> ?) > ?
         ORDER BY COUNT(*) DESC, MIN(seq) LIMIT 1)`,
      owner, friends, owner, friends, Math.floor((this.max * 2) / 5),
    );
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
    this.sql('DELETE FROM door WHERE month < ?', thisMonth() - DOOR_MONTHS);
  }
  get empty() {
    return this.sql('SELECT 1 FROM queue LIMIT 1').length === 0;
  }
}
