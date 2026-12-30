import { stickers } from './stickers.js';
import { DurableObject } from 'cloudflare:workers';
import { readConfig } from './config.js';
import { isId } from './identity.js';
import { appLinks, invitePart } from './invite-page.js';
import { network } from './limits.js';
import { Queue } from './queue.js';
import { Stream } from './stream.js';
import { FULL, maxLetter, readAsk, readLetter, STORED, WRONG_DOOR } from './unsigned.js';

const DAY = 86_400_000;
// Many, so that knocking cannot push the owner out while they sign in.
const MAX_STRANGERS = 40;

// Hard cutover. Route all TK 1.5 traffic to fresh objects, leaving the old
// queues isolated to expire on their existing alarms.
const mailbox = (env, id) => env.PHONES.getByName(`tk15:${id}`);

/**
 * One object per mailbox, named by its ID. It holds the connection of the phone
 * that owns it and the waiting messages. No object knows about another one. It sleeps while nothing happens, so every connection's
 * state is kept in the WebSocket's attachment.
 */
export class Phone extends DurableObject {
  #streams = new Map();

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
    if (stream.id) await this.#tidyIn(28 * DAY);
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

  /** One phone per mailbox: a new sign-in replaces the old connection. */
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

  /** Mail that does not say who wrote it. Returns an HTTP status. */
  async slip({ to, door, mid, live }, body) {
    const via = this.queue.opens(to, door);
    if (!via) return WRONG_DOOR;
    // Stored first, then delivered, so a dropped connection loses nothing.
    const row = live ? null : this.queue.add(to, via, mid, body);
    if (!live && !row) return FULL;
    if (row?.repeat) return STORED;
    for (const ws of this.ctx.getWebSockets()) {
      const stream = this.#stream(ws);
      if (stream.id !== to) continue;
      if (live) stream.pass(body);
      else {
        stream.wake();
        this.#save(ws, stream);
      }
    }
    if (!live) await this.#tidyIn(DAY);
    return STORED;
  }

  offer(to, door) {
    return this.queue.offer(to, door);
  }

  /** Once a day while anything waits, else once a month. */
  async #tidyIn(ms) {
    const set = await this.ctx.storage.getAlarm();
    if (set === null || set > Date.now() + ms) await this.ctx.storage.setAlarm(Date.now() + ms);
  }

  async alarm() {
    this.queue.sweep();
    if (!this.queue.empty) await this.ctx.storage.setAlarm(Date.now() + (this.queue.waiting ? DAY : 28 * DAY));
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

/** A status to refuse with, or null. */
async function busy(request, env) {
  if (request.headers.has('origin')) return 403;
  const ip = network(request.headers.get('cf-connecting-ip') ?? 'unknown');
  return (await env.MAIL.limit({ key: ip })).success ? null : 429;
}

/** GET /offer: the public key behind an invite link. */
async function keyBehind(request, env) {
  const no = await busy(request, env);
  if (no) return say(no);
  const ask = readAsk((name) => request.headers.get(name));
  if (!ask) return say(400);
  const offer = await mailbox(env, ask.to).offer(ask.to, ask.door);
  if (!offer) return say(WRONG_DOOR);
  return new Response(Buffer.from(offer, 'base64'), {
    headers: { 'content-type': 'application/octet-stream', 'cache-control': 'no-store' },
  });
}

/** POST /send goes straight to the mailbox. */
async function unsigned(request, env) {
  const no = await busy(request, env);
  if (no) return no;
  const letter = readLetter((name) => request.headers.get(name));
  const size = Number(request.headers.get('content-length'));
  if (!letter || !(size > 0)) return 400;
  if (size > maxLetter(readConfig(env))) return 413;
  const body = Buffer.from(await request.arrayBuffer()).toString('base64');
  return mailbox(env, letter.to).slip(letter, body);
}

const say = (status) => new Response(null, { status });

export default {
  async fetch(request, env) {
    const { pathname, protocol, hostname } = new URL(request.url);
    if (protocol === 'http:' && (hostname.endsWith('.workers.dev') || hostname === 'nudge.turningkeys.app')) return say(403);
    if (request.method === 'GET' && pathname === '/download' && env.RELEASES) {
      const latest = await env.RELEASES.get('latest.json');
      if (!latest) return say(503);
      const { code } = JSON.parse((await latest.json()).manifest);
      if (!Number.isSafeInteger(code) || code <= 0 || code > 999999999) return say(503);
      return new Response(null, {
        status: 302,
        headers: { location: '/update/apk/' + code, 'cache-control': 'no-store' },
      });
    }
    if (pathname === '/health') return say(200);
    if (pathname === '/.well-known/assetlinks.json') return env.APP_CERT ? appLinks(env.APP_CERT, env.APP_ID) : say(404);
    if (request.method === 'GET' && pathname.startsWith('/stickers/')) return stickers(pathname, env.RELEASES);
    if (request.method === 'GET' && (pathname === '/' || pathname === '/add')) {
      // Only Nudge's own server has the app. Others point to it.
      const { body, headers } = await invitePart(env.RELEASES ? undefined : readConfig(env).appSite);
      return new Response(body, { headers });
    }
    if (request.method === 'GET' && pathname.startsWith('/update/')) return update(pathname, env);
    if (request.method === 'GET' && pathname === '/offer') return keyBehind(request, env);
    if (request.method === 'POST' && pathname === '/send') return say(await unsigned(request, env));
    if (pathname !== '/ws') return say(404);
    const offered = (request.headers.get('sec-websocket-protocol') ?? '').split(/\s*,\s*/);
    if (request.headers.get('upgrade')?.toLowerCase() !== 'websocket' || !offered.includes('xmpp'))
      return say(400);
    // Phones send no Origin. Refusing browsers stops other sites connecting.
    if (request.headers.has('origin')) return say(403);
    const id = request.headers.get('x-nudge-id');
    if (!isId(id)) return say(400);
    const { success } = await env.CONNECTS.limit({
      key: network(request.headers.get('cf-connecting-ip') ?? 'unknown'),
    });
    return success ? mailbox(env, id).fetch(request) : say(429);
  },
};
