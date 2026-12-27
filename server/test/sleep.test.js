// A Worker object is evicted after about 10 idle seconds. The phone must not notice.
// Run with WORKER_PORT set; skipped on Node.
import assert from 'node:assert/strict';
import { after, test } from 'node:test';
import { mail, mailbox, Phone, read, settle } from './phone.js';

after(() => Phone.hangUp());
const port = Number(process.env.WORKER_PORT) || (process.env.WORKER_URL ? 443 : 0);
test('a sleeping connection wakes up for a message', { skip: !port }, async () => {
  const { me, door, phone } = await mailbox(port);
  await mail(me, door, 'before', { port });
  const first = await phone.next(); // left unconfirmed across the nap
  await settle(14_000);
  assert.equal(await mail(me, door, 'after', { port }), 204);
  const second = await phone.next();
  assert.equal(read(second), 'after');
  phone.got(first);
  phone.got(second);
  await settle(200);
  const again = await new Phone(port).login(me);
  await assert.rejects(again.next(500)); // both were confirmed
});
