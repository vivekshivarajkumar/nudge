// The page behind an invite link: opens the app, or offers the download.
// Everything about the friend is after the "#", which browsers never send to the server.
const HEART = 'M50 90C12 62 4 42 10 26 17 8 40 8 50 28 60 8 83 8 90 26 96 42 88 62 50 90Z';
const CSS = `
*{box-sizing:border-box;margin:0}
body{min-height:100dvh;display:flex;align-items:center;justify-content:center;padding:24px;
background:linear-gradient(#ff5c8a,#c81e5b) fixed;font-family:system-ui,sans-serif;color:#2a1620;text-align:center}
main{width:100%;max-width:380px;background:#fff;border-radius:28px;padding:32px 24px}
svg{width:92px;height:92px}
h1{font-size:26px;line-height:1.25;margin:12px 0 8px;overflow-wrap:anywhere}
p{color:#755f69;font-size:16px;line-height:1.45}
a{display:block;margin-top:14px;padding:16px;border-radius:99px;font-size:17px;font-weight:700;
text-decoration:none;background:#f8f0f2;color:#c81e5b}
a.main{background:#d6245f;color:#fff;margin-top:24px}
[hidden]{display:none}`;
const LATEST = `
fetch('/update/latest').then((r)=>r.ok?r.json():null).then((u)=>{if(!u)return;
const v=JSON.parse(u.manifest);$('get').href='/update/apk/'+Number(v.code);
$('get').textContent='Get Nudge for Android ('+Math.ceil(v.size/1e6)+' MB)';$('get').hidden=false;
if(!m)$('get').className='main'}).catch(()=>{});`;
// On a server of your own the link says which one it is, and the app itself
// still comes from Nudge's.
const script = (site) => `
const $=(id)=>document.getElementById(id);
const m=location.hash.match(/^#(15[.][A-Za-z0-9_-]{128})(?![A-Za-z0-9_-])(\\?g=2(?![0-9]))?(?!\\?g=)/);
if(m){$('title').textContent=m[2]?'Come and join our group':'Your friend wants to chat with you';
$('text').textContent=(m[2]?'Open Nudge to join. ':'Open Nudge to add each other. ')+'New here? Get the app, then come back and tap this link again.';
$('open').href='nudge://add/'+m[1]+(m[2]||'')${site ? "+(m[2]?'&':'?')+'s='+location.host" : ''};$('open').hidden=false}
${site ? `$('get').href=${JSON.stringify(site)};$('get').hidden=false;if(!m)$('get').className='main'` : LATEST}`;
const html = (js) => `<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Nudge</title>
<meta property="og:title" content="Chat with me on Nudge"><meta property="og:description" content="Say it with a sticker">
<style>${CSS}</style>
<main><svg viewBox="0 0 100 100" aria-hidden="true"><path fill="#d6245f" d="${HEART}"/>
<g fill="none" stroke="#fff" stroke-width="5" stroke-linecap="round"><path d="M36 40v6M64 40v6M42 56q8 8 16 0"/></g></svg>
<h1 id="title">Nudge</h1><p id="text">Say it with a sticker</p>
<a class="main" id="open" hidden>Open in Nudge</a><a id="get" hidden>Get Nudge for Android</a></main>
<script>${js}</script></html>`;

const hash = async (text) => {
  const sum = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return `'sha256-${btoa(String.fromCharCode(...new Uint8Array(sum)))}'`;
};

/** [site] is where to get the app, on any server but Nudge's own. */
export async function invitePart(site) {
  const js = script(site);
  return {
    body: html(js),
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'content-security-policy': `default-src 'none'; connect-src 'self'; style-src ${await hash(CSS)}; script-src ${await hash(js)}; base-uri 'none'; form-action 'none'; frame-ancestors 'none'`,
      'referrer-policy': 'no-referrer',
      'x-content-type-options': 'nosniff',
      'cache-control': 'public, max-age=300',
    },
  };
}

/** Lets Android open invite links in the app that is signed with APP_CERT. */
export const appLinks = (cert, app = 'com.fastapps.nudge') =>
  Response.json([{
    relation: ['delegate_permission/common.handle_all_urls'],
    target: { namespace: 'android_app', package_name: app, sha256_cert_fingerprints: [cert] },
  }]);
