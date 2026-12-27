# Nudge

A small, sticker-first chat app for Android, with end-to-end encryption and a server anybody can run.

- No phone number and no password. Your ID is a public key made on your phone.
- Stickers, nudges, voice messages, chat themes and hidden chats.
- Notifications come over the app's own connection. No Firebase.
- Use nudge-main, or tap **Edit** beside **Using nudge-main** when you join and enter your own server.

## Get the app

**[Download Nudge for Android](https://nudge.fastapps.workers.dev)** (Android 8 or newer)

1. Open the link on your phone and tap **Get Nudge for Android**.
2. Open the downloaded file. Android asks you to allow installs from your browser, because Nudge is not in the Play Store.
3. Tap **Install**, open Nudge, type your name and tap **Continue**. You are on **nudge-main** unless you change it.

**Add a friend:** tap **Invite your people** on Chats or **Invite friends** on Profile and send it to them. They install Nudge, tap the same link again, and it opens in the app: choose **Add friend**. If a web page opens instead, choose **Open in Nudge** there. Next to each other? Tap **+**, then **Scan a code**.

**GIFs** — Tap GIF in the sticker tray to browse GIPHY inside Nudge. Open a GIF and tap **Send GIF** to share its link. Tap the card in chat to play it. GIPHY sees activity in its browser and requests to play GIFs. Opening a chat alone does not load GIFs.

**Stickers** shows packs available on this phone. Pinned packs come first, then the others. Drag a handle to reorder the chat tray. Tap **Add** to browse packs or import a file. Single stickers you save and recently used stickers and emoji stay in the chat tray. GIFs stay out of Recents. A pack file (ZIP) may hold a sound for a sticker under the same name, such as `hi.webp` and `hi.mp3`. The speaker on the sticker plays it in chats, for both of you. Versions before voices show only the picture.

**Kylo & Friends** includes eight animated replies. Open the sticker shop from the tray and search by language, pack or phrase. Tap a pack and choose **Open in chat** to jump to it. Suggestions run on your phone. Flirty packs are downloads and never appear as suggestions. Older messages keep their original artwork. Both people need an app version containing a new sticker to see it.

**Make a pack yours.** In the Stickers tab tap a pack, or tap the pencil in the chat tray. Pin a pack to show it in every chat's tray, or unpin it to keep it in the Stickers tab only. The crossed eye moves it behind **Hidden packs**, which shows how many there are and opens with your pattern or fingerprint. The first time, it asks you to set a pattern. Hidden packs can be pinned and dragged into order too. Hold packs to select them, then tap **Merge**; a merged pack no longer gets updates from the shop. Tap stickers to delete them, or hold and drag to move them. The first one is the cover. The pencil renames the pack. Pack updates keep your name, order and deletions. **Bring back** (built-in packs) or **Restore** in the shop (downloaded packs) returns deleted stickers.

**App colors** are under the Nudge wordmark above your chats. Tap it and swipe to choose Dusk, Breeze or another theme. Tap the chat list to close the picker. New profiles start with Dusk. Existing profiles keep their saved colors.

**Friend artwork** uses the friend’s ID to choose Kylo’s colors and expressions on this phone. The artwork uses no messages. Sticker suggestions match draft words locally. If you enable **Seen, typing and online**, a typing signal goes to your friend without your draft.

**Chat themes** are under the palette in a chat. A line in the conversation shows who changed the theme and its new name. Either person can change the theme for that conversation. Both phones need a version with shared themes. Changes sync after reconnecting. Plain follows each phone's own app colors.

Double-tap the chat background to send a heart nudge. Double-tap a message to react with a heart. To group consecutive nudges, turn on **Merge nudges** in contact info.

Tap the magnifying glass in a conversation to search its messages. Tap a result to read the surrounding conversation.

To check for updates, open **Profile → Check for updates**.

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

One command starts two containers: the Nudge server, where messages wait in a Docker volume, and [Caddy](https://caddyserver.com), which gets the HTTPS certificate. The app only connects over HTTPS. If something in front already handles that, such as Cloudflare Tunnel or your own proxy, the server container is enough on its own. See [server/README.md](server/README.md).

Then open Nudge, tap **Edit** beside **Using nudge-main** and enter the address. Friends must be on the same server, because servers do not talk to each other. More in [server/README.md](server/README.md).

## How messages are protected

**Upgrade both phones together.** Let pending messages arrive before upgrading. This source version preserves saved chats and IDs. It rejects old-format messages still in transit. The first new message waits for both phones to exchange setup messages through the server. After setup, either person can send while the other is offline.

New messages, attachments and chat signals use the Olm double ratchet through vodozemac. Nudge signs and seals each frame to the other phone with libsodium. After a message key is consumed and discarded, stealing the long-term identity key alone does not reveal that message from recorded traffic. Older traffic and history saved on a phone have different protections.

**Block somebody.** Use **Block** on their profile, or hold their chat in the list. It deletes the chat from your phone, ignores their messages and changes your door key, and they are not told. **Profile → Blocked people** undoes it. There is no reporting, because nobody at the server can read messages to judge a report.

**Verify a friend in person.** Open their profile from the chat, choose **Verify identity** on both phones and take turns scanning the other screen. Each QR code signs both IDs in a specific order. Each phone saves its own verification result. A blue tick then appears beside that friend's name on your phone. Only your own scan can add it. The page also shows whether they have scanned you, as reported by their phone. Verify again if either ID changes. A screenshot can be forwarded, so check the phone in person.

**Who writes to whom.** Phones leave messages at `POST /send` without signing in. A "door" key opens it. Friends receive one key encrypted. Invite links carry another, with a smaller share of the mailbox behind it. The server stores only their hashes and the month they were last used, and forgets them after about six months without a sign-in. Blocking somebody changes both keys once your phone is online; the blocked person's app is refused and could work out why. The app falls back to the signed-in connection when it has no working key, such as with an old invite, an old server or a proxy that does not pass the address on. That shows the server who is writing. An actively hostile server can force this fallback. Unsigned senders share one allowance, so a friend who floods it can hold up the others until you are online. The server also sees each phone's network address, and can compare addresses and timing to guess who is talking.

**Quantum computers.** Each Olm packet also gets a second lock. Its key comes from X-Wing (ML-KEM-768 with X25519) in libsodium. It starts once both phones have the new version and have been online, usually before the first message to a new friend. The secret is renewed after 100 packets or a day of use, and the phone keeps only the last two. A server that drops the setup packets can delay the start or a renewal. One of the two phones then holds its messages back; the other one's go out with the ordinary encryption only. Verify identity shows "On" only when both phones use it. It protects message contents against someone who records them now. Identity signatures and the outer seal, which holds the sender's ID, are not quantum-safe. The design is Nudge's own and nobody outside has reviewed it.

**On the phone.** Chats are one encrypted file that grows by what changed. Deleted messages stay in it, encrypted, until you leave the app, when it is written anew. Media has its own key shared across chats. Existing media upgrades when first read.

**Hidden chats.** They are in a vault with a random key of its own. That key is locked with your pattern (Argon2id, 64 MB) and a secret from the phone's secure storage, or by Android's key store until a known finger touches the reader. While the vault is shut the app cannot read them: new messages go in through a slot that only takes things in (X-Wing), and are sorted when you open it. What stays readable is which IDs are hidden, how many messages are waiting, and which messages are still to be confirmed. Voice messages are in the vault; stickers, photos and hidden sticker packs are only out of sight. After five wrong patterns you wait, from 30 seconds up to an hour, on a clock nobody can set. There are few short patterns, so somebody who gets both the files and the secure storage can still try them all: a longer one holds longer. Anything on screen or in the memory of a hacked phone is not protected. Chats hidden before 1.3.11 move in the first time you draw your pattern.

**Dates.** The sender writes the time inside the encryption, and the server says in which hour it took the message. If they do not agree within ten minutes, the message shows when it arrived. A friend can still be up to about an hour off, and one who also controls the server can write any date.

**Invite links.** Android opens nudge-main's links in the app without loading a page, once it has checked the app's certificate with the server. When a web page did open the app, Nudge asks you to compare the ID with the link you were sent. A server of your own uses the page, because its address is not in the app. Scanning a code has nothing in between.

**Privacy limits.** New profiles start with read receipts, presence and typing indicators off. The relay still sees who receives mail, network addresses, approximate sizes and timing. Queued records use pseudonyms and hourly timestamps. See the [server retention details](server/README.md#limits).

[Least Authority reviewed vodozemac](https://leastauthority.com/blog/audit-of-matrix-vodozemac/). Nudge's setup exchange, unsigned mail, quantum lock, storage, bindings and app integration have not had an independent security review. Avoid high-risk use.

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

[MIT](LICENSE). The illustrated sticker packs use generated artwork distributed through the signed catalog. The [art prompts](app/tool/sticker-prompts.md) describe each pack. The five flirty Kylo packs are drawn in code by [draw_flirty_packs.dart](app/tool/draw_flirty_packs.dart), with lettering in Rubik (SIL Open Font License). Legacy stickers, icons and sounds are drawn or generated in code.

## Publishing stickers independently

Nudge 1.3.0 reads the signed catalog at startup after onboarding, when the sticker shop opens and when you tap Refresh. The original 17 packs download automatically and are cached for offline use. Fourteen of them are retired: nobody is offered them, but older messages still show their pictures. A first launch offline shows captions until artwork is available. Search runs locally. Tap a pack to see every sticker in it. Add saves a pack on the phone for offline use in its own tray tab. Star a pack to move it to the front. Long-press its icon and drag to reorder. The plus tab keeps single stickers and supports imports. Sending uses the existing encrypted custom sticker format, so the recipient can see it without downloading a pack. The service can see the requesting IP and pack hash when a pack is downloaded. No chat, search text or contact ID is sent to the catalog.

1. Add a directory under `sticker-packs/` with a permanent lowercase ID (letters, digits and hyphens, up to 48 characters). Include `pack.json` with e.g. `{"name":"Tea time","tags":["chai","break"]}` and 1–60 WebPs sorted by filename. The first image is the cover. Each image must be at most 1024 pixels per side and 500 KB. Keep the ZIP under 10 MB. To give a sticker a voice, put a sound of up to 15 seconds next to it with the same name, such as `hi.webp` and `hi.mp3` (also ogg, opus, m4a, aac or wav; this needs `ffmpeg`).
2. From `server/`, run `npm ci` for initial setup. Use Node 22.13+, Info-ZIP and the WebP tools `webpinfo` and `cwebp`. Run `npm run stickers` for a local preview in `app/build/sticker-catalog/` signed with a temporary test key.
3. From a current checkout containing **all** packs, run `npm run stickers -- --publish` in `server/` with Wrangler access to the release bucket and the release signing key at `signing-keys/nudge-updates.pem` (or set `NUDGE_RELEASE_KEY` to its path). Keep private keys outside version control. The publisher uploads immutable ZIPs first and the signed catalog last. No APK build or Worker redeploy is required for pack changes.

Edit a pack in place to offer an update. Removing a folder from the next catalog unlists the pack while preserving installed copies and previously uploaded ZIPs. The publisher rejects an empty catalog.

The 17 original packs have `"classic": true` because old messages refer to their stable IDs. Keep their folders and filenames intact. Set `"hidden": true` to retire one while keeping old messages readable. Set `order` to change the default order. For a new pack omit `classic` so any version from 1.3.0 onward can install it.

After a preview build, run `flutter test tool/catalog_check_test.dart` in `app/` to verify the catalog, every original wire ID, offline cache and optional packs. After publishing, use `flutter test --dart-define=LIVE=true tool/catalog_check_test.dart` to check production against the same checkout.
