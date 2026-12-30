// Invitation secrets stay in the URL fragment. No external scripts, fonts or requests.
const CSS = `
*{box-sizing:border-box;margin:0}
body{min-height:100dvh;display:grid;place-items:center;padding:26px 16px;background:#efe6fc;
font:16px/1.5 system-ui,sans-serif;color:#281335;text-align:center}
main{width:min(100%,450px);background:#fffbf2;border:2px solid #281335;border-radius:28px;padding:32px clamp(18px,6vw,38px);box-shadow:5px 6px #281335}
svg{display:block;width:156px;margin:0 auto 14px}
small{font-weight:750;letter-spacing:.13em;font-size:12px;text-transform:uppercase;color:#69399b}
h1{font-size:clamp(27px,7vw,34px);line-height:1.08;letter-spacing:-.045em;margin:14px auto;max-width:340px;text-wrap:balance}
p{color:#574560;text-wrap:pretty}
a{display:block;margin-top:12px;padding:14px 12px;border:2px solid #281335;border-radius:99px;font-size:17px;font-weight:700;
text-decoration:none;color:#281335}
a.main{background:#281335;color:white;margin-top:24px}
a:hover{background:#6b38a4;color:white}
a:focus-visible{outline:3px solid #ee471b;outline-offset:3px}
.foot{margin-top:22px;font-size:14px;overflow-wrap:anywhere}
[hidden]{display:none}`;

// An official relay has a stable download endpoint. Self-hosted servers can
// choose another installer or disable installation links with APP_SITE="".
const script = (site) => `
const $=(id)=>document.getElementById(id);
function showInvite(){
const m=location.hash.match(/^#(15[.][A-Za-z0-9_-]{128})(\\?g=2)?$/);
$('server').textContent=location.host;
if(m){
  $('title').textContent=m[2]?'You’re invited to a group':'A friend invited you to chat';
  $('text').textContent='Open Nudge to review the invitation. New here? Install the app, then tap the original link again.';
  $('open').href='nudge://add/'+m[1]+(m[2]||'')${site ? "+(m[2]?'&':'?')+'s='+location.host" : ''};
  $('open').hidden=false;
}else if(location.pathname==='/add'){
  $('title').textContent='Check your invitation';
  $('text').textContent='This link is incomplete or unsupported. Ask your friend for a new Nudge link.';
}
$('get').className=m?'':'main';
if(!m){
  $('open').hidden=true;
  $('open').removeAttribute('href');
}
}
showInvite();
globalThis.addEventListener?.('hashchange',showInvite);`;
const html = (js, installer) => `<!doctype html><html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1"><title>Nudge · Private chat</title>
<meta name="robots" content="noindex,nofollow">
<meta property="og:title" content="Chat with me on Nudge"><meta property="og:description" content="Private chat for your people.">
<style>${CSS}</style>
<main><svg viewBox="0 0 180 116" aria-hidden="true">
<g stroke="#281335" stroke-width="3" stroke-linejoin="round" stroke-linecap="round">
<path fill="#b99aff" d="M30 41Q32 7 61 11Q90 19 119 11Q149 9 150 43L155 75Q155 109 90 109Q25 109 25 75Z"/>
<path fill="#72f7ec" d="M30 41Q32 7 61 11Q90 19 119 11Q149 9 150 43Q161 100 90 100Q19 100 30 41Z"/>
<g fill="#281335"><ellipse cx="66" cy="53" rx="5" ry="8"/><ellipse cx="114" cy="53" rx="5" ry="8"/></g>
<path d="M81 65q9 13 18 0" fill="none"/><path d="M48 66h9m66 0h9" stroke="#ff7494" stroke-width="7"/></g>
<path fill="#f3471a" d="M14 13l4 11 10 4-10 4-4 11-4-11-10-4 10-4zm149 45 4 9 10 4-10 4-4 9-3-9-9-4 9-4z"/>
</svg><small>Nudge · Turning Keys</small>
<h1 id="title">Private chat for your people.</h1><p id="text">No phone number. No sign-up. Choose a name and invite a friend.</p>
<a class="main" id="open" hidden>Open Nudge</a><a id="get" ${installer ? 'href="' + installer.replaceAll('&', '&amp;').replaceAll('"', '&quot;').replaceAll('<', '&lt;') + '"' : 'hidden'}>Install for Android</a>
<p class="foot">Server · <strong id="server"></strong></p>
<noscript>Turn on JavaScript to open this link, or paste it into Nudge.</noscript></main>
<script>${js}</script></html>`;

const hash = async (text) => {
  const sum = await crypto.subtle.digest('SHA-256', new TextEncoder().encode(text));
  return `'sha256-${btoa(String.fromCharCode(...new Uint8Array(sum)))}'`;
};

/** [site] is where to get the app, on any server but Nudge's own. */
export async function invitePart(site) {
  const js = script(site);
  return {
    body: html(js, site ?? '/download'),
    headers: {
      'content-type': 'text/html; charset=utf-8',
      'content-security-policy': `default-src 'none'; connect-src 'self'; style-src ${await hash(CSS)}; script-src ${await hash(js)}; base-uri 'none'; form-action 'none'; frame-ancestors 'none'`,
      'referrer-policy': 'no-referrer',
      'x-content-type-options': 'nosniff',
      'cache-control': 'public, no-transform, max-age=300',
    },
  };
}

/** Lets Android open invite links in the app that is signed with APP_CERT. */
export const appLinks = (cert, app = 'com.fastapps.nudge') =>
  Response.json([{
    relation: ['delegate_permission/common.handle_all_urls'],
    target: { namespace: 'android_app', package_name: app, sha256_cert_fingerprints: [cert] },
  }]);
