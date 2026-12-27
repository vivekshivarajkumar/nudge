import { randomUUID } from 'node:crypto';
import { Element, parse } from 'ltx';
import { checkSignature, keyFromId, newNonce } from './identity.js';
import { Bucket } from './limits.js';

const FRAMING = 'urn:ietf:params:xml:ns:xmpp-framing';
const SASL = 'urn:ietf:params:xml:ns:xmpp-sasl';
const BIND = 'urn:ietf:params:xml:ns:xmpp-bind';
const STREAMS = 'http://etherx.jabber.org/streams';
const CLIENT = 'jabber:client';
export const E2E = 'urn:nudge:e2e:1';
const HINTS = 'urn:xmpp:hints';
export const MECHANISM = 'X-ED25519-CHALLENGE';

const BASE64 = /^[A-Za-z0-9+/]+={0,2}$/;
const MID = /^[A-Za-z0-9_-]{8,64}$/;
const HASH = /^[0-9a-f]{64}$/;
const WINDOW = 100;
const el = (name, attrs) => new Element(name, attrs);
const b64 = (text) => (BASE64.test(text) ? Buffer.from(text, 'base64') : Buffer.alloc(0));

/**
 * One phone's XMPP-over-WebSocket connection (RFC 7395). `wire` can send(text)
 * and close(). `domain` is the name this server goes by here. `saved` is an earlier snapshot(), for a connection that slept.
 */
export class Stream {
  constructor(wire, { config, router, queue, only = null, domain = config.domain }, saved) {
    Object.assign(this, { wire, config, router, queue, only, domain });
    this.bucket = new Bucket(config.ratePerSec, config.rateBurst);
    if (saved) {
      const { nonce, bucket, ...rest } = saved;
      Object.assign(this, rest);
      Object.assign(this.bucket, bucket);
      this.nonce = nonce && Buffer.from(nonce, 'base64');
      this.inFlight = new Set(this.id ? queue.unconfirmed(this.id, this.sent) : []);
    } else {
      this.state = 'open';
      this.id = this.claimed = this.nonce = null;
      this.inFlight = new Set();
      this.sent = 0;
    }
    if (!this.id && this.state !== 'closed')
      this.timer = setTimeout(() => this.end('connection-timeout'), config.authMs);
  }

  snapshot() {
    const { state, id, claimed, nonce, sent, bucket, domain } = this;
    return {
      state, id, claimed, sent, domain,
      nonce: nonce && nonce.toString('base64'),
      bucket: { tokens: bucket.tokens, at: bucket.at },
    };
  }

