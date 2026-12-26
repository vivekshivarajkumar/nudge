import assert from 'node:assert/strict';
import { generateKeyPairSync, randomBytes, sign } from 'node:crypto';
import { parse } from 'ltx';
import WebSocket from 'ws';
import { authMessage, idFromKey } from '../src/identity.js';
import { E2E, MECHANISM } from '../src/stream.js';

const FRAMING = 'urn:ietf:params:xml:ns:xmpp-framing';
export const SASL = 'urn:ietf:params:xml:ns:xmpp-sasl';
// Set WORKER_URL and DOMAIN to test a deployed Worker.
export const DOMAIN = process.env.DOMAIN ?? 'chat.test';
export const OPEN = `<open xmlns="${FRAMING}" to="${DOMAIN}" version="1.0"/>`;
const BIND = '<iq xmlns="jabber:client" type="set" id="b"><bind xmlns="urn:ietf:params:xml:ns:xmpp-bind"/></iq>';
export const b64 = (x) => Buffer.from(x).toString('base64');


export function person() {
  const { publicKey, privateKey } = generateKeyPairSync('ed25519');
  const raw = publicKey.export({ format: 'der', type: 'spki' }).subarray(-32);
  return { id: idFromKey(raw), privateKey };
}

export class Phone {
  static port;
  static #all = [];
  static hangUp() {
    for (const p of Phone.#all) p.ws?.terminate();
  }
  constructor(port = Phone.port, opts = {}) {
    Object.assign(this, { port, opts, inbox: [], waiting: [] });
    this.closed = new Promise((r) => (this.gone = r));
    Phone.#all.push(this);
  }
  /** Connects on first use, because the address header needs an ID. */
  connect(id) {
    if (this.open) return this.open;
    const headers = { 'x-nudge-id': id, ...this.opts.headers };
    this.ws = new WebSocket(process.env.WORKER_URL ?? `ws://127.0.0.1:${this.port}/ws`, 'xmpp', { headers });
    this.ws.once('close', this.gone);
    this.ws.on('message', (d) => {
      const n = parse(d.toString());
      const w = this.waiting.shift();
      w ? w(n) : this.inbox.push(n);
    });
    this.open = new Promise((ok, no) => (this.ws.once('open', ok), this.ws.on('error', no)));
    return this.open;
  }
  get ready() {
    return this.connect(person().id);
  }
  next(ms = 2000) {
    if (this.inbox.length) return Promise.resolve(this.inbox.shift());
    return new Promise((ok, no) => {
      const t = setTimeout(() => no(new Error('nothing arrived')), ms);
      this.waiting.push((n) => (clearTimeout(t), ok(n)));
    });
  }
  send(x) {
    this.ws.send(x);
  }
  async challenge(who) {
    await this.connect(who.id);
    this.send(OPEN);
    await this.next();
    await this.next();
    this.send(`<auth xmlns="${SASL}" mechanism="${MECHANISM}">${b64(who.id)}</auth>`);
    return this.next();
  }
  respond(signature) {
    this.send(`<response xmlns="${SASL}">${signature.toString('base64')}</response>`);
    return this.next();
  }
  async login(who) {
    const c = await this.challenge(who);
    const nonce = Buffer.from(c.text(), 'base64');
    const r = await this.respond(sign(null, authMessage(DOMAIN, who.id, nonce), who.privateKey));
    assert.equal(r.name, 'success');
    this.send(OPEN);
    await this.next();
    await this.next();
    this.send(BIND);
    assert.equal((await this.next()).attrs.type, 'result');
    return this;
  }
  message(to, body, mid = randomBytes(9).toString('hex'), extra = '') {
    this.send(`<message xmlns="jabber:client" ${extra} to="${to}@${DOMAIN}" id="${mid}"><payload xmlns="${E2E}">${b64(body)}</payload></message>`);
    return mid;
  }
  got(m) {
    this.send(`<received xmlns="${E2E}" seq="${m.getChild('payload').attrs.seq}"/>`);
  }
}
export const read = (m) => Buffer.from(m.getChild('payload').text(), 'base64').toString();
