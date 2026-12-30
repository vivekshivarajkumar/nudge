import assert from 'node:assert/strict';
import test from 'node:test';
import video, {interval} from './video.mjs';

test('single byte ranges account for the inclusive last byte', () => {
  for (const [range, expected] of [
    ['0-1', [0,1]], ['0-', [0,99]], ['-20', [80,99]],
    ['90-105', [90,99]], ['100-', null], ['25-24', null],
    ['-0', null], ['-', null], ['0-1,3-4', null],
  ]) assert.deepEqual(interval('bytes=' + range, 100), expected);
});

test('video seeking returns only the requested bytes and preserves the media type', async () => {
  const env = { ASSETS: { fetch(request) {
    assert.equal(request.headers.has('range'), false);
    return new Response('0123456789', {headers:{'content-type':'video/mp4',etag:'"film"'}});
  } } };
  const request = headers => video.fetch(new Request('https://example.org/nudge.mp4', {headers}), env);
  const seek = await request({range:'bytes=4-6'});
  assert.equal(seek.status, 206);
  assert.equal(seek.headers.get('content-type'), 'video/mp4');
  assert.equal(seek.headers.get('content-range'), 'bytes 4-6/10');
  assert.equal(await seek.text(), '456');
  const invalid = await request({range:'bytes=11-'});
  assert.equal(invalid.status, 416);
  assert.equal(invalid.headers.get('content-range'), 'bytes */10');
  const stale = await request({range:'bytes=1-', 'if-range':'"older"'});
  assert.equal(stale.status, 200);
  assert.equal(await stale.text(), '0123456789');
});
