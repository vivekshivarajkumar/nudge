/** Token bucket: allows short bursts, then a steady rate. */
export class Bucket {
  constructor(perSec, burst, now = Date.now) {
    Object.assign(this, { perSec, burst, now, tokens: burst, at: now() });
  }
  take() {
    const t = this.now();
    this.tokens = Math.min(this.burst, this.tokens + ((t - this.at) / 1000) * this.perSec);
    this.at = t;
    if (this.tokens < 1) return false;
    this.tokens -= 1;
    return true;
  }
  /** Nothing taken lately, so there is nothing to remember. */
  get full() {
    return this.tokens + ((this.now() - this.at) / 1000) * this.perSec >= this.burst;
  }
  refund() {
    this.tokens = Math.min(this.burst, this.tokens + 1);
  }
}

/** One home has a whole /64 of IPv6 addresses, so that counts as one. */
export function network(address) {
  const v4 = address.match(/^::ffff:(\d+\.\d+\.\d+\.\d+)$/i);
  if (v4) return v4[1];
  if (!address.includes(':')) return address;
  const [head, tail] = address.split('%')[0].toLowerCase().split('::');
  const left = head ? head.split(':') : [], right = tail ? tail.split(':') : [];
  const gap = tail === undefined ? 0 : Math.max(0, 8 - left.length - right.length);
  return [...left, ...Array(gap).fill('0'), ...right]
    .slice(0, 4).map((part) => part.replace(/^0+(?=.)/, '')).join(':') + '::/64';
}

export class Counter {
  #n = new Map();
  constructor(max) {
    this.max = max;
  }
  add(key) {
    const n = this.#n.get(key) ?? 0;
    if (n >= this.max) return false;
    this.#n.set(key, n + 1);
    return true;
  }
  remove(key) {
    const n = (this.#n.get(key) ?? 1) - 1;
    n > 0 ? this.#n.set(key, n) : this.#n.delete(key);
  }
}
