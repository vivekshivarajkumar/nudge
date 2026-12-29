import { isId } from './identity.js';

// Mail without a return address: POST /send. The phone does not sign in, so
// the server is not told who is writing. A "door" key, another one for every
// friend, stands in for that and keeps strangers out.
const DOOR = /^[A-Za-z0-9_-]{22}$/;
const MID = /^[A-Za-z0-9_-]{8,64}$/;

/** What the phone wants, or null. `header(name)` reads one request header. */
export function readLetter(header) {
  const to = header('x-nudge-to'), door = header('x-nudge-door'), mid = header('x-nudge-mid');
  if (header('x-nudge-version') !== '15' || !isId(to) || !DOOR.test(door ?? '') || !MID.test(mid ?? '')) return null;
  return { to, door, mid, live: header('x-nudge-live') === '1' };
}

/** GET /offer: the public key behind an invite link, or null. */
export function readAsk(header) {
  const to = header('x-nudge-to'), door = header('x-nudge-door');
  return header('x-nudge-version') === '15' && isId(to) && DOOR.test(door ?? '') ? { to, door } : null;
}

/** Raw bytes take less room than the base64 they become in the stream. */
export const maxLetter = (config) => Math.floor((config.maxStanza * 3) / 4) - 1024;

/** Answers of POST /send. Only people with a key of their own are told that it is full. */
export const STORED = 204, WRONG_DOOR = 403, FULL = 507;
