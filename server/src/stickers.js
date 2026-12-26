// Only the signed public index and content-addressed ZIPs are readable here.
export async function stickers(path, bucket) {
  const index = path === '/stickers/catalog.json';
  if (!bucket || (!index && !/^\/stickers\/[a-f0-9]{64}\.zip$/.test(path)))
    return new Response(null, { status: 404 });
  const file = await bucket.get(path.slice(1));
  if (!file) return new Response(null, { status: 404 });
  return new Response(file.body, { headers: {
    'content-type': index ? 'application/json' : 'application/zip',
    'content-length': String(file.size),
    'cache-control': index ? 'no-cache' : 'public, max-age=31536000, immutable',
    'x-content-type-options': 'nosniff',
  }});
}
