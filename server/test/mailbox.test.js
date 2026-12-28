// Mailboxes, and mail that does not say who wrote it. Also runs against the
// Worker, with WORKER_PORT.
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { after, before, test } from 'node:test';
import { readConfig } from '../src/config.js';
import { startServer } from '../src/server.js';
import { E2E } from '../src/stream.js';
import { DOMAIN, hash, live, mail, mailbox, newDoor, offer, person, Phone, read, settle } from './phone.js';

const settings = (more) => ({ ...readConfig({ DOMAIN, DB_FILE: ':memory:', PORT: 0 }), ...more });
const worker = Number(process.env.WORKER_PORT) || (process.env.WORKER_URL ? 443 : null);
const nodeOnly = { skip: worker ? 'needs its own Node server' : false };
let server;
before(async () => {
  server = worker ? { port: worker, stop() {} } : await startServer(settings({ mailPerSec: 1000, mailBurst: 2000 }));
  Phone.port = server.port;
});
after(() => {
  Phone.hangUp();
  return server.stop();
});

test('mail arrives, online and later, in order, and names nobody', async () => {
  const { me, door, phone } = await mailbox();
  assert.equal(await mail(me, door, 'cipher'), 204);
  const m = await phone.next();
  assert.equal(read(m), 'cipher');
  assert.deepEqual([m.attrs.from, m.attrs.id], [undefined, undefined]);
  // The hour it came in, for checking the date inside.
  const hour = Math.floor(Date.now() / 3600000);
  assert.ok([hour, hour - 1].includes(Number(m.getChild('payload').attrs.hour)));
  phone.got(m);
  await settle();
  phone.ws.terminate();
  await phone.closed;
  for (const t of ['1', '2', '3']) assert.equal(await mail(me, door, t), 204);
  const first = await new Phone().login(me), one = await first.next();
  assert.equal(read(one), '1');
  first.got(one);
  await settle();
  first.ws.terminate(); // the connection drops before 2 and 3 are confirmed
  await first.closed;
  const again = await new Phone().login(me);
  for (const t of ['2', '3']) assert.equal(read(await again.next()), t);
});

test('without the right key nothing gets in', async () => {
  const { me, door, phone } = await mailbox();
  assert.equal(await mail(me, newDoor(), 'x'), 403);
  assert.equal(await mail(person(), door, 'x'), 403);
  await assert.rejects(phone.next(150));
});

test('blocking one person changes nothing for the others', async () => {
  const { me, door: anu, phone } = await mailbox(), ben = newDoor();
  await phone.doors({ keys: [anu, ben] });
  assert.equal(await mail(me, anu, 'from anu'), 204);
  assert.equal(read(await phone.next()), 'from anu');
  await phone.doors({ keys: [ben] });
  assert.equal(await mail(me, anu, 'x'), 403);
  assert.equal(await mail(me, ben, 'from ben'), 204);
  assert.equal(read(await phone.next()), 'from ben');
});

test('whoever has the link can fetch the key behind it, until it is used', async () => {
  const { me, door, phone } = await mailbox(), link = newDoor(), key = randomBytes(1216);
  assert.equal((await offer(me, link)).status, 403);
  await phone.doors({ open: link, keys: [door], offer: key });
  phone.ws.terminate(); // also while the phone is off
  await phone.closed;
  const got = await offer(me, link);
  assert.equal(got.status, 200);
  assert.deepEqual(Buffer.from(await got.arrayBuffer()), key);
  for (const wrong of [door, newDoor()]) assert.equal((await offer(me, wrong)).status, 403);
  assert.equal((await offer({ id: 'x' }, link)).status, 400);
  assert.equal((await offer(me, link, { origin: 'https://evil.test' })).status, 403);
  assert.equal(await mail(me, link, 'hello'), 204);
  const again = await new Phone().login(me);
  assert.equal(read(await again.next()), 'hello');
  await again.doors({ keys: [door] });
  assert.equal((await offer(me, link)).status, 403);
  assert.equal(await mail(me, link, 'x'), 403);
  assert.equal(await mail(me, door, 'ok'), 204);
});

