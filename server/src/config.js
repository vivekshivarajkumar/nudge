/** Settings, from process.env on Node or the Worker's variables on Cloudflare. */
export function readConfig(env) {
  const num = (name, fallback) => {
    const n = Number(env[name] ?? fallback);
    if (!Number.isFinite(n) || n < 0) throw new Error(`${name} must be a number`);
    return n;
  };
  return {
    domain: env.DOMAIN ?? 'localhost',
    // Where the invite page sends people who do not have the app yet.
    appSite: env.APP_SITE ?? 'https://nudge.fastapps.workers.dev/',
    // Loopback only by default. In production a TLS proxy sits in front.
    host: env.HOST ?? '127.0.0.1',
    port: num('PORT', 5280),
    // Only behind your own proxy: take the client address from X-Forwarded-For.
    trustProxy: env.TRUST_PROXY === '1',
    dbFile: env.DB_FILE ?? 'data/queue.db',
    maxStanza: num('MAX_STANZA', 64 * 1024),
    maxQueue: num('MAX_QUEUE', 1000),
    queueDays: num('QUEUE_DAYS', 3),
    // Any name. Mail that waits when a mailbox first sees it is erased, once.
    eraseOnce: env.ERASE_ONCE,
    // Every chat has a mailbox and so a connection, and phones share addresses.
    maxPerIp: num('MAX_PER_IP', 500),
    authMs: num('AUTH_MS', 10_000),
    // Only for phones that say nothing. The app pings every 4 minutes itself.
    pingMs: num('PING_MS', 300_000),
    ratePerSec: num('RATE_PER_SEC', 10),
    rateBurst: num('RATE_BURST', 60),
    // Unsigned mail, per address. Phones on one network share it.
    mailPerSec: num('MAIL_PER_SEC', 20),
    mailBurst: num('MAIL_BURST', 300),
  };
}