  #write(node) {
    this.wire.send(node.toString());
  }

  end(condition) {
    if (this.state === 'closed') return;
    clearTimeout(this.timer);
    this.#write(
      el('stream:error', { 'xmlns:stream': STREAMS })
        .c(condition, { xmlns: 'urn:ietf:params:xml:ns:xmpp-streams' })
        .up(),
    );
    this.#write(el('close', { xmlns: FRAMING }));
    this.state = 'closed';
    this.wire.close();
  }

  closed() {
    clearTimeout(this.timer);
    this.state = 'closed';
    if (this.id) this.router.leave(this.id, this);
  }

  /** `text` is null for a binary frame. */
  async receive(text) {
    if (this.state === 'closed') return;
    if (text === null) return this.end('unsupported-encoding');
    if (text.length > this.config.maxStanza) return this.end('policy-violation');
    if (!this.bucket.take()) return this.end('policy-violation');
    // XMPP forbids DTDs, comments and processing instructions.
    if (/<[!?]/.test(text)) return this.end('restricted-xml');
    let node;
    try {
      node = parse(text);
    } catch {
      return this.end('not-well-formed');
    }
    if (node.is('close', FRAMING)) return this.end('undefined-condition');
    try {
      await this.#handle(node);
    } catch (error) {
      console.error('stream failed:', error.message);
      this.end('internal-server-error');
    }
  }

  #handle(node) {
    switch (this.state) {
      case 'open':
      case 'reopen': {
        if (!node.is('open', FRAMING)) return this.end('invalid-namespace');
        if (node.attrs.to !== this.domain) return this.end('host-unknown');
        this.#write(
          el('open', { xmlns: FRAMING, from: this.domain, id: randomUUID(), version: '1.0' }),
        );
        const features = el('stream:features', { 'xmlns:stream': STREAMS });
        if (this.state === 'open') {
          features.c('mechanisms', { xmlns: SASL }).c('mechanism').t(MECHANISM);
          this.state = 'auth';
        } else {
          features.c('bind', { xmlns: BIND });
          // Tells the phone that POST /send works here.
          features.c('unsigned', { xmlns: E2E });
          this.state = 'bind';
        }
        return this.#write(features);
      }
      case 'auth': {
        if (!node.is('auth', SASL) || node.attrs.mechanism !== MECHANISM) return this.#refuse();
        const id = b64(node.text()).toString('latin1');
        if (!keyFromId(id) || (this.only && id !== this.only)) return this.#refuse();
        this.claimed = id;
        this.nonce = newNonce();
        this.state = 'response';
        return this.#write(el('challenge', { xmlns: SASL }).t(this.nonce.toString('base64')));
      }
      case 'response': {
        const ok =
          node.is('response', SASL) &&
          checkSignature(this.claimed, this.domain, this.nonce, b64(node.text()));
        this.nonce = null;
        if (!ok) return this.#refuse();
        this.state = 'reopen';
        return this.#write(el('success', { xmlns: SASL }));
      }
      case 'bind': {
        if (!node.is('iq', CLIENT) || node.attrs.type !== 'set' || !node.getChild('bind', BIND))
          return this.end('not-authorized');
        this.id = this.claimed;
        this.state = 'ready';
        clearTimeout(this.timer);
        const reply = el('iq', { xmlns: CLIENT, type: 'result', id: String(node.attrs.id ?? '') });
        reply.c('bind', { xmlns: BIND }).c('jid').t(`${this.id}@${this.domain}/phone`);
        this.#write(reply);
        this.router.join(this.id, this);
        return this.wake();
      }
      case 'ready':
        return this.#stanza(node);
    }
  }

  #refuse() {
    this.#write(el('failure', { xmlns: SASL }).c('not-authorized').up());
    this.end('not-authorized');
  }

  async #stanza(node) {
    if (node.is('received', E2E)) {
      const seq = Number(node.attrs.seq);
      if (!this.inFlight.delete(seq)) return;
      this.bucket.refund(); // confirming real messages is not flooding
      this.queue.ack(this.id, seq);
      return this.wake();
    }
    if (node.is('door', E2E)) {
      const { friends = '', invites = '' } = node.attrs;
      if (!HASH.test(friends) || !HASH.test(invites)) return this.end('bad-format');
      return this.queue.setDoor(this.id, friends, invites);
    }
    if (node.is('iq', CLIENT)) {
      if (node.attrs.type !== 'get' && node.attrs.type !== 'set') return;
      const reply = el('iq', { xmlns: CLIENT, type: 'error', id: String(node.attrs.id ?? '') });
      reply.c('error', { type: 'cancel' }).c('service-unavailable', {
        xmlns: 'urn:ietf:params:xml:ns:xmpp-stanzas',
      });
      return this.#write(reply);
    }
    if (!node.is('message', CLIENT)) return;
    const mid = node.attrs.id ?? '';
    const [to, domain] = String(node.attrs.to ?? '').split('@');
    const body = node.getChild('payload', E2E)?.text() ?? '';
    if (!MID.test(mid)) return this.end('bad-format');
    if (domain !== this.domain || !keyFromId(to) || !BASE64.test(body))
      return this.#write(el('refused', { xmlns: E2E, id: mid, reason: 'bad-request' }));
    // "Typing" is worth nothing later, so it is passed on and never stored.
    if (node.getChild('no-store', HINTS)) return this.router.pass(this.id, to, mid, body);
    // The sender is the signed-in ID. Any "from" the phone writes is ignored.
    const kept = await this.router.send(this.id, to, mid, body);
    this.#write(
      kept
        ? el('stored', { xmlns: E2E, id: mid })
        : el('refused', { xmlns: E2E, id: mid, reason: 'queue-full' }),
    );
  }

  /** Something that is only worth having now. No seq, so nothing to confirm. */
  pass(from, mid, body) {
    if (this.state === 'ready' && !this.wire.busy?.()) this.#write(this.#message(body));
  }

  #message(body, seq, at) {
    const m = el('message', {
      xmlns: CLIENT,
      type: 'chat',
      // Phones authenticate the sender and message ID inside the ciphertext.
      to: `${this.id}@${this.domain}`,
    });
    // Which hour it came in. The phone compares it with the date inside.
    const kept = seq !== undefined && { seq: String(seq), hour: String(Math.floor(Number(at) / 3600000)) };
    m.c('payload', { xmlns: E2E, ...kept }).t(body);
    return m;
  }

  /** Sends what is waiting, at most WINDOW unconfirmed messages at a time. */
  wake() {
    if (this.state !== 'ready') return;
    while (this.inFlight.size < WINDOW) {
      const rows = this.queue.after(this.id, this.sent);
      if (!rows.length) return;
      for (const row of rows) {
        if (this.inFlight.size >= WINDOW) return;
        const seq = Number(row.seq);
        this.sent = seq;
        this.inFlight.add(seq);
        this.#write(this.#message(row.body, seq, row.at));
      }
    }
  }
}
