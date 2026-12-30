<p align="center">
  <img src="docs/banner.webp" alt="Nudge. Say it with a sticker." width="800">
</p>

<p align="center">
  A small, private chat app for Android, made for the people you talk to every day.<br>
  End-to-end encrypted. No phone number, no password, and a server anybody can run.
</p>

<p align="center">
  <a href="https://turningkeys.app/#download"><b>Download for Android</b></a> &nbsp;·&nbsp;
  <a href="https://turningkeys.app/#film">Watch the film</a> &nbsp;·&nbsp;
  <a href="#how-it-works">How it works</a> &nbsp;·&nbsp;
  <a href="#run-your-own-server">Run your own server</a> &nbsp;·&nbsp;
  <a href="#build-the-app">Build it</a>
</p>

<p align="center">
  <img src="docs/nudge.gif" alt="A chat in Nudge: a sticker, a heart reaction, words sent as lettering, a heart nudge and a new chat theme" width="320">
</p>

## Turning Keys 1.5 in Nudge 5.0.11

The [signed Android release](https://nudge.turningkeys.app/update/apk/52) is Nudge 5.0.11, build 52. It uses [Turning Keys 1.5](docs/turning-keys-1.5.md) with a matching relay (wire value `15`).

Read the [Turning Keys 1.6 review draft and paper](https://github.com/vivekshivarajkumar/turning-keys) for the design, comparisons and [open recovery work](https://github.com/vivekshivarajkumar/turning-keys/blob/main/STATUS.md). The draft retains wire value `15`. Nudge implements part of its recovery rules.

**Upgrading from an initialized 5.0.x installation keeps your chats and groups.** The default server now uses `nudge.turningkeys.app`. Older invitations still work, and you keep any server you chose yourself. You can reuse a saved identity across chats and groups. Group owners can [copy a link or send it to selected chats](docs/group-identities.md). Only checked contacts receive direct invitations.

**From 4.x or earlier, save anything important before updating.** To continue in 5.0, you must confirm a fresh start on your phone. This permanently deletes old chats, including hidden chats, friends, groups and their keys. Your profile, theme and sticker packs stay. You will need to exchange new invitations, recreate groups and verify contacts again. See the [wire specification and verification limits](docs/turning-keys-1.5.md).

## What is Nudge?

Nudge is for quick, warm messages. Tap a sticker to answer, double-tap to send a heart, or type a few words and send them as lettering. Your phone encrypts each message separately for each recipient.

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

1. **You share a link.** Your phone makes a new ID for it from public keys. The secret half stays on your phone.
2. **Your friend opens it.** Their phone makes an ID too, and the two phones agree on keys only they have.
3. **Every message is locked with a new key.** Stickers, voice and pictures too.
4. **The server passes it on.** It holds locked messages until your friend's phone is online, and is not told who sent them.
5. **Notifications come over Nudge's own connection.** No Firebase.
6. **In a group,** your phone sends the message to each person separately, locked for them alone. The server keeps no list of groups.

Messages disappear after 24 hours. For each chat you can choose 7 days or never instead.

There is no backup. Logging out, uninstalling or losing the phone means starting again.

## Get started

**[Download Nudge](https://turningkeys.app/#download)** (Android 8 or newer)

1. Open the link on your phone and tap **Download for Android**.
2. Open the downloaded file. Android asks you to allow installs from your browser, because Nudge is not in the Play Store.
3. Tap **Install**, open Nudge, type your name and tap **Continue**. You are on **nudge.turningkeys.app** unless you tap **Edit** and enter another server.

**Add a friend:** tap **Invite your people** on Chats and send the link. They install Nudge, tap the same link again and choose **Add friend**. A link works for one friend and for 24 hours, so make a new one for each. If a web page opens instead, choose **Open Nudge** there. Next to each other? Show your code from Profile, and your friend taps **Scan a code or paste a link**.

On **Chats**, tap the **New group** icon in the top right. Name the group and choose the identity members will see. Only that identity’s contacts appear. Check the people you want to invite or leave them all unchecked to create the group alone. Switching identities clears your selection. If you create a group alone, tap **Copy link** to share it yourself or **Not now** to skip.

The creator owns the group. Only the owner can invite, approve requests from a shared link, remove members, change group settings or transfer ownership. Groups hold up to 32 people. Transfer before leaving to keep administration available.

### Names, pictures and groups

- **Choose who you are.** When sharing a friend link, showing a QR code or joining through a copied group link, tap the pencil to pick a saved identity or make a random one. Matching names and pictures can still belong to separate identities.
- **Edit an identity.** Tap your name under the chat header or go to **Profile → Advanced settings → Identities**. [Change the name or picture](docs/edit-identity.png) and tap **Save**. Chats and groups using that identity see the update. Uploaded photos stay in direct chats. Choose a drawn avatar for groups.
- **Filter Chats.** When visible chats use two or more identities, tap the picture beside **New group**. Hold and drag to reorder your identities. Pull down at the top of Chats to check the active filter. **All** shows every visible chat.
- **Check the invitation.** A direct group card uses the identity the owner knows in that chat and needs approval. Both people need 5.0.9 or later for these cards. A copied reusable link lets you choose an identity and request approval. A copied one-use link admits its first valid user. See [who sees which name](docs/group-identities.md).
- **Leave a group.** After leaving, the chat shows a notice. You can keep the messages on this phone or tap **Delete chat** and confirm permanent deletion.

### Good to know

- Long-press your own sent text and choose **Edit**. You can edit up to 10 times within 24 hours. Tap **Edited** to see earlier versions. The history disappears with the message.
- Tap the quote in a reply to jump to the original message.
- Long-press a message and choose **Forward** to send a single copy. Check the destination and the name you will use before confirming.
- Tap a friend's name, then **Disappearing messages**, to choose how long messages stay. It counts for both of you. In a group, the owner chooses.
- Double-tap a message to react with a heart, or the background to send a heart nudge.
- Tap a chat picture to open the conversation. Group pictures show up to four members. Larger groups show three faces and a count.
- To browse themes, tap the arrow beside **Nudge** or go to **Profile → App → Theme**. Swipe sideways to browse, then tap the centre card to apply a theme. The app starts in light mode. Turn on **Dark mode** in Profile to change it.
- In Bubble, tap the multicoloured circle to choose a colour. Swipe up over the colours or the chat list to close the panel and keep your choice.
- Tap the palette in a chat for a theme you both see.
- Tap the grid beside a sticker, GIF, video preview, large emoji or lettering to cover just that message on this phone. Illustrated themes use their own patterns. Plain chats use a grid. Tap the eye to reveal it again. Anyone who can open the chat can undo the cover.
- Pin, hide, rename, reorder or merge sticker packs in the **Stickers** tab.
- GIFs come from GIPHY, which sees what you look at there. Opening a chat alone does not load GIFs.

## How messages are protected

- **Contents:** messages, voice and pictures are encrypted on the phone with the [Nudge PQ Ratchet](#nudge-pq-ratchet), then sealed for the mailbox with libsodium. The server cannot read them.
- **Hybrid keys.** The app combines X25519 and ML-KEM-768 for session key exchange. Identity checks and group decisions use Ed25519 and ML-DSA-65. The outer mailbox seal uses classical cryptography. See [the protocol and its assumptions](docs/turning-keys-1.5.md#evidence-and-limits).
- **Your ID** changes with each direct chat and group. Within a group, each pair of members uses separate mailbox identities and keys at both ends. The group membership record lets members verify introductions and ownership changes.
- **Who writes to whom.** The relay accepts sealed messages without a sender login. It can still infer connections from traffic patterns.
- **What the relay sees.** The destination mailbox, timing, size class and retries are visible. **Hide my IP address** routes relay traffic through Tor where supported. A direct connection exposes your network address to the relay.
- **Your friend link is a key.** Whoever opens it first can use it. Send it over something you trust, or show it as a code.
- **Verify identity:** scan each other's code in person and a blue tick appears beside your friend's name. Only your own scan can add it.
- **Strangers:** a new direct connection needs a single-use friend invitation. Group members can also exchange messages within that group. **Block** deletes the chat and its mailbox and does not tell them.
- **Disappearing messages:** for your friend the time starts when a message arrives, for you when it has left your phone. One that could not be sent yet waits. Phones delete their own copies, so a friend can still take a screenshot or use a changed app.
- **Hidden chats:** locked with your pattern (Argon2id) and a secret from the phone's secure storage. Which IDs are hidden stays readable, and photos and stickers are only out of sight. A longer pattern holds longer.
- **On the phone:** chats and media are stored encrypted. Nothing protects what is on screen or in the memory of a hacked phone.
- **Dates:** a friend can shift a message's time by up to about an hour, and further if they also control the server.
- **Privacy defaults** in Profile control online status, last seen, typing, read and delivery receipts. All five start off. Open **Chat privacy** from a friend or group to inherit or override each one. Internal acknowledgements and automatic key renewal stay on.
- **Attachments.** Tap the paperclip to [browse recent media, preview and choose a viewing limit](docs/attachment-flow.png). The Android gallery shows only media you allow. Camera opens your phone’s camera for a photo. Gallery photos and camera shots become JPEGs up to 600 KB. Use Files to send an original file up to 600 KB. Videos have the same size limit.
- **Timed media** allow a single opening for up to 5, 10 or 30 seconds. Tap **Keep in chat** beside **Send** to choose. The timer starts when the photo displays or video playback is ready. Each recipient needs 5.0.8 or later. Earlier clients reject the extra field. This does not change the chat’s disappearing message setting.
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

- **Each message has its own key.** The app retires used keys. It keeps a limited set of skipped keys for messages that arrive out of order.
- **A change of direction brings in fresh key material.** Recovery after exposure depends on clean phones, authentic identities and a fresh exchange. A reply alone cannot establish that a phone is safe.
- **Group membership has its own history.** If the owner changes while you are offline, peers can forward signed transfers. Your phone checks the chain from the owner it last trusted. It pauses on verified conflicts. Missing records can prevent recovery. Expired messages stay expired.

See the [wire format](docs/turning-keys-1.5.md#session-state-machine-and-packet-layout), [1.6 recovery rules](https://github.com/vivekshivarajkumar/turning-keys/blob/main/docs/turning-keys-1.6.md#recovery-rules) and [comparison with other messengers](https://github.com/vivekshivarajkumar/turning-keys/blob/main/COMPARISON.md).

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

Then open Nudge, tap **Edit** beside **Using nudge.turningkeys.app** and enter the address. Friends must be on the same server, because servers do not talk to each other. More in [server/README.md](server/README.md).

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
