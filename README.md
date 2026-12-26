# Nudge

A small, sticker-first chat app for Android, with end-to-end encryption and a server anybody can run.

- No phone number and no password. Your ID is a public key made on your phone.
- Stickers, nudges, voice messages, chat themes and hidden chats.
- Notifications come over the app's own connection. No Firebase.
- Use Nudge main, or choose **Self-hosted** at login and enter your own server.

## Get the app

**[Download Nudge for Android](https://nudge.fastapps.workers.dev)** (Android 8 or newer)

1. Open the link on your phone and tap **Get Nudge for Android**.
2. Open the downloaded file. Android asks you to allow installs from your browser, because Nudge is not in the Play Store.
3. Tap **Install**, open Nudge, type your name and tap **Continue**. Leave the server on **Nudge main**.

**Add a friend:** tap **Share my link** and send it to them. They install Nudge, tap the same link again, then choose **Open in Nudge** and **Add friend**.

**GIFs** — Tap GIF in the sticker tray to search 24 bundled reactions offline. Tapping a result sends the animated file through encrypted chat. To browse more, choose GIPHY online. This opens an external website inside Nudge. GIPHY sees activity there. Sharing a GIF from the website sends its public link, which the other person can tap to open. No API key is required. Rebuild the bundled animations on macOS by running `swift tool/gifs.swift` from `app/`.

**Stickers:** Open the sticker shop from the tray and search by language, pack or phrase. Tap a pack and choose **Open in chat** to jump to it. Suggestions run on your phone. Flirty packs appear only when browsing. Older messages keep their original artwork. Both people need an app version containing a new sticker to see it.

**Chat themes:** Tap the palette in a chat. Either person can change the theme for that conversation. Both phones need a version with shared themes. Changes sync after reconnecting. Plain follows each phone's own app colors.

**Update:** Profile, then **Check for updates**.

There is no backup. Logging out, uninstalling or losing the phone means starting again with a new ID.

## Run your own server

**Cloudflare**, no machine needed:

```sh
cd server
npm install
npx wrangler login
npm run deploy
```

It prints your address, like `https://nudge.your-name.workers.dev`.

**Docker**, on a machine with ports 80 and 443 open and a name that points to it:

```sh
cd server
DOMAIN=chat.example.com docker compose up -d --build
```

Caddy gets the HTTPS certificate. Messages wait in a Docker volume.

Then open Nudge, choose **Self-hosted** and enter the address. Friends must be on the same server, because servers do not talk to each other. More in [server/README.md](server/README.md).

## How messages are protected

**Upgrade both phones together.** Let pending messages arrive before upgrading. This source version preserves saved chats and IDs. It rejects old-format messages still in transit. The first new message waits for both phones to exchange setup messages through the server. After setup, either person can send while the other is offline.

New messages, attachments and chat signals use the Olm double ratchet through vodozemac. Nudge signs and seals each frame to the other phone with libsodium. After a message key is consumed and discarded, stealing the long-term identity key alone does not reveal that message from recorded traffic. Older traffic and history saved on a phone have different protections.

**Verify a friend in person.** Open their profile from the chat, choose **Verify identity** on both phones and take turns scanning the other screen. Each QR code signs both IDs in a specific order. Each phone saves its own verification result. Verify again if either ID changes. A screenshot can be forwarded, so check the phone in person.

**On the phone.** Hidden chat records use a separate random key in platform secure storage. The app can load this key for background delivery. The pattern and fingerprint control the screen. They do not prevent an attacker controlling the running app from reading hidden chats. Media has its own key shared across chats. Existing media upgrades when first read.

**Privacy limits.** New profiles start with read receipts, presence and typing indicators off. The relay still sees routing IDs, network addresses, approximate sizes and timing. Queued records use pseudonyms and hourly timestamps. See the [server retention details](server/README.md#limits).

[Least Authority reviewed vodozemac](https://leastauthority.com/blog/audit-of-matrix-vodozemac/). Nudge's setup exchange, storage, bindings and app integration have not had an independent security review. Avoid high-risk use.

Found a hole? See [SECURITY.md](SECURITY.md).

## Build the app

Needs Flutter 3.50, the Android SDK, NDK 28.2.13676358 and a current stable Rust toolchain installed through rustup.

```sh
cd app
flutter pub get
flutter run      # expects a server on ws://127.0.0.1:5280, see below
```

For a phone or emulator, start the server and pass the port through:

```sh
cd server && npm install && npm start
```

```sh
adb reverse tcp:5280 tcp:5280
```

Release builds need your own signing keys, so they cannot replace the official app. See [app/README.md](app/README.md).

## Tests

```sh
cd server && npm install && npm test
```

```sh
cd app && flutter pub get && tool/build-olm-host.sh && flutter test
```

## Licence

[MIT](LICENSE). The illustrated sticker packs use generated artwork bundled in the app. The [art prompts](app/tool/sticker-prompts.md) describe each pack. Legacy stickers, icons and sounds are drawn or generated in code.
