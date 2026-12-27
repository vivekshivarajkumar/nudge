import assert from 'node:assert/strict';
import { createHash, sign } from 'node:crypto';
import { after, before, test } from 'node:test';
import { authMessage, idFromKey, keyFromId } from '../src/identity.js';
import { Bucket } from '../src/limits.js';
import { startServer } from '../src/server.js';
import { E2E } from '../src/stream.js';
import { DOMAIN, person, Phone, read } from './phone.js';

const base = {
  domain: DOMAIN, host: '127.0.0.1', port: 0, trustProxy: false, dbFile: ':memory:',
  appSite: 'https://app.example/', maxStanza: 65536, maxQueue: 1000, queueDays: 14, maxPerIp: 500, authMs: 1500,
  pingMs: 30000, ratePerSec: 1000, rateBurst: 2000,
  mailPerSec: 1000, mailBurst: 2000,
};
// WORKER_PORT runs the shared tests against `wrangler dev` instead of Node.
const worker = Number(process.env.WORKER_PORT) || (process.env.WORKER_URL ? 443 : null);
const nodeOnly = { skip: worker ? 'needs its own Node server' : false };
let server;
before(async () => {
  server = worker ? { port: worker, stop() {} } : await startServer(base);
  Phone.port = server.port;
});
after(() => {
  Phone.hangUp();
  return server.stop();
});

test('two phones chat, and the server confirms storage', async () => {
  const [a, b] = [person(), person()];
  const [pa, pb] = [await new Phone().login(a), await new Phone().login(b)];
  const mid = pa.message(b.id, 'cipher');
  assert.equal((await pa.next()).name, 'stored');
  const m = await pb.next();
  assert.equal(read(m), 'cipher');
  assert.equal(m.attrs.id, undefined);
  assert.equal(m.attrs.from, undefined);
  // The hour it came in, for checking the date inside.
  const hour = Math.floor(Date.now() / 3600000);
  assert.ok([hour, hour - 1].includes(Number(m.getChild('payload').attrs.hour)));
});

test('typing reaches a phone that is online, and is never stored', async () => {
  const [a, b] = [person(), person()];
  const [pa, pb] = [await new Phone().login(a), await new Phone().login(b)];
  const typing = (from = '') =>
    pa.send(`<message xmlns="jabber:client" ${from} to="${b.id}@${DOMAIN}" id="typing-now"><payload xmlns="${E2E}">dHlw</payload><no-store xmlns="urn:xmpp:hints"/></message>`);
  typing(`from="${b.id}@${DOMAIN}"`);
  const m = await pb.next();
  assert.equal(read(m), 'typ');
  assert.equal(m.attrs.from, undefined);
  assert.equal(m.getChild('payload').attrs.seq, undefined);
  pb.ws.terminate();
  await pb.closed;
  typing();
  pa.message(b.id, 'after');
  assert.equal((await pa.next()).name, 'stored'); // and no reply to typing
  const again = await new Phone().login(b);
  assert.equal(read(await again.next()), 'after');
  await assert.rejects(again.next(200));
});

test('a forged sender is ignored', async () => {
  const [a, b, victim] = [person(), person(), person()];
  const [pa, pb] = [await new Phone().login(a), await new Phone().login(b)];
  pa.message(b.id, 'x', undefined, `from="${victim.id}@${DOMAIN}"`);
  assert.equal((await pb.next()).attrs.from, undefined);
});

test('offline messages wait, in order, until confirmed', async () => {
  const [a, b] = [person(), person()];
  const pa = await new Phone().login(a);
  for (const t of ['1', '2', '3']) {
    pa.message(b.id, t);
    await pa.next();
  }
  const first = await new Phone().login(b);
  const m1 = await first.next();
  assert.equal(read(m1), '1');
  first.got(m1);
  await new Promise((r) => setTimeout(r, 50));
  first.ws.terminate(); // connection drops before 2 and 3 are confirmed
  await first.closed;
  const again = await new Phone().login(b);
  assert.equal(read(await again.next()), '2');
  assert.equal(read(await again.next()), '3');
});

test('a retried message is stored once', async () => {
  const [a, b] = [person(), person()];
  const pa = await new Phone().login(a);
  const mid = pa.message(b.id, 'once');
  pa.message(b.id, 'once', mid);
  assert.equal((await pa.next()).name, 'stored');
  assert.equal((await pa.next()).name, 'stored');
  const pb = await new Phone().login(b);
  await pb.next();
  await assert.rejects(pb.next(200));
});

test("nobody can confirm away someone else's messages", async () => {
  const [a, b, thief] = [person(), person(), person()];
  const pa = await new Phone().login(a);
  pa.message(b.id, 'mine');
  await pa.next();
  const pt = await new Phone().login(thief);
  for (let i = 1; i < 50; i++) pt.send(`<received xmlns="${E2E}" seq="${i}"/>`);
  await new Promise((r) => setTimeout(r, 100));
  assert.equal(read(await (await new Phone().login(b)).next()), 'mine');
});

