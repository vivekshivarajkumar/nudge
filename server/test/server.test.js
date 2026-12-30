import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { after, before, test } from 'node:test';
import WebSocket from 'ws';
import { cardOf, checkSignIn, idOf, isId } from '../src/identity.js';
import { Bucket } from '../src/limits.js';
import { startServer } from '../src/server.js';
import { readAsk, readLetter } from '../src/unsigned.js';
import { E2E, Stream } from '../src/stream.js';
import { answer, DOMAIN, mail, mailbox, person, Phone, read } from './phone.js';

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

test('TK 1.5 rejects older HTTP requests and suspended streams', () => {
  const fields = { 'x-nudge-to': person().id, 'x-nudge-door': 'a'.repeat(22), 'x-nudge-mid': '12345678' };
  for (const version of [undefined, '14', '16', '15']) {
    fields['x-nudge-version'] = version;
    for (const read of [readAsk, readLetter])
      assert.equal(!!read((name) => fields[name]), version === '15');
  }
  let closed = false;
  const stream = new Stream({ close() { closed = true; } }, { config: base }, { state: 'ready', id: fields['x-nudge-to'] });
  assert.ok(closed);
  assert.equal(stream.id, null);
});

test('sign-in needs both private keys, and those that belong to the ID', async () => {
  const [a, thief] = [person(), person()];
  const wrong = [
    thief, // with keys that make another ID
    { privateKey: thief.privateKey, secretKey: thief.secretKey },
    { privateKey: thief.privateKey }, // as if ML-DSA alone was broken
    { secretKey: thief.secretKey }, // as if Ed25519 alone was broken
    { ml: thief.ml, secretKey: thief.secretKey },
    { xw: thief.xw },
  ];
  for (const by of wrong) {
    const p = new Phone();
    const nonce = Buffer.from((await p.challenge(a)).text(), 'base64');
    assert.equal((await p.respond(answer(a, nonce, by))).name, 'failure');
    await p.closed;
  }
  await new Phone().login(a);
});

test('a captured sign-in cannot be replayed or used on another domain', async () => {
  const a = person();
  const p1 = new Phone();
  const n1 = Buffer.from((await p1.challenge(a)).text(), 'base64');
  const captured = answer(a, n1);
  assert.equal((await p1.respond(captured)).name, 'success');
  const p2 = new Phone();
  await p2.challenge(a);
  assert.equal((await p2.respond(captured)).name, 'failure');
  const p3 = new Phone();
  const n3 = Buffer.from((await p3.challenge(a)).text(), 'base64');
  const other = answer(a, n3, { domain: 'evil.test' });
  assert.equal((await p3.respond(other)).name, 'failure');
});

