// Mail that does not say who wrote it. Also runs against the Worker.
import assert from 'node:assert/strict';
import { createHash, randomBytes } from 'node:crypto';
import { after, before, test } from 'node:test';
import { readConfig } from '../src/config.js';
import { startServer } from '../src/server.js';
import { E2E } from '../src/stream.js';
import { DOMAIN, person, Phone, read } from './phone.js';

const settings = (more) => ({ ...readConfig({ DOMAIN, DB_FILE: ':memory:', PORT: 0 }), ...more });
const worker = Number(process.env.WORKER_PORT) || null;
const nodeOnly = { skip: worker || process.env.WORKER_URL ? 'needs its own Node server' : false };
const skip = process.env.WORKER_URL ? 'local servers only' : false;
let server;
before(async () => {
  server = worker ? { port: worker, stop() {} } : await startServer(settings({ mailPerSec: 1000, mailBurst: 2000 }));
  Phone.port = server.port;
});
after(() => {
  Phone.hangUp();
  return server.stop();
});

const newDoor = () => randomBytes(16).toString('base64url');
const hash = (door) => createHash('sha256').update(Buffer.from(door, 'base64url')).digest('hex');
const settle = () => new Promise((r) => setTimeout(r, 80));
async function lock(phone, door, invite = newDoor()) {
  phone.send(`<door xmlns="${E2E}" friends="${hash(door)}" invites="${hash(invite)}"/>`);
  await settle();
}
const mail = (to, door, body, { mid = randomBytes(9).toString('hex'), port = server.port, ...more } = {}) =>
  fetch(`http://127.0.0.1:${port}/send`, {
    method: 'POST', body,
    headers: { 'x-nudge-to': to.id, 'x-nudge-door': door, 'x-nudge-mid': mid, ...more },
  }).then((r) => r.status);

test('unsigned mail arrives, online and later, and names nobody', { skip }, async () => {
  const b = person(), door = newDoor();
  const pb = await new Phone().login(b);
  await lock(pb, door);
  assert.equal(await mail(b, door, 'cipher'), 204);
  const m = await pb.next();
  assert.equal(read(m), 'cipher');
  assert.equal(m.attrs.from, undefined);
  pb.got(m);
  await settle();
  pb.ws.terminate();
  await pb.closed;
  for (const t of ['1', '2', '3']) assert.equal(await mail(b, door, t), 204);
  const again = await new Phone().login(b);
  for (const t of ['1', '2', '3']) assert.equal(read(await again.next()), t);
});

test('without the right door key nothing gets in', { skip }, async () => {
  const [b, never] = [person(), person()], door = newDoor();
  const pb = await new Phone().login(b);
  await lock(pb, door);
  assert.equal(await mail(b, newDoor(), 'x'), 403);
  assert.equal(await mail(never, door, 'x'), 403);
  const next = newDoor();
  await lock(pb, next);
  assert.equal(await mail(b, door, 'x'), 403); // changed after blocking someone
  assert.equal(await mail(b, next, 'ok'), 204);
  assert.equal(read(await pb.next()), 'ok');
  await assert.rejects(pb.next(150));
});

test('a retry is kept once, and typing is never kept', { skip }, async () => {
  const b = person(), door = newDoor(), mid = 'retry-me-please';
  const pb = await new Phone().login(b);
  await lock(pb, door);
  assert.equal(await mail(b, door, 'typing', { 'x-nudge-live': '1' }), 204);
  assert.equal((await pb.next()).getChild('payload').attrs.seq, undefined);
  pb.ws.terminate();
  await pb.closed;
  await mail(b, door, 'typing', { 'x-nudge-live': '1' });
  assert.equal(await mail(b, door, 'once', { mid }), 204);
  assert.equal(await mail(b, door, 'once', { mid }), 204);
  const again = await new Phone().login(b);
  assert.equal(read(await again.next()), 'once');
  await assert.rejects(again.next(200));
});

test('broken, huge and browser requests are refused', { skip }, async () => {
  const b = person(), door = newDoor();
  const pb = await new Phone().login(b);
  await lock(pb, door);
  assert.equal(await mail({ id: 'x' }, door, 'x'), 400);
  assert.equal(await mail(b, 'short', 'x'), 400);
  assert.equal(await mail(b, door, 'x', { mid: '<b>' }), 400);
  assert.equal(await mail(b, door, ''), 400);
  assert.equal(await mail(b, door, 'x', { origin: 'https://evil.test' }), 403);
  assert.equal(await mail(b, door, 'x'.repeat(60000)), 413);
  assert.equal(await mail(b, door, 'x'.repeat(45000)), 204);
  assert.equal(read(await pb.next()).length, 45000);
  pb.send(`<door xmlns="${E2E}" friends="nonsense" invites="x"/>`);
  assert.equal((await pb.next()).name, 'stream:error');
});

