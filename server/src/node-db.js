import { mkdirSync } from 'node:fs';
import { dirname } from 'node:path';
import { DatabaseSync } from 'node:sqlite';

/** Opens the SQLite file for Queue when running on Node. */
export function openDb(file) {
  if (file !== ':memory:') mkdirSync(dirname(file), { recursive: true, mode: 0o700 });
  const db = new DatabaseSync(file);
  db.exec('PRAGMA journal_mode = WAL; PRAGMA secure_delete = ON;');
  const ready = new Map();
  const sql = (query, ...values) => {
    let q = ready.get(query);
    if (!q) ready.set(query, (q = db.prepare(query)));
    return q.all(...values);
  };
  return { sql, close: () => db.close() };
}