test('a chat that is over leaves nothing behind', async () => {
  const { me, door, phone } = await mailbox();
  await mail(me, door, 'unread');
  await phone.next();
  phone.send(`<gone xmlns="${E2E}"/>`);
  assert.equal((await phone.next()).name, 'gone');
  await phone.closed;
  assert.equal(await mail(me, door, 'x'), 403);
  await assert.rejects((await new Phone().login(me)).next(150));
});

test('a retry is kept once, and typing is never kept', async () => {
  const { me, door, phone } = await mailbox(), mid = 'retry-me-please';
  assert.equal(await mail(me, door, 'typing', live), 204);
  assert.equal((await phone.next()).getChild('payload').attrs.seq, undefined);
  phone.ws.terminate();
  await phone.closed;
  await mail(me, door, 'typing', live);
  assert.equal(await mail(me, door, 'once', { mid }), 204);
  assert.equal(await mail(me, door, 'once', { mid }), 204);
  const again = await new Phone().login(me);
  assert.equal(read(await again.next()), 'once');
  await assert.rejects(again.next(200));
});

test("nobody can confirm away somebody else's mail", async () => {
  const { me, door, phone } = await mailbox();
  phone.ws.terminate();
  await phone.closed;
  await mail(me, door, 'mine');
  const thief = await new Phone().login(person());
  for (let i = 1; i < 50; i++) thief.send(`<received xmlns="${E2E}" seq="${i}"/>`);
  await settle(100);
  assert.equal(read(await (await new Phone().login(me)).next()), 'mine');
});

test('broken, huge and browser requests are refused', async () => {
  const { me, door, phone } = await mailbox();
  assert.equal(await mail({ id: 'x' }, door, 'x'), 400);
  assert.equal(await mail(me, 'short', 'x'), 400);
  assert.equal(await mail(me, door, 'x', { mid: '<b>' }), 400);
  assert.equal(await mail(me, door, ''), 400);
  assert.equal(await mail(me, door, 'x', { origin: 'https://evil.test' }), 403);
  assert.equal(await mail(me, door, 'x'.repeat(60000)), 413);
  assert.equal(await mail(me, door, 'x'.repeat(45000)), 204);
  assert.equal(read(await phone.next()).length, 45000);
  const key = 'a'.repeat(64);
  for (const bad of [
    `<doors xmlns="${E2E}" open="nonsense"/>`,
    `<doors xmlns="${E2E}"><keys>${key} x</keys></doors>`,
    `<doors xmlns="${E2E}"><keys>${Array(33).fill(key).join(' ')}</keys></doors>`,
    `<doors xmlns="${E2E}"><offer>AAAA</offer></doors>`,
  ]) {
    const p = await new Phone().login(person());
    p.send(bad);
    assert.equal((await p.next()).name, 'stream:error');
  }
});

// 205 is more than a link may keep there. Being told about it, and trying
// again later, would show when the phone was online.
test('whoever has only a link is answered the same before and after', async () => {
  const { me, door, phone } = await mailbox(), link = newDoor();
  await phone.doors({ open: link, keys: [door] });
  phone.ws.terminate();
  await phone.closed;
  const answers = new Set();
  for (let i = 0; i < 205; i++) answers.add(await mail(me, link, `spam ${i}`));
  assert.equal(await mail(me, door, 'hi'), 204);
  const again = await new Phone().login(me), got = [];
  for (let i = 0; i < 201; i++) {
    const m = await again.next();
    got.push(read(m));
    again.got(m);
  }
  // The flood pushed out its own oldest mail and nobody else's.
  assert.deepEqual([got[0], got[199], got[200]], ['spam 5', 'spam 204', 'hi']);
  answers.add(await mail(me, link, 'more'));
  assert.deepEqual([...answers], [204]);
});

