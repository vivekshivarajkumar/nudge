<p align="center">
  <img src="docs/banner.webp" alt="Nudge. Say it with a sticker." width="800">
</p>

<p align="center">
  A small, private chat app for Android, made for the people you talk to every day.<br>
  End-to-end encrypted. No phone number, no password, and a server anybody can run.
</p>

<p align="center">
  <a href="https://nudge.fastapps.workers.dev"><b>Download for Android</b></a> &nbsp;·&nbsp;
  <a href="#how-it-works">How it works</a> &nbsp;·&nbsp;
  <a href="#run-your-own-server">Run your own server</a> &nbsp;·&nbsp;
  <a href="#build-the-app">Build it</a>
</p>

<p align="center">
  <img src="docs/nudge.gif" alt="A chat in Nudge: a sticker, a heart reaction, words sent as lettering, a heart nudge and a new chat theme" width="320">
</p>

## What is Nudge?

Nudge is for quick, warm messages. Tap a sticker to answer, double-tap to send a heart, or type a few words and send them as lettering. Your messages are locked on your phone before they leave it, and only your friend's phone can open them.

There is nothing to sign up for. Type a name and send a friend your link.

<table>
  <tr>
    <td align="center"><img src="docs/chats.webp" alt="The chat list" width="240"><br><b>Your people</b><br>No ads and no feed. Just the chats.</td>
    <td align="center"><img src="docs/chat.webp" alt="A chat with the Movie night theme" width="240"><br><b>Stickers and lettering</b><br>Plus voice messages, GIFs, reactions and replies.</td>
    <td align="center"><img src="docs/themes.webp" alt="The list of chat themes" width="240"><br><b>Themes you share</b><br>Pick one and the chat changes for both of you.</td>
  </tr>
  <tr>
    <td align="center"><img src="docs/stickers.webp" alt="The sticker shop" width="240"><br><b>Sticker packs</b><br>Add packs, or make your own from pictures.</td>
    <td align="center"><img src="docs/hidden.webp" alt="Setting a pattern for hidden chats" width="240"><br><b>Hidden chats</b><br>Tap the face beside Nudge and draw your pattern.</td>
    <td align="center"><img src="docs/verify.webp" alt="Checking a friend's identity" width="240"><br><b>Know it is really them</b><br>Scan each other's code once, in person.</td>
  </tr>
</table>

## How it works

```mermaid
flowchart LR
    A["Your phone<br/>locks the message"] -- "locked" --> S["Nudge server<br/>keeps it until they are online<br/>cannot read it"]
    S -- "locked" --> B["Your friend's phone<br/>unlocks it"]
```

1. **Your phone makes your ID.** It is a public key, not a phone number. The secret half stays on your phone.
2. **You share a link.** Your friend opens it, you accept, and the two phones agree on keys only they have.
3. **Every message is locked with a new key.** Stickers, voice and pictures too.
4. **The server passes it on.** It holds locked messages until your friend's phone is online, and is normally not told who sent them.
5. **Notifications come over Nudge's own connection.** No Firebase.

There is no backup. Logging out, uninstalling or losing the phone means starting again with a new ID.

## Get started

**[Download Nudge](https://nudge.fastapps.workers.dev)** (Android 8 or newer)

1. Open the link on your phone and tap **Get Nudge for Android**.
2. Open the downloaded file. Android asks you to allow installs from your browser, because Nudge is not in the Play Store.
3. Tap **Install**, open Nudge, type your name and tap **Continue**. You are on **nudge-main** unless you tap **Edit** and enter another server.

**Add a friend:** tap **Invite your people** on Chats and send the link. They install Nudge, tap the same link again and choose **Add friend**. If a web page opens instead, choose **Open in Nudge** there. Next to each other? Tap **+**, then **Scan a code**.

**Good to know**

- Double-tap a message to react with a heart, or the background to send a heart nudge.
- Tap the Nudge wordmark for app colors, or the palette in a chat for a theme you both see.
- Pin, hide, rename, reorder or merge sticker packs in the **Stickers** tab.
- GIFs come from GIPHY, which sees what you look at there. Opening a chat alone does not load GIFs.

## How messages are protected

- **Contents:** messages, voice and pictures are encrypted on the phone with the Olm double ratchet (vodozemac), then signed and sealed with libsodium. The server cannot read them.
- **Quantum computers:** a second lock (X-Wing, ML-KEM-768 with X25519) protects contents against somebody who records them now. It starts once both phones have been online. Identity signatures and the outer seal, which holds the sender's ID, are not quantum-safe.
- **Who writes to whom:** phones hand in messages without signing in, so the server is normally not told the sender. Without a working key, such as with an old invite, the app falls back to a signed-in connection that shows it. A hostile server can force this.
- **What the server sees:** who receives mail, when, roughly how much, and each phone's network address. From that it can guess who is talking.
- **Verify identity:** scan each other's code in person and a blue tick appears beside your friend's name. Only your own scan can add it.
- **Strangers:** they get no answer until you accept them, because an answer would show that you are online. Requests are limited, and strangers cannot fill the part of your mailbox kept for friends. **Block** deletes the chat, ignores the person and does not tell them.
- **Hidden chats:** locked with your pattern (Argon2id) and a secret from the phone's secure storage. Which IDs are hidden stays readable, and photos and stickers are only out of sight. A longer pattern holds longer.
- **On the phone:** chats and media are stored encrypted. Nothing protects what is on screen or in the memory of a hacked phone.
- **Dates:** a friend can shift a message's time by up to about an hour, and further if they also control the server.
- **Privacy settings:** read receipts, online and typing start off.

The first message to a new friend waits until they accept and both phones have been online. Nudge's own parts, including the quantum lock, have not been reviewed by anybody outside, so avoid high-risk use.

Found a hole? See [SECURITY.md](SECURITY.md).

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

One command starts two containers: the Nudge server, where messages wait in a Docker volume, and [Caddy](https://caddyserver.com), which gets the HTTPS certificate. The app only connects over HTTPS. If something in front already handles that, such as Cloudflare Tunnel or your own proxy, the server container is enough on its own. See [server/README.md](server/README.md).

Then open Nudge, tap **Edit** beside **Using nudge-main** and enter the address. Friends must be on the same server, because servers do not talk to each other. More in [server/README.md](server/README.md).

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

[MIT](LICENSE). Some sticker packs use generated artwork ([prompts](app/tool/sticker-prompts.md)). Lettering in the Kylo packs is Rubik (SIL Open Font License).

To add or publish sticker packs, see [CONTRIBUTING.md](CONTRIBUTING.md#sticker-packs).
