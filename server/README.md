# Nudge chat server

A small XMPP-over-WebSocket server (RFC 7395). It only passes on encrypted messages.

    npm install
    npm start     # listens on 127.0.0.1:5280
    npm test

## Turning Keys 1.5

Run the matching client with a fresh Node database. The Worker uses a fresh `tk15:` prefix for every mailbox so old queues stay isolated until they expire. No legacy compatibility or automatic conversion is provided. Both unsigned endpoints require `x-nudge-version: 15`. Authentication, the encrypted stanza namespace and link format have changed. See the [protocol](../docs/turning-keys-1.5.md).

## How it works
- **Sign-in:** an ID is a public key. The server sends a random challenge and the phone signs it. There are no passwords or phone numbers to steal.
- **Messages:** sealed on the phone. The server cannot read them. It stores each one until the receiving phone confirms it has saved it, then deletes it.
- **Mailboxes:** a phone has a separate ID for every friend, group and invite link. Each one is a mailbox that signs in on its own connection. The server is not told which of them belong together.
- **Handing in mail:** `POST /send` takes a message without a sign-in, from anybody who has a key to the mailbox. Headers: `x-nudge-to`, `x-nudge-door` (the key), `x-nudge-mid`, and `x-nudge-live: 1` for things that are not stored. There is no other way to send.
- **Answers:** 204 stored, 400 malformed, 403 wrong key or a web page asking, 408 too slow, 413 too big, 429 too fast, 500 server trouble, 507 full.
- **Public keys behind links:** `GET /offer`, with `x-nudge-to` and `x-nudge-door`, answers with the public key that a new friend needs. The link has its fingerprint, so the server cannot swap it.
- **Limits:** message size, speed, connections per address, queue size, and one sender's share of a queue. All in `src/config.js`, set by environment variables.

| File | Job |
| --- | --- |
| `src/server.js` | HTTP, WebSocket upgrade, pings |
| `src/stream.js` | one phone's XMPP connection |
| `src/identity.js` | IDs and signature checks |
| `src/unsigned.js` | handing in mail, and the keys behind links |
| `src/router.js` | who is online |
| `src/queue.js` | waiting messages (SQL) |
| `src/node-db.js` | SQLite on Node |
| `src/worker.js` | everything Cloudflare |
| `src/limits.js` | flood control |

## Two ways to run it
The protocol code is shared. `npm test` checks the Node version; the same tests run against the Worker with `npx wrangler dev --port 8799 --var DOMAIN:chat.test --var RATE_PER_SEC:1000 --var RATE_BURST:2000`, then `WORKER_PORT=8799 npm test`.

- **Node:** `src/server.js`, one SQLite file.
- **Cloudflare:** `src/worker.js`, with `wrangler.jsonc` for your own server and `wrangler.main.jsonc` for `nudge.turningkeys.app`. `wrangler.trial.jsonc` is for trying a version out with a separate test app. Each mailbox has its own Durable Object holding its connection and its own SQLite queue. It is not D1.

## Your own server
The steps are in the [main README](../README.md#run-your-own-server). Good to know:

- **Cloudflare:** change `name` in `wrangler.jsonc` to change the address. The server takes its name from the address it is reached at.
- **Node or Docker:** `DOMAIN` is the exact name people enter, without a port. Phones sign it when they sign in, so a wrong one refuses everybody.
- **Without Docker:** `DOMAIN=chat.example.com TRUST_PROXY=1 npm start`, behind any proxy that adds HTTPS and `X-Forwarded-For`. The app refuses a server without HTTPS.
- **One container:** `docker compose` starts two, this server and Caddy for HTTPS. If something in front already adds HTTPS, run only the server: `docker build -t nudge-server .` then `docker run -d --restart unless-stopped -e DOMAIN=chat.example.com -e TRUST_PROXY=1 -p 127.0.0.1:5280:5280 -v nudge-messages:/app/data nudge-server`, and point the proxy at port 5280.
- **Check it:** `https://chat.example.com/health` answers 200.
- **Invites:** `/add` is the page behind an invite link. Your server's page sends new people to `nudge.turningkeys.app` for the app. Set `APP_SITE` to change that. `APP_CERT` (Worker) is the SHA-256 of the app's signing certificate; with it, Android opens the links in the app.
- App updates always come from `nudge.turningkeys.app`.

## App updates
Only for `nudge.turningkeys.app`. `npm run deploy:main` puts the server online, and needs `CLOUDFLARE_ACCOUNT_ID` in `.env`. APKs live in the R2 bucket `nudge-releases`. `tool/publish-update.js` signs and uploads one. The app accepts only updates signed with the release key, and Android only accepts an APK signed like the installed one. Losing either key means nobody can be updated, so keep copies of both off this computer.

## Not a full XMPP server
It has its own sign-in mechanism and no rosters, presence, groups or federation, so ordinary Jabber apps cannot connect.

## Limits
- The Node version runs as one process. Growing past one machine means replacing `Router` and `Queue` with shared versions.
- The server sees who receives mail, when, roughly how much, and from which network address. It is never told the sender. Each phone keeps one connection per friend and group open, so somebody who watches the addresses can guess which mailboxes belong together.
- Behind your own proxy, pass on `/send` as well as `/ws`. Do not log request headers: `x-nudge-door` is a key.
- Switch the relay and clients together. Clients must support Turning Keys 1.5.
- Phones on one address may open 500 connections. Set `MAX_PER_IP` for more.
- Mailbox IDs are stored hashed. Someone who knows an ID can still look for it. Beside each message is a short tag of the key it came with, so the server can tell one writer's messages in a mailbox from another's. Cloudflare uses the mailbox ID for routing. No IP addresses are stored.
- Old clients cannot collect pending mail after cutover. They are deleted once they are too old. Mailboxes that no phone opens for six months are forgotten.
- Acknowledgement deletes the row. Pending messages default to three days. Set `QUEUE_DAYS` to override. Timestamps round down to the hour, the phone is told that hour, and expiration runs on a schedule. The Worker sweeps daily, so delivery and deletion times can vary.


The production Worker also serves `nudge.fastapps.workers.dev` for old invitations and updates. Keep both names on the same Worker and mailbox namespace. Each connection uses the actual hostname during sign-in. The `/download` route redirects to the APK named by the current release manifest.

The [Turning Keys website](../site/) is a separate static deployment at [turningkeys.app](https://turningkeys.app). Its video handler supports seeking without a third-party embed.
