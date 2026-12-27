// npm run stickers [-- --publish]. The default only builds local artifacts.
import { execFileSync } from 'node:child_process';
import { createHash, createPrivateKey, createPublicKey, generateKeyPairSync, sign, verify } from 'node:crypto';
import { mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, utimesSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';
import { parseArgs } from 'node:util';

const { values: { publish } } = parseArgs({ options: { publish: { type: 'boolean' } } });
const root = resolve('../sticker-packs');
const out = resolve('../app/build/sticker-catalog');
mkdirSync(out, { recursive: true });
const key = publish ? createPrivateKey(readFileSync(process.env.NUDGE_RELEASE_KEY || '../signing-keys/nudge-updates.pem'))
  : generateKeyPairSync('ed25519').privateKey;
const pub = createPublicKey(key).export({ format: 'der', type: 'spki' }).subarray(-32).toString('hex');
if (publish && pub !== readFileSync('../signing-keys/nudge-updates.pub', 'utf8').trim())
  throw Error('Wrong catalog signing key');
if (!publish) writeFileSync(join(out,'test.pub'),pub);

const stem = f => f.slice(0,f.lastIndexOf('.'));

// The app reads this in lib/stickers/sticker_voice.dart. Older apps, which take
// up to 500 KB, just show the picture.
function withVoice(picture, file) {
  const seconds = Number(execFileSync('ffprobe',['-v','error','-show_entries','format=duration','-of','csv=p=0',file],{encoding:'utf8'}));
  if (!(seconds > 0 && seconds <= 15)) throw Error('A voice must be at most 15 seconds: ' + file);
  const sound = execFileSync('ffmpeg',['-v','error','-i',file,'-map','0:a:0','-map_metadata','-1','-fflags','+bitexact',
    '-flags:a','+bitexact','-ac','1','-ar','44100','-b:a','64k','-f','mp3','-'],{maxBuffer:2_000_000});
  const size = Buffer.alloc(4);
  size.writeUInt32BE(sound.length);
  const all = Buffer.concat([picture,sound,size,Buffer.from('NUDGEVOX')]);
  if (all.length > 500000) throw Error('Picture and voice together exceed 500 KB: ' + file);
  return all;
}

function build(id) {
  if (!/^[a-z0-9-]{1,48}$/.test(id)) throw Error('Invalid pack folder: ' + id);
  const dir = join(root,id);
  const { name, tags = [], classic = false, hidden = false, order = 999 } = JSON.parse(readFileSync(join(dir,'pack.json')));
  const files = readdirSync(dir).filter(f => f.endsWith('.webp')).sort();
  const sounds = readdirSync(dir).filter(f => /\.(mp3|ogg|opus|m4a|aac|wav)$/.test(f));
  const lost = sounds.find(s => !files.some(f => stem(f) === stem(s)));
  if (lost) throw Error('No sticker for this voice: ' + id + '/' + lost);
  if (typeof name !== 'string' || !name.trim() || name.length > 40 || !Array.isArray(tags)
      || tags.some(t => typeof t !== 'string') || files.length < 1 || files.length > 60)
    throw Error('Invalid metadata or sticker count: ' + id);
  if (classic && (files.length !== 9 || files.some((file,i)=>file !== id+'_'+i+'.webp')))
    throw Error('Keep the original nine sticker IDs in '+id);
  const work = mkdtempSync(join(tmpdir(),'nudge-pack-'));
  try {
    const names = ['title.txt'];
    writeFileSync(join(work,'title.txt'),name);
    for (const [i,f] of files.entries()) {
      const bytes = readFileSync(join(dir,f));
      if (bytes.length > 500000 || bytes.toString('ascii',0,4) !== 'RIFF' || bytes.toString('ascii',8,12) !== 'WEBP')
        throw Error('Expected a WebP up to 500 KB: ' + f);
      const file = String(i).padStart(2,'0') + '.webp';
      writeFileSync(join(work,file),bytes);
      names.push(file);
      const info = execFileSync('webpinfo',[join(work,file)],{ encoding:'utf8' });
      const dims = [...info.matchAll(/(?:Width|Height):\s*(\d+)/g)];
      if (!dims.length || dims.some(m=>Number(m[1])>1024)) throw Error('Image dimensions must be at most 1024: '+f);
      const voice = sounds.find(s => stem(s) === stem(f));
      if (voice) writeFileSync(join(work,file),withVoice(bytes,join(dir,voice)));
    }
    for (const file of names) utimesSync(join(work,file),946684800,946684800);
    const zip = execFileSync('zip',['-X','-0','-q','-',...names],{
      cwd:work, maxBuffer: 12_000_000, env:{...process.env,TZ:'UTC'},
    });
    if(zip.length > 10000000) throw Error('Pack exceeds 10 MB: '+id);
    const hash = createHash('sha256').update(zip).digest('hex');
    writeFileSync(join(out,hash+'.zip'),zip);
    const cover = execFileSync('cwebp',['-quiet','-resize','128','0','-q','78',join(work,'00.webp'),'-o','-']);
    console.log(id, files.length, 'stickers', sounds.length, 'voices', hash+'.zip');
    return { id,name,tags,classic,hidden,order,count:files.length,hash,size:zip.length,cover:cover.toString('base64') };
  } finally { rmSync(work,{recursive:true,force:true}); }
}

const packs = readdirSync(root,{withFileTypes:true}).filter(e=>e.isDirectory()).map(e=>e.name).sort().map(build).sort((a,b)=>a.order-b.order);
if (!packs.length) throw Error('No packs');
const manifest = JSON.stringify({version:1,packs});
const sig = sign(null,Buffer.from('nudge-stickers-v1\n'+manifest),key).toString('base64');
const index = JSON.stringify({manifest,sig});
if (Buffer.byteLength(index)>2_000_000) throw Error('Catalog exceeds 2 MB');
writeFileSync(join(out,'catalog.json'),index);
if (publish) {
  function put(file) {
    execFileSync(process.execPath,['node_modules/wrangler/bin/wrangler.js','--config=wrangler.main.jsonc',
      'r2','object','put','nudge-releases/stickers/'+file,'--file='+join(out,file),'--remote'],{stdio:'inherit'});
  }
  const known = new Set();
  try {
    const res = await fetch('https://nudge.fastapps.workers.dev/stickers/catalog.json',
      {redirect:'error',signal:AbortSignal.timeout(10000)});
    if (res.ok) {
      const old = await res.json();
      if (verify(null,Buffer.from('nudge-stickers-v1\n'+old.manifest),createPublicKey(key),Buffer.from(old.sig,'base64'))) {
        for (const pack of JSON.parse(old.manifest).packs) known.add(pack.hash);
      }
    }
  } catch { console.warn('Could not verify previous index. Uploading all packs.'); }
  for(const pack of packs) if (!known.has(pack.hash)) put(pack.hash+'.zip');
  put('catalog.json');
} else console.log('Preview only, signed with a temporary key:',out);
