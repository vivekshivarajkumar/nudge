# Nudge chat server

A small XMPP-over-WebSocket server (RFC 7395). It only passes on encrypted one-to-one messages.

    npm install
    npm start     # listens on 127.0.0.1:5280
    npm test

## How it works
- **Sign-in:** an ID is a public key. The server sends a random challenge and the phone signs it. There are no passwords or phone numbers to steal.
- **Messages:** sealed on the phone. The server cannot read them. It stores each one until the receiving phone confirms it has saved it, then deletes it.
- **Limits:** message size, speed, connections per address, queue size, and one sender's share of a queue. All in `src/config.js`, set by environment variables.

| File | Job |
| --- | --- |
| `src/server.js` | HTTP, WebSocket upgrade, pings |
| `src/stream.js` | one phone's XMPP connection |
| `src/identity.js` | IDs and signature checks |
| `src/router.js` | who is online |
| `src/queue.js` | waiting messages (SQL) |
| `src/node-db.js` | SQLite on Node |
| `src/worker.js` | everything Cloudflare |
| `src/limits.js` | flood control |

## Two ways to run it
The protocol code is shared. `npm test` checks the Node version; the same tests run against the Worker with `npx wrangler dev --port 8799 --var DOMAIN:chat.test --var RATE_PER_SEC:1000 --var RATE_BURST:2000`, then `WORKER_PORT=8799 npm test`.

- **Node:** `src/server.js`, one SQLite file.
- **Cloudflare:** `src/worker.js`, with `wrangler.jsonc` for your own server and `wrangler.main.jsonc` for Nudge main. Each phone has its own Durable Object holding its connection and its own SQLite queue. It is not D1.

## Your own server
The steps are in the [main README](../README.md#run-your-own-server). Good to know:

- **Cloudflare:** change `name` in `wrangler.jsonc` to change the address. The server takes its name from the address it is reached at.
- **Node or Docker:** `DOMAIN` is the exact name people enter, without a port. Phones sign it when they sign in, so a wrong one refuses everybody.
- **Without Docker:** `DOMAIN=chat.example.com TRUST_PROXY=1 npm start`, behind any proxy that adds HTTPS and `X-Forwarded-For`. The app refuses a server without HTTPS.
- **Check it:** `https://chat.example.com/health` answers 200.
- **Invites:** `/add` is the page behind an invite link. Your server's page sends new people to Nudge main for the app. Set `APP_SITE` to change that.
- App updates always come from Nudge main.

## App updates
Only for Nudge main. `npm run deploy:main` puts the server online, and needs `CLOUDFLARE_ACCOUNT_ID` in `.env`. APKs live in the R2 bucket `nudge-releases`. `tool/publish-update.js` signs and uploads one. The app accepts only updates signed with the release key, and Android only accepts an APK signed like the installed one. Losing either key means nobody can be updated, so keep copies of both off this computer.

## Not a full XMPP server
It has its own sign-in mechanism and no rosters, presence, groups or federation, so ordinary Jabber apps cannot connect.

## Limits
- The Node version runs as one process. Growing past one machine means replacing `Router` and `Queue` with shared versions.
- The server can still see who messages whom, when, and roughly how much.
- Upgraded phones use Olm for forward secrecy. The relay treats encrypted frames as opaque. Coordinate both app upgrades and drain old-format traffic first.
- The relay hashes mailbox identifiers, scopes sender tags to a mailbox and hashes retry IDs. Someone who knows the public IDs can still match them. The Cloudflare runtime uses the receiving phone's ID for routing. The queue does not store IP addresses.
- Existing queue rows migrate when the queue opens. Account for older database copies and backups separately. Rolling back the server without migrating the tags back will strand queued rows.
- Acknowledgement deletes the row. Pending messages default to three days (previously 14). Set `QUEUE_DAYS` to override. Timestamps round down to the hour, and expiration runs on a schedule. The Worker sweeps daily, so delivery and deletion times can vary.
- Get an independent security review.
