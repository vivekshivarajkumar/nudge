import { FULL, STORED, WRONG_DOOR } from './unsigned.js';

/** Knows which mailboxes are open on this Node server. Cloudflare: see worker.js. */
export class Router {
  #online = new Map();
  constructor(queue) {
    this.queue = queue;
  }
  /** One phone per mailbox: a new sign-in replaces the old connection. */
  join(id, stream) {
    const old = this.#online.get(id);
    this.#online.set(id, stream);
    old?.end('conflict');
  }
  leave(id, stream) {
    if (this.#online.get(id) === stream) this.#online.delete(id);
  }
  /** Mail that does not say who wrote it. Returns an HTTP status. */
  slip({ to, door, mid, live }, body) {
    const via = this.queue.opens(to, door);
    if (!via) return WRONG_DOOR;
    if (live) this.#online.get(to)?.pass(body);
    else {
      // Stored first, then delivered, so a dropped connection loses nothing.
      const row = this.queue.add(to, via, mid, body);
      if (!row) return FULL;
      if (!row.repeat) this.#online.get(to)?.wake();
    }
    return STORED;
  }
  get online() {
    return this.#online.size;
  }
}
