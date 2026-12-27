import assert from 'node:assert/strict';
import test from 'node:test';
import { openDb } from '../src/node-db.js';
import { Queue } from '../src/queue.js';
import { readConfig } from '../src/config.js';

test('mailbox migration preserves retries and acknowledgement without raw IDs', () => {
  const db = openDb(':memory:');
  try {
    const config = readConfig({});
    new Queue(db.sql, config).make();
    const a = 'a'.repeat(72), b = 'b'.repeat(72), c = 'c'.repeat(72);
    const mid = 'sample-message-12';
    db.sql('INSERT INTO queue(owner,sender,mid,body,at) VALUES(?,?,?,?,?)',
      a,b,mid,'old',Date.now());
    const queue = new Queue(db.sql, config);
    assert.equal(queue.add(a,b,mid,'retry').repeat, true);
    queue.add(c,b,mid,'other');
    const [row] = queue.after(a,0);
    assert.equal(row.body,'old');
    assert.equal(row.at % 3600000,0);
    assert.notEqual(row.sender,queue.after(c,0)[0].sender);
    const raw = JSON.stringify(db.sql('SELECT * FROM queue'));
    for (const value of [a,b,c,mid]) assert.ok(!raw.includes(value));
    assert.deepEqual(queue.unconfirmed(a,row.seq),[row.seq]);
    queue.ack(c,row.seq);
    assert.equal(queue.after(a,0).length,1);
    queue.ack(a,row.seq);
    assert.equal(queue.after(a,0).length,0);
    db.sql('UPDATE queue SET at = ?',Date.now()-4*86400000);
    queue.sweep();
    assert.ok(queue.empty);
  } finally {
    db.close();
  }
});

test('made-up senders cannot take the room friends have', () => {
  const db = openDb(':memory:');
  try {
    const queue = new Queue(db.sql, { maxQueue: 100, queueDays: 3 });
    const fill = (from, n) =>
      Array.from({ length: n }, (_, i) => queue.add('me', from, `${from}-${i}`, 'x')).filter(Boolean).length;
    let junk = 0;
    for (let i = 0; i < 20; i++) junk += fill(`stranger${i}`, 30);
    assert.equal(junk, 40);
    assert.equal(fill('invite', 5), 0);
    assert.equal(fill('friend', 70), 60);
  } finally {
    db.close();
  }
});