test('nothing works before sign-in', async () => {
  const p = new Phone();
  await p.ready;
  p.send(`<doors xmlns="${E2E}"/>`);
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
  const a = person(), nonce = Buffer.alloc(32);
  assert.equal(checkSignIn(a.id, DOMAIN, nonce, answer(a, nonce)), true);
  for (const key of weak) {
    const ed = Buffer.from(key, 'hex'), id = idOf(cardOf(ed, a.ml, a.xw));
    const forged = answer({ ...a, id, ed }, nonce);
    ed.copy(forged, 32 + 1952 + 32); // R is the key itself, and S is 0
    forged.fill(0, 32 + 1952 + 32 + 32, 32 + 1952 + 32 + 64);
    assert.equal(checkSignIn(id, DOMAIN, nonce, forged), false);
  }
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

test('mail cannot be sent signed in, so nobody is asked who they are', async () => {
  const b = await mailbox(), a = await new Phone().login(person());
  a.send(`<message xmlns="jabber:client" to="${b.me.id}@${DOMAIN}" id="abcdefgh1"><payload xmlns="${E2E}">eA==</payload></message>`);
  await assert.rejects(a.next(200));
  await assert.rejects(b.phone.next(100));
  assert.equal(await mail(b.me, b.door, 'still fine'), 204);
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
    for (let i = 0; i < 20; i++) flood.send(`<doors xmlns="${E2E}"/>`);
    await flood.closed;
    const [p1, p2] = [new Phone(s.port), new Phone(s.port)];
    await Promise.all([p1.ready, p2.ready]);
    await assert.rejects(new Phone(s.port).ready);
  } finally {
    await s.stop();
  }
});

test('a second sign-in replaces the first', async () => {
  const a = person();
  const p1 = await new Phone().login(a);
  await new Phone().login(a);
  assert.equal((await p1.next()).name, 'stream:error');
  await p1.closed;
});

test('more than one window of waiting messages all arrive', async () => {
  const { me, door, phone } = await mailbox();
  phone.ws.terminate();
  await phone.closed;
  for (let i = 0; i < 150; i++) assert.equal(await mail(me, door, String(i)), 204);
  const pb = await new Phone().login(me);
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
  assert.ok(isId(id));
  assert.ok(!isId((id[0] === '0' ? '1' : '0') + id.slice(1)));
  assert.ok(!isId(id.toUpperCase()));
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
  assert.match(page, /'s='\+location\.host/);
  assert.match(page, /href="https:\/\/app\.example\/"/);
  const js = page.match(/<script>([\s\S]*)<\/script>/)[1];
  const sum = createHash('sha256').update(js).digest('base64');
  assert.ok(r.headers.get('content-security-policy').includes(`'sha256-${sum}'`));
});

test('at real limits, a phone can confirm a backlog of 150', nodeOnly, async () => {
  const s = await startServer({ ...base, ratePerSec: 10, rateBurst: 60 });
  try {
    const b = person();
    for (let i = 0; i < 150; i++) s.queue.add(b.id, 'a friend', `message-${i}`, 'eA==');
    const p = await new Phone(s.port).login(b);
    for (let i = 0; i < 150; i++) p.got(await p.next());
    await new Promise((r) => setTimeout(r, 100));
    assert.equal(p.ws.readyState, 1);
    assert.equal(s.queue.after(b.id, 0).length, 0);
  } finally {
    await s.stop();
  }
});

test('the invite page hands on all of the link, on both kinds of server', async () => {
  const { invitePart } = await import('../src/invite-page.js');
  const code = '15.' + 'Aa0_-'.repeat(26).slice(0, 128);
  for (const [site, hash, want, title = /friend/] of [
    [undefined, `#${code}`, ''],
    ['https://app.example/', `#${code}`, '?s=me.example'],
    // A link to a group says so, to the person and to the app.
    [undefined, `#${code}?g=2`, '?g=2', /group/],
    ['https://app.example/', `#${code}?g=2`, '?g=2&s=me.example', /group/],
  ]) {
    const { body } = await invitePart(site);
    assert.ok(body.includes(`href="${site ?? '/download'}">Install for Android</a>`));
    const js = body.match(/<script>([\s\S]*)<\/script>/)[1];
    const parts = {};
    const document = { getElementById: (n) => (parts[n] ??= {
      removeAttribute(name) { delete this[name]; },
    }) };
    new Function('document', 'location', 'fetch', js)(
      document, { hash, host: 'me.example' }, () => new Promise(() => {}),
    );
    assert.equal(parts.open.href, `nudge://add/${code}${want}`);
    assert.match(parts.title.textContent, title);
    assert.equal(parts.open.hidden, false);
    assert.equal(parts.server.textContent, 'me.example');

    new Function('document', 'location', 'fetch', js)(
      document, { hash: hash.replace('15.', ''), host: 'me.example' }, () => new Promise(() => {}),
    );
    assert.equal(parts.open.href, undefined);
    assert.equal(parts.open.hidden, true);
  }
});

test('only phones that say nothing are pinged, and only dead ones cut off', nodeOnly, async () => {
  const own = await startServer({ ...base, pingMs: 100 });
  try {
    const open = async (autoPong) => {
      const ws = new WebSocket(`ws://127.0.0.1:${own.port}/ws`, 'xmpp', { autoPong });
      const seen = { ws, pings: 0, closed: false };
      ws.on('ping', () => seen.pings++).on('close', () => (seen.closed = true));
      await new Promise((r) => ws.once('open', r));
      return seen;
    };
    const [talks, quiet, dead] = await Promise.all([open(true), open(true), open(false)]);
    const talk = setInterval(() => talks.ws.ping(), 20);
    await new Promise((r) => setTimeout(r, 900));
    clearInterval(talk);
    // The first round may come before the first word.
    assert.ok(talks.pings <= 1, `${talks.pings} pings to one that talks`);
    assert.ok(quiet.pings > 2);
    assert.deepEqual([talks.closed, quiet.closed, dead.closed], [false, false, true]);
  } finally {
    await own.stop();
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
  // The server for trying things out has a test app of its own.
  assert.equal((await appLinks('AA:BB', 'com.fastapps.nudge.test').json())[0].target.package_name, 'com.fastapps.nudge.test');
});