test('sign-in needs the private key', async () => {
  const [a, thief] = [person(), person()];
  const p = new Phone();
  const nonce = Buffer.from((await p.challenge(a)).text(), 'base64');
  const r = await p.respond(sign(null, authMessage(DOMAIN, a.id, nonce), thief.privateKey));
  assert.equal(r.name, 'failure');
  await p.closed;
});

test('a captured sign-in cannot be replayed or used on another domain', async () => {
  const a = person();
  const p1 = new Phone();
  const n1 = Buffer.from((await p1.challenge(a)).text(), 'base64');
  const captured = sign(null, authMessage(DOMAIN, a.id, n1), a.privateKey);
  assert.equal((await p1.respond(captured)).name, 'success');
  const p2 = new Phone();
  await p2.challenge(a);
  assert.equal((await p2.respond(captured)).name, 'failure');
  const p3 = new Phone();
  const n3 = Buffer.from((await p3.challenge(a)).text(), 'base64');
  const other = sign(null, authMessage('evil.test', a.id, n3), a.privateKey);
  assert.equal((await p3.respond(other)).name, 'failure');
});

test('messages before sign-in are refused', async () => {
  const p = new Phone();
  await p.ready;
  p.message(person().id, 'x');
  assert.equal((await p.next()).name, 'stream:error');
  await p.closed;
});

test('keys of tiny order are never accepted', () => {
  const weak = [
    '00'.repeat(32), '00'.repeat(31) + '80', '01' + '00'.repeat(31),
    '26e8958fc2b227b045c3f489f2ef98f0d5dfac05d3c63339b13802886d53fc05',
    '26e8958fc2b227b045c3f489f2ef98f0d5dfac05d3c63339b13802886d53fc85',
    'c7176a703d4dd84fba3c0b760d10670f2a2053fa2c39ccc64ec7fd7792ac037a',
    'c7176a703d4dd84fba3c0b760d10670f2a2053fa2c39ccc64ec7fd7792ac03fa',
    'ec' + 'ff'.repeat(31), 'ed' + 'ff'.repeat(31), 'ee' + 'ff'.repeat(30) + '7f',
  ];
  for (const key of weak) assert.equal(keyFromId(idFromKey(Buffer.from(key, 'hex'))), null);
});

test('entity bombs, broken XML, binary and oversize frames close the stream', async () => {
  const bad = [
    '<!DOCTYPE a [<!ENTITY b "bbbb">]><a>&b;</a>',
    '<open', '<?xml version="1.0"?><open/>', Buffer.from([1, 2]),
    `<a>${'x'.repeat(70000)}</a>`, `${'<a>'.repeat(9000)}${'</a>'.repeat(9000)}`,
  ];
  for (const x of bad) {
    const p = new Phone();
    await p.ready;
    p.send(x);
    await p.closed;
  }
  await new Phone().login(person()); // still healthy
});

test('payloads that are not base64 are refused', async () => {
  const [a, b] = [person(), person()];
  const p = await new Phone().login(a);
  p.send(`<message xmlns="jabber:client" to="${b.id}@${DOMAIN}" id="abcdefgh1"><payload xmlns="${E2E}">&lt;x/&gt;</payload></message>`);
  assert.equal((await p.next()).name, 'refused');
});

test('floods, idle connections, browsers and connection hogs are cut off', nodeOnly, async () => {
  const s = await startServer({ ...base, maxPerIp: 2, ratePerSec: 1, rateBurst: 8, authMs: 200 });
  try {
    const idle = new Phone(s.port);
    await idle.ready;
    await idle.closed;
    await assert.rejects(new Phone(s.port, { headers: { origin: 'https://evil.test' } }).ready);
    const flood = new Phone(s.port);
    await flood.login(person());
    for (let i = 0; i < 20; i++) flood.message(person().id, 'x');
    await flood.closed;
    const [p1, p2] = [new Phone(s.port), new Phone(s.port)];
    await Promise.all([p1.ready, p2.ready]);
    await assert.rejects(new Phone(s.port).ready);
  } finally {
    await s.stop();
  }
});

