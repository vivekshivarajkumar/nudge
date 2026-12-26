import { createServer } from 'node:http';
import { WebSocketServer } from 'ws';
import { invitePart } from './invite-page.js';
import { Counter } from './limits.js';
import { openDb } from './node-db.js';
import { Queue } from './queue.js';
import { Router } from './router.js';
import { Stream } from './stream.js';

export async function startServer(config) {
  const db = openDb(config.dbFile);
  const queue = new Queue(db.sql, config);
  const router = new Router(queue);
  const perIp = new Counter(config.maxPerIp);

  const page = await invitePart(config.appSite);

  const http = createServer({ headersTimeout: 10_000, requestTimeout: 10_000 }, (req, res) => {
    if (req.method === 'GET' && (req.url === '/' || req.url === '/add'))
      return res.writeHead(200, page.headers).end(page.body);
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
    const forwarded = String(req.headers['x-forwarded-for'] ?? '').split(',').at(-1).trim();
    const ip = (config.trustProxy && forwarded) || req.socket.remoteAddress;
    if (!perIp.add(ip)) return refuse(socket, '429 Too Many Requests');
    socket.once('close', () => perIp.remove(ip));
    wss.handleUpgrade(req, socket, head, (ws) => {
      ws.alive = true;
      ws.on('pong', () => (ws.alive = true));
      const wire = {
        send: (text) => ws.readyState === 1 && ws.send(text),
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
    for (const ws of wss.clients) {
      if (!ws.alive) ws.terminate();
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
    async stop() {
      clearInterval(ping);
      clearInterval(sweep);
      for (const ws of wss.clients) ws.terminate();
      await new Promise((done) => http.close(done));
      db.close();
    },
  };
}
