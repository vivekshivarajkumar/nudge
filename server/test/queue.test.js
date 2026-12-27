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

test('made-up senders cannot take the room friends have, or keep others out', () => {
  const db = openDb(':memory:');
  try {
    const queue = new Queue(db.sql, { maxQueue: 100, queueDays: 3 });
    const fill = (from, n) =>
      Array.from({ length: n }, (_, i) => queue.add('me', from, `${from}-${i}`, from)).filter(Boolean).length;
    const waiting = () => queue.after('me', 0).map((r) => r.body);
    const count = (from) => waiting().filter((b) => b === from).length;
    assert.equal(fill('friend', 70), 60);
    // Every one is answered the same, and only so many are kept.
    for (let i = 0; i < 20; i++) assert.equal(fill(`stranger${i}`, 30), 30);
    assert.equal(waiting().length, 100);
    assert.equal(count('friend'), 60);
    // Whoever takes most room makes way, so a new request stays.
    queue.add('me', 'someone new', 'their-request', 'request');
    fill('loud', 300);
    assert.equal(count('request'), 1);
    assert.equal(waiting().length, 100);
    assert.equal(count('friend'), 60);
    assert.equal(fill('friend', 60), 60, 'a retry is not new');
  } finally {
    db.close();
  }
});
