// Static assets ignore Range. A video player needs 206 to scrub or resume.
export function interval(value, size) {
  const m = /^bytes=(\d*)-(\d*)$/.exec(value);
  if (!m || (!m[1] && !m[2])) return null;
  const start = m[1] ? Number(m[1]) : Math.max(0, size - Number(m[2]));
  const end = m[1] && m[2] ? Math.min(size - 1, Number(m[2])) : size - 1;
  return start <= end ? [start, end] : null;
}

export default {
  async fetch(request, env, ctx) {
    const url = new URL(request.url);
    if (url.pathname !== '/nudge.mp4') return env.ASSETS.fetch(request);
    const headers = new Headers(request.headers);
    headers.delete('range');
    headers.delete('if-range');
    const file = await env.ASSETS.fetch(new Request(request, { headers }));
    if (file.status !== 200) return file;
    const h = new Headers(file.headers);
    h.set('Accept-Ranges', 'bytes');
    const range = request.headers.get('range');
    const validator = request.headers.get('if-range');
    if (request.method !== 'GET' || !range || (validator && validator !== h.get('etag')))
      return new Response(file.body, {headers:h});

    // Stream slices instead of retaining an entire video per viewer.
    const data = file.headers.has('content-length') ? null : new Uint8Array(await file.arrayBuffer());
    const size = data?.length ?? Number(file.headers.get('content-length'));
    const bounds = interval(range, size);
    if (!bounds) {
      if (!data) await file.body.cancel();
      return new Response(null, { status:416, headers:{'Content-Range':'bytes */'+size} });
    }
    const [start, end] = bounds;
    h.set('Content-Range', 'bytes '+start+'-'+end+'/'+size);
    h.set('Content-Length', end - start + 1);
    const init = {status:206, headers:h};
    if (data) return new Response(data.subarray(start,end+1), init);
    if (start === 0 && end === size-1) return new Response(file.body, init);
    const stream = new FixedLengthStream(end-start+1);
    let offset = 0;
    const slice = new TransformStream({
      transform(bytes, out) {
        const first = Math.max(0,start-offset);
        const last = Math.min(bytes.length,end+1-offset);
        if (first < last) out.enqueue(bytes.subarray(first,last));
        offset += bytes.length;
        if (offset > end) out.terminate();
      }
    });
    ctx.waitUntil(file.body.pipeThrough(slice).pipeTo(stream.writable).catch(() => {}));
    return new Response(stream.readable, init);
  }
};
