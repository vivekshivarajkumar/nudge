// A Worker object is evicted after about 10 idle seconds. The phone must not notice.
// Run with WORKER_PORT set; skipped on Node.
import assert from 'node:assert/strict';
import { after, test } from 'node:test';
import { person, Phone, read } from './phone.js';

after(() => Phone.hangUp());
const port = Number(process.env.WORKER_PORT) || (process.env.WORKER_URL ? 443 : 0);
test('a sleeping connection wakes up for a message', { skip: !port }, async () => {
  const [a, b] = [person(), person()];
  const pa = await new Phone(port).login(a);
  const pb = await new Phone(port).login(b);
  pa.message(b.id, 'before');
  const first = await pb.next(); // left unconfirmed across the nap
  await new Promise((r) => setTimeout(r, 14_000));
  await pa.next();
  pa.message(b.id, 'after');
  const second = await pb.next();
  assert.equal(read(second), 'after');
  pb.got(first);
  pb.got(second);
  await new Promise((r) => setTimeout(r, 200));
  const again = await new Phone(port).login(b);
  await assert.rejects(again.next(500)); // both were confirmed
});