test('unsigned mail cannot flood, and leaves room for signed mail', nodeOnly, async () => {
  const s = await startServer(settings({ maxQueue: 10, mailPerSec: 0.001, mailBurst: 11 }));
  try {
    const [a, b] = [person(), person()], door = newDoor();
    const invite = newDoor();
    s.queue.setDoor(b.id, hash(door), hash(invite));
    const post = async (key, n) => {
      const got = [];
      for (let i = 0; i < n; i++) got.push(await mail(b, key, 'x', { port: s.port }));
      return got;
    };
    // Junk through an invite link never takes the room friends have, and is
    // not told when there was room again.
    assert.deepEqual(await post(invite, 4), [204, 204, 204, 204]);
    assert.equal(s.queue.after(b.id, 0).length, 2);
    assert.deepEqual(await post(door, 8), [...Array(6).fill(204), 507, 429]);
    const pa = await new Phone(s.port).login(a);
    pa.message(b.id, 'still room');
    assert.equal((await pa.next()).name, 'stored');
  } finally {
    await s.stop();
  }
});

test('the database holds neither the door key nor a sender', nodeOnly, async () => {
  const b = person(), door = newDoor();
  server.queue.setDoor(b.id, hash(door), hash(newDoor()));
  await mail(b, door, 'one');
  await mail(b, door, 'two');
  const rows = server.queue.after(b.id, 0);
  assert.equal(new Set(rows.map((r) => r.sender)).size, 1);
  const raw = JSON.stringify([rows, server.queue.sql('SELECT * FROM door')]);
  for (const secret of [door, b.id]) assert.ok(!raw.includes(secret));
});

test('an ID that is only knocked on leaves nothing on disk', nodeOnly, async () => {
  const { DatabaseSync } = await import('node:sqlite');
  const { Queue } = await import('../src/queue.js');
  const db = new DatabaseSync(':memory:');
  const sql = (q, ...v) => db.prepare(q).all(...v);
  const queue = new Queue(sql, { maxQueue: 10, queueDays: 3 });
  const tables = () => sql("SELECT name FROM sqlite_master WHERE type = 'table'").length;
  const { id } = person(), door = newDoor();
  assert.equal(queue.opens(id, door), null);
  assert.deepEqual(queue.after(id, 0), []);
  assert.deepEqual(queue.unconfirmed(id, 5), []);
  queue.ack(id, 1);
  queue.sweep();
  assert.ok(queue.empty);
  assert.equal(tables(), 0);
  queue.setDoor(id, hash(door), hash(newDoor()));
  assert.equal(queue.opens(id, door), 'friend');
  // Doors nobody came back to are forgotten.
  sql('UPDATE door SET month = month - 7');
  queue.sweep();
  assert.equal(queue.opens(id, door), null);
  db.close();
});

test('one home counts as one address', async () => {
  const { network } = await import('../src/limits.js');
  assert.equal(network('203.0.113.7'), '203.0.113.7');
  assert.equal(network('::ffff:203.0.113.7'), '203.0.113.7');
  const one = network('2001:db8:1:2:aaaa::1');
  assert.equal(network('2001:0db8:0001:0002:0:0:0:9'), one);
  assert.equal(network('2001:db8:1:2::'), one);
  assert.notEqual(network('2001:db8:1:3::1'), one);
  assert.equal(network('::1'), network('0:0:0:0:0:0:0:1'));
});

test('a phone that never reads cannot fill the memory', nodeOnly, async () => {
  const s = await startServer(settings({ mailPerSec: 5000, mailBurst: 5000 }));
  try {
    const b = person(), door = newDoor();
    const pb = await new Phone(s.port).login(b);
    await lock(pb, door);
    pb.ws.pause();
    const letter = 'x'.repeat(45000);
    for (let i = 0; i < 40; i++)
      await Promise.all(Array.from({ length: 20 }, () => mail(b, door, letter, { port: s.port, 'x-nudge-live': '1' })));
    const [phone] = s.clients;
    assert.ok(phone.bufferedAmount < 2_000_000, `${phone.bufferedAmount} bytes kept`);
  } finally {
    await s.stop();
  }
});

test('a database error is answered, not cut off', nodeOnly, async () => {
  const s = await startServer(settings());
  try {
    const b = person(), door = newDoor();
    s.queue.setDoor(b.id, hash(door), hash(newDoor()));
    s.queue.add = () => { throw new Error('disk full'); };
    assert.equal(await mail(b, door, 'x', { port: s.port }), 500);
  } finally {
    await s.stop();
  }
});