test('nobody can take the room of the others, or flood', nodeOnly, async () => {
  const s = await startServer(settings({ maxQueue: 10, mailPerSec: 0.001, mailBurst: 13 }));
  try {
    const { id } = person(), me = { id }, [loud, other, link] = [newDoor(), newDoor(), newDoor()];
    s.queue.setDoors(id, { open: hash(link), keys: [hash(loud), hash(other)] });
    const post = async (key, n) => {
      const got = [];
      for (let i = 0; i < n; i++) got.push(await mail(me, key, 'x', { port: s.port }));
      return got;
    };
    assert.deepEqual(await post(link, 3), [204, 204, 204]);
    assert.equal(s.queue.after(id, 0).length, 2);
    assert.deepEqual(await post(loud, 7), [...Array(6).fill(204), 507]);
    assert.deepEqual(await post(other, 4), [204, 204, 507, 429]);
    assert.equal(s.queue.after(id, 0).length, 10);
  } finally {
    await s.stop();
  }
});

test('the disk holds no ID, no key, no sender, and no link between mailboxes', nodeOnly, async () => {
  const [a, b] = [await mailbox(), await mailbox()];
  for (const x of [a, b]) await mail(x.me, x.door, 'one', { mid: 'the-same-name' });
  const rows = (table) => server.queue.sql(`SELECT * FROM ${table}`);
  const raw = JSON.stringify([rows('mail'), rows('doors')]);
  for (const secret of [a.door, b.door, a.me.id, b.me.id, 'the-same-name']) assert.ok(!raw.includes(secret));
  assert.deepEqual(Object.keys(rows('mail')[0]).sort(), ['at', 'body', 'mid', 'owner', 'seq', 'via']);
  assert.ok(rows('mail').every((r) => r.at % 3600000 === 0));
  // No value of one mailbox appears in the other one.
  const words = (who) => {
    const own = [...rows('mail'), ...rows('doors')].filter((r) => r.owner === who);
    return own.flatMap((r) => [r.owner, r.via, r.mid, r.keys].filter(Boolean));
  };
  const [x, y] = [...new Set(rows('doors').map((r) => r.owner))].slice(-2).map(words);
  assert.ok(x.length > 2 && !x.some((w) => y.includes(w)));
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
  assert.equal(queue.offer(id, door), null);
  assert.deepEqual(queue.after(id, 0), []);
  assert.deepEqual(queue.unconfirmed(id, 5), []);
  queue.ack(id, 1);
  queue.drop(id);
  queue.sweep();
  assert.ok(queue.empty);
  assert.equal(tables(), 0);
  queue.setDoors(id, { keys: [hash(door)] });
  const via = queue.opens(id, door);
  queue.add(id, via, 'some-mail-id', 'eA==');
  // Mail nobody collects, and mailboxes nobody comes back to, are forgotten.
  sql('UPDATE mail SET at = at - 4 * 86400000');
  queue.sweep();
  assert.ok(!queue.waiting && !queue.empty);
  sql('UPDATE doors SET month = month - 7');
  queue.sweep();
  assert.ok(queue.empty);
  db.close();
});

test('mail goes when it is confirmed, or after three days', nodeOnly, async () => {
  const { DatabaseSync } = await import('node:sqlite');
  const { Queue } = await import('../src/queue.js');
  const db = new DatabaseSync(':memory:');
  const sql = (q, ...v) => db.prepare(q).all(...v);
  const { maxQueue, queueDays } = readConfig({});
  assert.equal(queueDays, 3);
  const queue = new Queue(sql, { maxQueue, queueDays });
  const { id } = person(), left = () => sql('SELECT body FROM mail').map((r) => r.body);
  const [one, two] = ['one', 'two'].map((t) => queue.add(id, 'via', t, t).seq);
  queue.ack(id, one);
  assert.deepEqual(left(), ['two']);
  const hours = (n) => sql('UPDATE mail SET at = ?', Date.now() - n * 3600000);
  hours(71);
  queue.sweep();
  assert.deepEqual(left(), ['two'], 'a phone that is off for a weekend');
  hours(73);
  queue.sweep();
  assert.deepEqual(left(), []);
  assert.ok(two > one);
  db.close();
});

