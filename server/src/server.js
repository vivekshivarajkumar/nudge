import { createServer } from 'node:http';
import { WebSocketServer } from 'ws';
import { invitePart } from './invite-page.js';
import { Bucket, Counter, network } from './limits.js';
import { openDb } from './node-db.js';
import { Queue } from './queue.js';
import { Router } from './router.js';
import { Stream } from './stream.js';
import { maxLetter, readAsk, readLetter, WRONG_DOOR } from './unsigned.js';

// Waiting to go out to one phone. A full window of 100 messages fits.
const MOST_WAITING = 12_000_000, MOST_LIVE = 256_000;

export async function startServer(config) {
  const db = openDb(config.dbFile);
  const queue = new Queue(db.sql, config);
  const router = new Router(queue);
  const perIp = new Counter(config.maxPerIp);
  const mail = new Map(); // address -> Bucket
  const address = (req) => {
    const forwarded = String(req.headers['x-forwarded-for'] ?? '').split(',').at(-1).trim();
    return network((config.trustProxy && forwarded) || req.socket.remoteAddress || 'unknown');
  };

  /** POST /send. Nothing about the caller is stored or logged. */
  const unsigned = async (req) => {
    if (req.headers.origin) return 403;
    const ip = address(req);
    if (!mail.has(ip)) mail.set(ip, new Bucket(config.mailPerSec, config.mailBurst));
    if (!mail.get(ip).take()) return 429;
    const letter = readLetter((name) => req.headers[name]);
    if (!letter) return 400;
    // Read even when the door is wrong: hanging up halfway can reach the phone
    // as a broken connection, and it would never learn that its key is old.
    const opens = queue.opens(letter.to, letter.door);
    const parts = [];
    let size = 0;
    for await (const part of req) {
      if ((size += part.length) > maxLetter(config)) return 413;
      if (opens) parts.push(part);
    }
    if (!opens) return WRONG_DOOR;
    return size ? router.slip(letter, Buffer.concat(parts).toString('base64')) : 400;
  };

  /** GET /offer. As above, the caller is nobody. */
  const offered = (req, res) => {
    const say = (status) => void res.writeHead(status).end();
    if (req.headers.origin) return say(403);
    const ip = address(req);
    if (!mail.has(ip)) mail.set(ip, new Bucket(config.mailPerSec, config.mailBurst));
    if (!mail.get(ip).take()) return say(429);
    const ask = readAsk((name) => req.headers[name]);
    if (!ask) return say(400);
    const offer = queue.offer(ask.to, ask.door);
    if (!offer) return say(WRONG_DOOR);
    res.writeHead(200, { 'content-type': 'application/octet-stream', 'cache-control': 'no-store' });
    res.end(Buffer.from(offer, 'base64'));
  };

  const page = await invitePart(config.appSite);

  const http = createServer({ headersTimeout: 10_000, requestTimeout: 90_000 }, (req, res) => {
    if (req.method === 'GET' && (req.url === '/' || req.url === '/add'))
      return res.writeHead(200, page.headers).end(page.body);
    if (req.method === 'GET' && req.url === '/offer') return offered(req, res);
    if (req.method === 'POST' && req.url === '/send') {
      const answer = (status) => {
        // The rest of a refused letter is not read.
        if (!req.complete) res.setHeader('connection', 'close');
        res.writeHead(status).end();
      };
      return unsigned(req).then(answer, () => (req.socket.destroyed ? res.destroy() : answer(500)));
    }
    res.writeHead(req.url === '/health' ? 200 : 404).end();
  });
  const wss = new WebSocketServer({
    noServer: true,
    maxPayload: config.maxStanza,
    perMessageDeflate: false,
    handleProtocols: (offered) => (offered.has('xmpp') ? 'xmpp' : false),
  });

  const refuse = (socket, status) => socket.end(`HTTP/1.1 ${status}\r\nConnection: close\r\n\r\n`);
  http.on('upgrade', (req, socket, head) => {
    socket.on('error', () => socket.destroy());
    const offered = String(req.headers['sec-websocket-protocol'] ?? '').split(/\s*,\s*/);
    if (req.url !== '/ws' || !offered.includes('xmpp')) return refuse(socket, '400 Bad Request');
    // Phones send no Origin. Refusing browsers stops other sites connecting.
    if (req.headers.origin) return refuse(socket, '403 Forbidden');
    const ip = address(req);
    if (!perIp.add(ip)) return refuse(socket, '429 Too Many Requests');
    socket.once('close', () => perIp.remove(ip));
    wss.handleUpgrade(req, socket, head, (ws) => {
      ws.alive = true;
      // Anything a phone says will do. With a connection for every friend, a
      // ping to each would keep its radio on all day.
      for (const sign of ['ping', 'pong', 'message']) ws.on(sign, () => (ws.alive = ws.heard = true));
      const wire = {
        send(text) {
          if (ws.readyState !== 1) return;
          // A phone that signs in and never reads.
          if (ws.bufferedAmount > MOST_WAITING) return ws.terminate();
          ws.send(text);
        },
        busy: () => ws.bufferedAmount > MOST_LIVE,
        close() {
          ws.close();
          setTimeout(() => ws.terminate(), 2000).unref();
        },
      };
      const stream = new Stream(wire, { config, router, queue });
      ws.on('message', (data, binary) => stream.receive(binary ? null : data.toString()));
      ws.on('close', () => stream.closed());
      ws.on('error', () => ws.terminate());
    });
  });

  const ping = setInterval(() => {
    for (const [ip, bucket] of mail) if (bucket.full) mail.delete(ip);
    for (const ws of wss.clients) {
      if (ws.heard) ws.heard = false;
      else if (!ws.alive) ws.terminate();
      else {
        ws.alive = false;
        ws.ping();
      }
    }
  }, config.pingMs);
  queue.sweep();
  const sweep = setInterval(() => queue.sweep(), 3_600_000);

  await new Promise((done, fail) => {
    http.once('error', fail);
    http.listen(config.port, config.host, done);
  });
  return {
    port: http.address().port,
    router,
    queue,
    clients: wss.clients,
    async stop() {
      clearInterval(ping);
      clearInterval(sweep);
      for (const ws of wss.clients) ws.terminate();
      await new Promise((done) => http.close(done));
      db.close();
    },
  };
}
