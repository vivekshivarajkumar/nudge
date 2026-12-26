// Publishes an APK so installed apps offer it as an update.
//   node tool/publish-update.js --apk app.apk --code 2 --version 1.1.0 --notes "What is new"
// Add --local [folder] to use the local test storage instead of Cloudflare.
// The release key is read from $NUDGE_RELEASE_KEY (a PEM file). Keep it off the server.
import { execFileSync } from 'node:child_process';
import { createHash, createPrivateKey, createPublicKey, sign } from 'node:crypto';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { parseArgs } from 'node:util';

const { values: o } = parseArgs({
  options: {
    apk: { type: 'string' }, code: { type: 'string' }, version: { type: 'string' },
    notes: { type: 'string' }, local: { type: 'string' },
  },
});
const code = Number(o.code);
if (!o.apk || !Number.isSafeInteger(code) || code < 1 || !o.version || !o.notes)
  throw new Error('Needs --apk, --code, --version and --notes');
if (!process.env.NUDGE_RELEASE_KEY) throw new Error('Set NUDGE_RELEASE_KEY to the key file');

const key = createPrivateKey(readFileSync(process.env.NUDGE_RELEASE_KEY));
const apk = readFileSync(o.apk);
const manifest = JSON.stringify({
  code, version: o.version, notes: o.notes, size: apk.length,
  sha256: createHash('sha256').update(apk).digest('hex'),
});
const sig = sign(null, Buffer.from(`nudge-update-v1\n${manifest}`), key).toString('base64');

const dir = mkdtempSync(join(tmpdir(), 'nudge-'));
try {
  const latest = join(dir, 'latest.json');
  writeFileSync(latest, JSON.stringify({ manifest, sig }));
  const where = o.local === undefined ? ['--remote'] : ['--local', `--persist-to=${o.local}`];
  const put = (name, file) =>
    execFileSync(
      process.execPath,
      ['node_modules/wrangler/bin/wrangler.js', '--config=wrangler.main.jsonc', 'r2', 'object', 'put', `nudge-releases/${name}`, `--file=${file}`, ...where],
      { stdio: 'inherit' },
    );
  put(`nudge-${code}.apk`, o.apk); // the file first, so nobody is offered a missing one
  put('latest.json', latest);
} finally {
  rmSync(dir, { recursive: true });
}
const pub = createPublicKey(key).export({ format: 'der', type: 'spki' }).subarray(-32).toString('hex');
console.log(`Published ${o.version} (${code}). The app must be built with UPDATE_KEY=${pub}`);