// Filling somebody's mailbox and trying again later must not tell when they
// were online. 205 is more than one sender may keep there.
test('a stranger is answered the same before and after a phone collects', { skip: process.env.WORKER_URL ? 'local servers only' : false }, async () => {
  const [spy, friend, b] = [person(), person(), person()];
  const p = await new Phone().login(spy);
  const names = [];
  const poke = async (n) => {
    for (let i = 0; i < n; i++) {
      p.message(b.id, `spam ${i}`);
      names.push((await p.next()).name);
    }
  };
  await poke(205);
  const f = await new Phone().login(friend);
  f.message(b.id, 'hi');
  assert.equal((await f.next()).name, 'stored');
  const pb = await new Phone().login(b);
  const got = [];
  for (let i = 0; i < 201; i++) {
    const m = await pb.next();
    got.push(read(m));
    pb.got(m);
  }
  // The flood pushed out its own oldest messages and nobody else's.
  assert.deepEqual([got[0], got[199], got[200]], ['spam 5', 'spam 204', 'hi']);
  await poke(5);
  assert.deepEqual(new Set(names), new Set(['stored']));
});

test('a second sign-in replaces the first', async () => {
  const a = person();
  const p1 = await new Phone().login(a);
  await new Phone().login(a);
  assert.equal((await p1.next()).name, 'stream:error');
  await p1.closed;
});

test('more than one window of waiting messages all arrive', async () => {
  const [a, b] = [person(), person()];
  const pa = await new Phone().login(a);
  for (let i = 0; i < 150; i++) {
    pa.message(b.id, String(i));
    await pa.next();
    // A deployed Worker has the real flood limit of 10 a second.
    if (process.env.WORKER_URL) await new Promise((r) => setTimeout(r, 90));
  }
  const pb = await new Phone().login(b);
  for (let i = 0; i < 150; i++) {
    const m = await pb.next();
    assert.equal(read(m), String(i));
    pb.got(m);
  }
});

test('a phone cannot sign in on another phone\'s address', { skip: !worker }, async () => {
  const p = new Phone();
  await p.connect(person().id);
  assert.equal((await p.challenge(person())).name, 'failure');
});

test('ids carry a checksum and buckets refill', () => {
  const { id } = person();
  assert.ok(keyFromId(id));
  assert.equal(keyFromId((id[0] === '0' ? '1' : '0') + id.slice(1)), null);
  assert.equal(keyFromId(id.toUpperCase()), null);
  let t = 0;
  const b = new Bucket(1, 2, () => t);
  assert.deepEqual([b.take(), b.take(), b.take()], [true, true, false]);
  t = 1000;
  assert.equal(b.take(), true);
});

test('its invite page names the server and never the friend', nodeOnly, async () => {
  const r = await fetch(`http://127.0.0.1:${server.port}/add`);
  const page = await r.text();
  assert.equal(r.status, 200);
  assert.match(page, /'\?s='\+location\.host/);
  assert.match(page, /href="https:\/\/app\.example\/"/);
  const js = page.match(/<script>([\s\S]*)<\/script>/)[1];
  const sum = createHash('sha256').update(js).digest('base64');
  assert.ok(r.headers.get('content-security-policy').includes(`'sha256-${sum}'`));
});

test('at real limits, a phone can confirm a backlog of 150', nodeOnly, async () => {
  const s = await startServer({ ...base, ratePerSec: 10, rateBurst: 60 });
  try {
    const b = person();
    for (let i = 0; i < 150; i++) s.queue.add(b.id, person().id, `message-${i}`, 'eA==');
    const p = await new Phone(s.port).login(b);
    for (let i = 0; i < 150; i++) p.got(await p.next());
    await new Promise((r) => setTimeout(r, 100));
    assert.equal(p.ws.readyState, 1);
    assert.equal(s.queue.after(b.id, 0).length, 0);
  } finally {
    await s.stop();
  }
});

test('the invite page hands on the door key, on both kinds of server', async () => {
  const { invitePart } = await import('../src/invite-page.js');
  const id = person().id, key = 'A'.repeat(22);
  for (const [site, hash, want] of [
    [undefined, `#${id}?k=${key}`, `?k=${key}`],
    [undefined, `#${id}`, ''],
    ['https://app.example/', `#${id}?k=${key}`, `?s=me.example&k=${key}`],
    ['https://app.example/', `#${id}`, '?s=me.example'],
  ]) {
    const js = (await invitePart(site)).body.match(/<script>([\s\S]*)<\/script>/)[1];
    const parts = {};
    const document = { getElementById: (n) => (parts[n] ??= {}) };
    new Function('document', 'location', 'fetch', js)(
      document, { hash, host: 'me.example' }, () => new Promise(() => {}),
    );
    assert.equal(parts.open.href, `nudge://add/${id}${want}`);
  }
});

test('Android may open invite links in the real app only', async () => {
  const { appLinks } = await import('../src/invite-page.js');
  const r = appLinks('AA:BB');
  assert.match(r.headers.get('content-type'), /application\/json/);
  const [{ relation, target }] = await r.json();
  assert.deepEqual(relation, ['delegate_permission/common.handle_all_urls']);
  assert.equal(target.package_name, 'com.fastapps.nudge');
  assert.deepEqual(target.sha256_cert_fingerprints, ['AA:BB']);
});
