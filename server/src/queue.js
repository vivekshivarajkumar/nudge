import { createHash, timingSafeEqual } from 'node:crypto';

const sha = (data) => createHash('sha256').update(data).digest('hex');
// Pseudonyms only. Someone who knows an ID can still test for it.
const tag = (...parts) => sha(JSON.stringify(parts));
const box = (id) => tag('mailbox', id);
const hour = 3600000;
// Only ever a month. Mailboxes nobody came back to are forgotten.
const thisMonth = () => Math.floor(Date.now() / (30 * 24 * hour));
const KEEP_MONTHS = 6;
const OPEN = 'open';

/**
 * Mailboxes. Mail waits here, encrypted, until the phone confirms it. Nothing
 * says which mailboxes belong to one phone: the server is never told.
 * `sql(query, ...values)` runs one statement and returns its rows.
 */
export class Queue {
  constructor(sql, { maxQueue, queueDays, eraseOnce }) {
    this.max = maxQueue;
    this.ttl = queueDays * 86_400_000;
    const has = (name) => sql("SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = ?", name).length > 0;
    this.made = false;
    // Nothing is made on disk for an ID that only gets knocked on.
    this.sql = (query, ...values) => (this.made ? sql(query, ...values) : []);
    const erased = () => {
      sql('CREATE TABLE IF NOT EXISTS erased (name TEXT PRIMARY KEY)');
      return sql('INSERT OR IGNORE INTO erased (name) VALUES (?) RETURNING name', eraseOnce).length === 0;
    };
    this.make = () => {
      if (this.made) return;
      this.made = true;
      // A new mailbox has nothing from before.
      if (eraseOnce && !has('mail')) erased();
      sql(`CREATE TABLE IF NOT EXISTS mail (
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        owner TEXT NOT NULL, via TEXT NOT NULL, mid TEXT NOT NULL,
        body TEXT NOT NULL, at INTEGER NOT NULL,
        UNIQUE (owner, mid)
      )`);
      sql(`CREATE TABLE IF NOT EXISTS doors (
        owner TEXT PRIMARY KEY, open TEXT NOT NULL, keys TEXT NOT NULL, offer TEXT NOT NULL, month INTEGER NOT NULL
      )`);
    };
    if (has('mail')) this.make();
    this.raw = sql;
    this.old = has('queue');
    // Everything that waited when this name was first seen here goes, unread.
    if (eraseOnce && (this.made || this.old) && !erased())
      for (const name of ['mail', 'queue']) if (has(name)) sql(`DELETE FROM ${name}`);
  }
  /**
   * Hashes of the keys that open this mailbox: one for each person who has it
   * (`keys`), and the one in a link (`open`), which can also fetch `offer`.
   */
  setDoors(owner, { open = '', keys = [], offer = '' }) {
    this.make();
    this.sql(
      `INSERT INTO doors (owner, open, keys, offer, month) VALUES (?, ?, ?, ?, ?)
       ON CONFLICT (owner) DO UPDATE SET open = excluded.open, keys = excluded.keys,
         offer = excluded.offer, month = excluded.month`,
      box(owner), open, keys.join(' '), offer, thisMonth(),
    );
  }
  /** Which key it is, or null for one that does not open anything. */
  opens(owner, door) {
    const [row] = this.sql('SELECT open, keys FROM doors WHERE owner = ?', box(owner));
    if (!row) return null;
    const given = Buffer.from(sha(Buffer.from(door, 'base64url')), 'hex');
    const same = (hash) => hash.length === 64 && timingSafeEqual(given, Buffer.from(hash, 'hex'));
    return same(row.open) ? OPEN : (row.keys.split(' ').find(same)?.slice(0, 16) ?? null);
  }
  /** The public key a link is about. Whoever has the link checks it. */
  offer(owner, door) {
    if (this.opens(owner, door) !== OPEN) return null;
    return this.sql('SELECT offer FROM doors WHERE owner = ?', box(owner))[0].offer || null;
  }
  /**
   * Returns the row, or null when there is no room. Safe to retry. One key gets
   * three fifths at most. What comes through a link gets one fifth, and is never
   * told that it is full: room again would mean that the phone was online.
   */
  add(owner, via, mid, body) {
    this.make();
    mid = tag(owner, mid);
    owner = box(owner);
    const [old] = this.sql('SELECT seq FROM mail WHERE owner = ? AND mid = ?', owner, mid);
    if (old) return { seq: Number(old.seq), repeat: true };
    const count = (query, ...v) => Number(this.sql(`SELECT COUNT(*) AS n FROM mail WHERE ${query}`, ...v)[0].n);
    if (via === OPEN)
      this.sql(
        `DELETE FROM mail WHERE seq IN (
           SELECT seq FROM mail WHERE owner = ? AND via = ? ORDER BY seq DESC LIMIT -1 OFFSET ?)`,
        owner, via, Math.max(0, Math.ceil(this.max / 5) - 1),
      );
    else if (
      count('owner = ? AND via = ?', owner, via) >= Math.ceil((this.max * 3) / 5) ||
      count('owner = ? AND via <> ?', owner, OPEN) >= Math.ceil((this.max * 4) / 5)
    )
      return null;
    const [row] = this.sql(
      'INSERT INTO mail (owner, via, mid, body, at) VALUES (?, ?, ?, ?, ?) RETURNING seq',
      owner, via, mid, body, Math.floor(Date.now() / hour) * hour,
    );
    return { seq: Number(row.seq) };
  }
  after(owner, seq) {
    return this.sql(
      'SELECT seq, body, at FROM mail WHERE owner = ? AND seq > ? ORDER BY seq LIMIT 100', box(owner), seq,
    );
  }
  /** Sent up to `seq` but not confirmed yet. */
  unconfirmed(owner, seq) {
    return this.sql('SELECT seq FROM mail WHERE owner = ? AND seq <= ?', box(owner), seq).map((r) => Number(r.seq));
  }
  ack(owner, seq) {
    this.sql('DELETE FROM mail WHERE owner = ? AND seq = ?', box(owner), seq);
  }
  /** The chat is over. Nothing of it stays. */
  drop(owner) {
    this.sql('DELETE FROM mail WHERE owner = ?', box(owner));
    this.sql('DELETE FROM doors WHERE owner = ?', box(owner));
  }
  sweep() {
    this.#sweepOld();
    this.sql('DELETE FROM mail WHERE at < ?', Date.now() - this.ttl);
    this.sql('DELETE FROM doors WHERE month < ?', thisMonth() - KEEP_MONTHS);
  }
  /** Mail from before every chat had its own mailbox. Nobody can collect it. */
  #sweepOld() {
    if (!this.old) return;
    this.raw('DELETE FROM queue WHERE at < ?', Date.now() - this.ttl);
    if (this.raw('SELECT 1 FROM queue LIMIT 1').length) return;
    for (const name of ['queue', 'door']) this.raw(`DROP TABLE IF EXISTS ${name}`);
    this.old = false;
  }
  get waiting() {
    return this.sql('SELECT 1 FROM mail LIMIT 1').length > 0;
  }
  /** Whether there is anything at all. */
  get empty() {
    return !this.old && !this.waiting && this.sql('SELECT 1 FROM doors LIMIT 1').length === 0;
  }
}
