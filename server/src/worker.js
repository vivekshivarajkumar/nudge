import { stickers } from './stickers.js';
import { DurableObject } from 'cloudflare:workers';
import { readConfig } from './config.js';
import { keyFromId } from './identity.js';
import { invitePart } from './invite-page.js';
import { Queue } from './queue.js';
import { Stream } from './stream.js';

const DAY = 86_400_000;
const MAX_STRANGERS = 8;

/**
 * One object per phone, named by its ID. It holds that phone's connection and
 * its waiting messages. It sleeps while nothing happens, so every connection's
 * state is kept in the WebSocket's attachment.
 */
export class Phone extends DurableObject {
  #streams = new Map();
  #others = new Map();

  constructor(ctx, env) {
    super(ctx, env);
    this.config = readConfig(env);
    this.queue = new Queue((q, ...v) => ctx.storage.sql.exec(q, ...v).toArray(), this.config);
  }

  /** The Worker below has checked the request. Signing in is still to come. */
  fetch(request) {
    const only = request.headers.get('x-nudge-id');
    // Strangers may knock, but never pile up in front of the owner.
    const strangers = this.ctx.getWebSockets().filter((ws) => !this.#stream(ws).id);
    if (strangers.length >= MAX_STRANGERS) this.#stream(strangers[0]).end('policy-violation');
    const { 0: client, 1: ws } = new WebSocketPair();
    this.ctx.acceptWebSocket(ws);
    // Cloudflare only sends us requests for our own addresses, so the name in
    // the request can be trusted. Phones sign it when they sign in.
    const domain = this.env.DOMAIN ?? new URL(request.url).hostname;
    const stream = this.#open(ws, only, undefined, domain);
    ws.serializeAttachment({ only, saved: stream.snapshot() });
    return new Response(null, {
      status: 101,
      webSocket: client,
      headers: { 'sec-websocket-protocol': 'xmpp' },
    });
  }

  #open(ws, only, saved, domain = saved?.domain) {
    const wire = {
      send: (text) => ws.readyState === 1 && ws.send(text),
      close: () => ws.close(1000),
    };
    const stream = new Stream(wire, { config: this.config, router: this, queue: this.queue, only, domain }, saved);
    this.#streams.set(ws, stream);
    return stream;
  }

  #stream(ws) {
    const known = this.#streams.get(ws);
    if (known) return known;
    const { only, saved } = ws.deserializeAttachment();
    return this.#open(ws, only, saved);
  }

  async webSocketMessage(ws, data) {
    const stream = this.#stream(ws);
    await stream.receive(typeof data === 'string' ? data : null);
    this.#save(ws, stream);
  }

  #save(ws, stream) {
    ws.serializeAttachment({ only: stream.only, saved: stream.snapshot() });
  }

  webSocketClose(ws) {
    this.#stream(ws).closed();
    this.#streams.delete(ws);
  }

  webSocketError(ws) {
    this.webSocketClose(ws);
  }

  // What Stream needs from a router -----------------------------------------

  /** One phone per ID: a new sign-in replaces the old connection. */
  join(id, stream) {
    for (const ws of this.ctx.getWebSockets()) {
      const old = this.#stream(ws);
      if (old !== stream && old.id === id) {
        old.end('conflict');
        this.#save(ws, old);
      }
    }
  }

  leave() {}

  send(from, to, mid, body) {
    // One stub per friend keeps the messages to them in order.
    return this.#friend(to).deliver(from, to, mid, body);
  }

  pass(from, to, mid, body) {
    return this.#friend(to).passOn(from, to, mid, body);
  }

  #friend(id) {
    let friend = this.#others.get(id);
    if (!friend) this.#others.set(id, (friend = this.env.PHONES.getByName(id)));
    return friend;
  }

  /** Called by the sender's object. Nothing is stored. */
  passOn(from, to, mid, body) {
    for (const ws of this.ctx.getWebSockets()) {
      const stream = this.#stream(ws);
      if (stream.id === to) stream.pass(from, mid, body);
    }
  }

  /** Called by the sender's object. Stores first, then delivers. */
  async deliver(from, to, mid, body) {
    const row = this.queue.add(to, from, mid, body);
    if (!row) return false;
    if (row.repeat) return true;
    for (const ws of this.ctx.getWebSockets()) {
      const stream = this.#stream(ws);
      if (stream.id !== to) continue;
      stream.wake();
      this.#save(ws, stream);
    }
    if ((await this.ctx.storage.getAlarm()) === null)
      await this.ctx.storage.setAlarm(Date.now() + DAY);
    return true;
  }

  /** Once a day while anything waits: drop what is too old. */
  async alarm() {
    this.queue.sweep();
    if (!this.queue.empty) await this.ctx.storage.setAlarm(Date.now() + DAY);
  }
}

/** App updates. The phone checks the signature, so this only hands out files. */
async function update(path, env) {
  const apk = path.match(/^\/update\/apk\/(\d{1,9})$/);
  const name = apk ? `nudge-${apk[1]}.apk` : path === '/update/latest' ? 'latest.json' : null;
  const file = name && (await env.RELEASES?.get(name));
  if (!file) return say(404);
  return new Response(file.body, {
    headers: {
      'content-type': apk ? 'application/vnd.android.package-archive' : 'application/json',
      'content-length': String(file.size),
      'cache-control': apk ? 'public, max-age=31536000, immutable' : 'no-cache',
      'x-content-type-options': 'nosniff',
      ...(apk && { 'content-disposition': 'attachment; filename="Nudge.apk"' }),
    },
  });
}

const say = (status) => new Response(null, { status });

export default {
  async fetch(request, env) {
    const { pathname, protocol, hostname } = new URL(request.url);
    if (protocol === 'http:' && hostname.endsWith('.workers.dev')) return say(403);
    if (pathname === '/health') return say(200);
    if (request.method === 'GET' && pathname.startsWith('/stickers/')) return stickers(pathname, env.RELEASES);
    if (request.method === 'GET' && (pathname === '/' || pathname === '/add')) {
      // Only Nudge's own server has the app. Others point to it.
      const { body, headers } = await invitePart(env.RELEASES ? undefined : readConfig(env).appSite);
      return new Response(body, { headers });
    }
    if (request.method === 'GET' && pathname.startsWith('/update/')) return update(pathname, env);
    if (pathname !== '/ws') return say(404);
    const offered = (request.headers.get('sec-websocket-protocol') ?? '').split(/\s*,\s*/);
    if (request.headers.get('upgrade')?.toLowerCase() !== 'websocket' || !offered.includes('xmpp'))
      return say(400);
    // Phones send no Origin. Refusing browsers stops other sites connecting.
    if (request.headers.has('origin')) return say(403);
    const id = request.headers.get('x-nudge-id');
    if (!keyFromId(id)) return say(400);
    const { success } = await env.CONNECTS.limit({
      key: request.headers.get('cf-connecting-ip') ?? 'unknown',
    });
    return success ? env.PHONES.getByName(id).fetch(request) : say(429);
  },
};
