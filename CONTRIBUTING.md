# Contributing

- Open an issue first for anything bigger than a fix.
- Run the server and app tests before a pull request.
- Only add artwork and sounds you made yourself. Nothing from other apps.
- Changes to `app/lib/core/crypto.dart` or `server/src/identity.js` need a clear reason and a test.

## Sticker packs

Packs are published on their own, without a new app version.

1. Add a directory under `sticker-packs/` with a permanent lowercase ID (letters, digits and hyphens, up to 48 characters). Include `pack.json` with e.g. `{"name":"Tea time","tags":["chai","break"]}` and 1–60 WebPs sorted by filename. The first image is the cover. Each image must be at most 1024 pixels per side and 500 KB. Keep the ZIP under 10 MB. To give a sticker a voice, put a sound of up to 15 seconds next to it with the same name, such as `hi.webp` and `hi.mp3` (also ogg, opus, m4a, aac or wav; this needs `ffmpeg`).
2. From `server/`, run `npm ci` for initial setup. Use Node 22.13+, Info-ZIP and the WebP tools `webpinfo` and `cwebp`. Run `npm run stickers` for a local preview in `app/build/sticker-catalog/` signed with a temporary test key.
3. From a current checkout containing **all** packs, run `npm run stickers -- --publish` in `server/` with Wrangler access to the release bucket and the release signing key at `signing-keys/nudge-updates.pem` (or set `NUDGE_RELEASE_KEY` to its path). Keep private keys outside version control. The publisher uploads immutable ZIPs first and the signed catalog last. No APK build or Worker redeploy is required for pack changes.

Edit a pack in place to offer an update. Removing a folder from the next catalog unlists the pack while preserving installed copies and previously uploaded ZIPs. The publisher rejects an empty catalog.

The 17 original packs have `"classic": true` because old messages refer to their stable IDs. Keep their folders and filenames intact. Set `"hidden": true` to retire one while keeping old messages readable. Set `order` to change the default order. Leave `classic` out of new packs.

After a preview build, run `flutter test tool/catalog_check_test.dart` in `app/` to verify the catalog, every original wire ID, offline cache and optional packs. After publishing, use `flutter test --dart-define=LIVE=true tool/catalog_check_test.dart` to check production against the same checkout.
