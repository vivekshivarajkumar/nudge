# Turning Keys website

[turningkeys.app](https://turningkeys.app) introduces the Turning Keys messaging protocol. Its group diagram shows the number of pairwise sessions and encrypted copies for groups of 2 to 32 people. Research and developer resources precede the Nudge implementation, example chats, film and download. The examples run locally. The site serves its own video, stickers and fonts. The font licenses are in `public/`.

## Preview and test

From the repository root, use the same Node version and dependencies as the relay.

```sh
cd server
npm ci
node --test ../site/video.test.mjs
node node_modules/wrangler/bin/wrangler.js dev --local --config ../site/wrangler.jsonc
```

Check the diagram at 2, 14 and 32 members, switch names in the Nudge example, start the film and seek to the final QR code. The code points to the download section on this site. The download button uses the relay's `/download` endpoint so an app update needs no website edit.

The published PDF is a copy of the [1.6 review paper](https://github.com/vivekshivarajkumar/turning-keys/blob/main/Turning-Keys-1.6.pdf). Keep the paper and draft label in sync. The static diagram in `pairs.svg` provides the initial 14-member view when scripts are disabled.

## Deployment

The website and production relay use different Workers. From `server/`, the website maintainer can publish just the site with the following command.

```sh
node --env-file=.env node_modules/wrangler/bin/wrangler.js deploy --config ../site/wrangler.jsonc
```

Only `public/` is served as static content. The video handler supplies HTTP byte ranges for players that need them. Check that a request for the first two bytes of `/nudge.mp4` returns 206 and that the install link on a valid invitation opens the current APK download. Keep invitation fragments out of requests, logs and external embeds.
