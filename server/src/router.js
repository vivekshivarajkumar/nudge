import { FULL, STORED, WRONG_DOOR } from './unsigned.js';

/** Knows which phones are online on this Node server. Cloudflare: see worker.js. */
export class Router {
  #online = new Map();
  constructor(queue) {
    this.queue = queue;
  }
  /** One phone per ID: a new sign-in replaces the old connection. */
  join(id, stream) {
    const old = this.#online.get(id);
    this.#online.set(id, stream);
    old?.end('conflict');
  }
  leave(id, stream) {
    if (this.#online.get(id) === stream) this.#online.delete(id);
  }
  /** Stores first, then delivers, so a dropped connection loses nothing. */
  send(from, to, mid, body) {
    const row = this.queue.add(to, from, mid, body);
    if (!row) return false;
    if (!row.repeat) this.#online.get(to)?.wake();
    return true;
  }
  /** Mail that does not say who wrote it. Returns an HTTP status. */
  slip({ to, door, mid, live }, body) {
    const by = this.queue.opens(to, door);
    if (!by) return WRONG_DOOR;
    if (live) this.pass(null, to, mid, body);
    else {
      const row = this.queue.add(to, by, mid, body);
      if (!row) return FULL;
      if (!row.repeat) this.#online.get(to)?.wake();
    }
    return STORED;
  }
  /** For a phone that is online now. Otherwise it is dropped. */
  pass(from, to, mid, body) {
    this.#online.get(to)?.pass(from, mid, body);
  }
  get online() {
    return this.#online.size;
  }
}
