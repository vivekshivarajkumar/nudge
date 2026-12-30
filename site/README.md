# Turning Keys website

[turningkeys.app](https://turningkeys.app) hosts the Nudge film, an interactive example of two identities, the Android download link and the protocol reading list. The two chats are fictional and run locally. The site serves its own video, stickers and fonts. The font licenses are in `public/`.

## Preview and test

From the repository root, use the same Node version and dependencies as the relay.

```sh
cd server
npm ci
node --test ../site/video.test.mjs
node node_modules/wrangler/bin/wrangler.js dev --local --config ../site/wrangler.jsonc
```

Check both names in the example, start the film and seek to the final QR code. The code points to the download section on this site. The download button uses the relay's `/download` endpoint so an app update needs no website edit.

## Deployment

The website and production relay use different Workers. From `server/`, the website maintainer can publish just the site with the following command.

```sh
node --env-file=.env node_modules/wrangler/bin/wrangler.js deploy --config ../site/wrangler.jsonc
```

Only `public/` is served as static content. The video handler supplies HTTP byte ranges for players that need them. Check that a request for the first two bytes of `/nudge.mp4` returns 206 and that the install link on a valid invitation opens the current APK download. Keep invitation fragments out of requests, logs and external embeds.
