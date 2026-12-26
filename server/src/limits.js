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
  refund() {
    this.tokens = Math.min(this.burst, this.tokens + 1);
  }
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
