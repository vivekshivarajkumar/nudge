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

## Turning Keys 1.5 in Nudge 5.0.4

The [signed Android release](https://nudge.fastapps.workers.dev/update/apk/45) is Nudge 5.0.4, build 45. It requires a matching Turning Keys 1.5 relay.

**Upgrading from an initialized 5.0.x installation keeps your chats and groups.** You can reuse a saved identity across chats and groups. Group owners can [copy a link or send it to selected chats](docs/group-identities.md). Creating a group sends nothing.

**From 4.x or earlier, save anything important before updating.** To continue in 5.0, you must confirm a fresh start on your phone. This permanently deletes old chats, including hidden chats, friends, groups and their keys. Your profile, theme and sticker packs stay. You will need to exchange new invitations, recreate groups and verify contacts again. See the [wire specification and verification limits](docs/turning-keys-1.5.md).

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

1. **You share a link.** Your phone makes a new ID for it, a public key instead of a phone number. The secret half stays on your phone.
2. **Your friend opens it.** Their phone makes an ID too, and the two phones agree on keys only they have.
3. **Every message is locked with a new key.** Stickers, voice and pictures too.
4. **The server passes it on.** It holds locked messages until your friend's phone is online, and is not told who sent them.
5. **Notifications come over Nudge's own connection.** No Firebase.
6. **In a group,** your phone sends the message to each person separately, locked for them alone. The server keeps no list of groups.

Messages disappear after 24 hours. For each chat you can choose 7 days or never instead.

There is no backup. Logging out, uninstalling or losing the phone means starting again.

## Get started

**[Download Nudge](https://nudge.fastapps.workers.dev)** (Android 8 or newer)

1. Open the link on your phone and tap **Get Nudge for Android**.
2. Open the downloaded file. Android asks you to allow installs from your browser, because Nudge is not in the Play Store.
3. Tap **Install**, open Nudge, type your name and tap **Continue**. You are on **nudge-main** unless you tap **Edit** and enter another server.

**Add a friend:** tap **Invite your people** on Chats and send the link. They install Nudge, tap the same link again and choose **Add friend**. A link works for one friend and for 24 hours, so make a new one for each. If a web page opens instead, choose **Open in Nudge** there. Next to each other? Show your code from Profile, and your friend taps **Scan a code or paste a link**.

**Make a group:** tap the people icon at the top of Chats. The creator owns the group. Only the owner can invite, approve requests from a shared link, remove members, change group settings or transfer ownership. Groups hold up to 32 people. Transfer before leaving to keep administration available.

**Good to know**

- Long-press your own sent text and choose **Edit**. You can edit up to 10 times within 24 hours. Tap **Edited** to see earlier versions. The history disappears with the message.
- Tap the quote in a reply to jump to the original message.
- Long-press a message and choose **Forward** to send a single copy. Check the destination and the name you will use before confirming.
- Tap a friend's name, then **Disappearing messages**, to choose how long messages stay. It counts for both of you. In a group, the owner chooses.
- Double-tap a message to react with a heart, or the background to send a heart nudge.
- The small circle on the bottom right of a chat picture shows the identity you use in that conversation. Tap either picture to open the chat. Under **Invite your people**, open **All identities** to filter by one or more names. Tap **×** to clear the filter.
- To browse themes, tap the arrow beside **Nudge** or go to **Profile → App → Theme**. Swipe sideways to browse, then tap the centre card to apply a theme. The app starts in light mode. Turn on **Dark mode** in Profile to change it.
- In Bubble, tap the multicoloured circle to choose a colour. Swipe up over the colours or the chat list to close the panel and keep your choice.
- Tap the palette in a chat for a theme you both see.
- Tap the grid beside a sticker, GIF, video preview, large emoji or lettering to cover just that message on this phone. Illustrated themes use their own patterns. Plain chats use a grid. Tap the eye to reveal it again. Anyone who can open the chat can undo the cover.
- Pin, hide, rename, reorder or merge sticker packs in the **Stickers** tab.
- GIFs come from GIPHY, which sees what you look at there. Opening a chat alone does not load GIFs.

## How messages are protected

- **Contents:** messages, voice and pictures are encrypted on the phone with the [Nudge PQ Ratchet](#nudge-pq-ratchet), then sealed for the mailbox with libsodium. The server cannot read them.
- **Quantum computers:** contents, IDs and the start of every chat use keys that are made against them, together with the ones used everywhere today. What still uses only today's keys is in [the known limits](docs/ratchet.md#known-limits).
- **Your ID** changes with each direct chat and group. Within a group, each pair of members uses separate mailbox identities and keys at both ends. The group membership record lets members verify introductions and ownership changes.
- **Who writes to whom:** phones hand in messages without signing in, so the server is not told the sender. It is not told either which mailboxes belong to one phone.
- **What the server sees:** which mailbox gets mail, when, roughly how much, and each phone's network address only if that person turned off **Hide my IP address**, which sends everything through Tor. From that it can guess which mailboxes belong together and who is talking.
- **Your link is a key.** Whoever opens it first can use it. Send it over something you trust, or show it as a code.
- **Verify identity:** scan each other's code in person and a blue tick appears beside your friend's name. Only your own scan can add it.
- **Strangers:** nobody can write to you without one of your links, and each works once. **Block** deletes the chat and its mailbox and does not tell them.
- **Disappearing messages:** for your friend the time starts when a message arrives, for you when it has left your phone. One that could not be sent yet waits. Phones delete their own copies, so a friend can still take a screenshot or use a changed app.
- **Hidden chats:** locked with your pattern (Argon2id) and a secret from the phone's secure storage. Which IDs are hidden stays readable, and photos and stickers are only out of sight. A longer pattern holds longer.
- **On the phone:** chats and media are stored encrypted. Nothing protects what is on screen or in the memory of a hacked phone.
- **Dates:** a friend can shift a message's time by up to about an hour, and further if they also control the server.
- **Privacy defaults** in Profile control online status, last seen, typing, read and delivery receipts. All five start off. Open **Chat privacy** from a friend or group to inherit or override each one. Internal acknowledgements and automatic key renewal stay on.
- **Files** up to 600,000 bytes can be sent in chats and groups. Tap the paperclip beside the message field to preview before sending. Tap a video to play it. A copy you save outside Nudge stays there when the original disappears.
- **Limited photos and videos** can be opened one, two or three times per recipient in updated Nudge. Closing the viewer or leaving the app ends a view. In the Android viewer, screenshots, saving and forwarding are disabled. Another camera or a modified client can still make a copy. Send regular files if the recipient uses an older app.

Nudge's own parts, including the ratchet and groups, have not been reviewed by anybody outside, so avoid high-risk use.

Found a hole? See [SECURITY.md](SECURITY.md).

## Nudge PQ Ratchet

One post-quantum double ratchet, with one kind of key exchange: X-Wing, which is ML-KEM-768 and X25519 together. What you share stays one link.

```mermaid
sequenceDiagram
    participant A as Your phone
    participant B as Your friend's phone
    B->>A: a link with the fingerprint of a public key
    A->>B: a secret for that key + my new public key
    B->>A: a check that only the owner of my ID can open
    A->>B: message + a new secret + my new public key
    B->>A: reply + a new secret + their new public key
```

- **Every message has its own key,** deleted after use. Stolen keys do not open old messages.
- **Every turn brings new keys.** After one back-and-forth, stolen keys are worth nothing.
- **Both locks have to break:** the one used everywhere today, and the one made against quantum computers.
- **Every start is checked,** so nobody can begin a chat under somebody else's ID.
- **No name on the envelope.** No message is signed, and only the friend can read who a message is from.

How it works, what it costs and how it compares: [docs/ratchet.md](docs/ratchet.md).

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

Needs Flutter 3.50, the Android SDK and NDK 28.2.13676358.

It also needs Rust with the Android targets. `app/tool/build-tor.sh` builds the part with Tor and the ML-DSA signatures, and the app does not start without it.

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
cd app && sh tool/build-tor.sh mac && flutter pub get && flutter test
```

## Licence

The code and the sticker packs in this repository are under the [MIT licence](LICENSE). These are not:

- **The name and the logo.** The licence gives no right to call your own version "Nudge" or to use its logo.
- **Fonts.** They keep the SIL Open Font License, see [app/assets/fonts/licences](app/assets/fonts/licences). Lettering in the Kylo packs is Rubik, under the same licence.
- **Libraries.** Each keeps its own licence. The app lists them under Profile → Advanced settings → Licenses.
- **The code scanner on Android** is Google ML Kit. It is not open source and has [Google's terms](https://developers.google.com/ml-kit/terms).

Some sticker packs use generated artwork ([prompts](app/tool/sticker-prompts.md)).

To add or publish sticker packs, see [CONTRIBUTING.md](CONTRIBUTING.md#sticker-packs).