test('mail from the version before goes when its time is up', nodeOnly, async () => {
  const { DatabaseSync } = await import('node:sqlite');
  const { Queue } = await import('../src/queue.js');
  const db = new DatabaseSync(':memory:');
  const sql = (q, ...v) => db.prepare(q).all(...v);
  sql('CREATE TABLE queue (seq INTEGER PRIMARY KEY, owner TEXT, body TEXT, at INTEGER)');
  sql('CREATE TABLE door (owner TEXT)');
  sql("INSERT INTO queue (owner, body, at) VALUES ('a', 'x', ?)", Date.now());
  const queue = new Queue(sql, { maxQueue: 10, queueDays: 3 });
  queue.sweep();
  assert.equal(sql('SELECT * FROM queue').length, 1, 'going back is still possible');
  sql('UPDATE queue SET at = at - 4 * 86400000');
  queue.sweep();
  assert.equal(sql("SELECT name FROM sqlite_master WHERE type = 'table'").length, 0);
  assert.ok(queue.empty);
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
    const { me: b, door, phone: pb } = await mailbox(s.port);
    pb.ws.pause();
    const letter = 'x'.repeat(45000);
    for (let i = 0; i < 40; i++)
      await Promise.all(Array.from({ length: 20 }, () => mail(b, door, letter, { port: s.port, ...live })));
    const [phone] = s.clients;
    assert.ok(phone.bufferedAmount < 2_000_000, `${phone.bufferedAmount} bytes kept`);
  } finally {
    await s.stop();
  }
});

test('a database error is answered, not cut off', nodeOnly, async () => {
  const s = await startServer(settings());
  try {
    const { me, door } = await mailbox(s.port);
    s.queue.add = () => { throw new Error('disk full'); };
    assert.equal(await mail(me, door, 'x', { port: s.port }), 500);
  } finally {
    await s.stop();
  }
});

test('waiting mail can be erased once, and what comes later stays', nodeOnly, async () => {
  const { DatabaseSync } = await import('node:sqlite');
  const { Queue } = await import('../src/queue.js');
  const db = new DatabaseSync(':memory:');
  const sql = (q, ...v) => db.prepare(q).all(...v);
  const open = (eraseOnce) => new Queue(sql, { maxQueue: 10, queueDays: 3, eraseOnce });
  const bodies = (queue) => queue.after(id, 0).map((r) => r.body);
  const { id } = person(), door = newDoor();
  let queue = open();
  queue.setDoors(id, { open: hash(door), offer: 'key' });
  const via = queue.opens(id, door);
  queue.add(id, via, 'a', 'before');
  const { seq } = queue.add(id, via, 'b', 'before too');
  sql('CREATE TABLE queue (seq INTEGER PRIMARY KEY, owner TEXT, body TEXT, at INTEGER)');
  sql("INSERT INTO queue (owner, body, at) VALUES ('a', 'x', ?)", Date.now());

  queue = open('one');
  assert.deepEqual(bodies(queue), []);
  assert.equal(sql('SELECT * FROM queue').length, 0);
  // The mailbox and its keys are still there, and numbers go on.
  assert.equal(queue.offer(id, door), 'key');
  assert.ok(queue.add(id, via, 'c', 'after').seq > seq);
  for (const name of ['one', 'one', undefined, 'one']) assert.deepEqual(bodies(open(name)), ['after']);
  assert.deepEqual(bodies(open('two')), []);
  db.close();

  // A mailbox made after that loses nothing, and knocking still leaves nothing.
  const fresh = new DatabaseSync(':memory:');
  const on = (q, ...v) => fresh.prepare(q).all(...v);
  const start = () => new Queue(on, { maxQueue: 10, queueDays: 3, eraseOnce: 'one' });
  start().sweep();
  assert.equal(on("SELECT name FROM sqlite_master WHERE type = 'table'").length, 0);
  start().setDoors(id, { keys: [hash(door)] });
  start().add(id, 'x', 'd', 'new');
  assert.deepEqual(bodies(start()), ['new']);
  fresh.close();
});
