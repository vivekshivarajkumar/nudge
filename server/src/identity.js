import { createHash, createPublicKey, randomBytes, verify } from 'node:crypto';
import { ml_dsa65 } from '@noble/post-quantum/ml-dsa.js';

// Behind every ID are three public keys: Ed25519, ML-DSA-65 and X-Wing. Its
// card is the first one and the hashes of the other two. The ID is the hash of
// the card plus a 4 byte checksum, in lowercase hex, because XMPP addresses
// ignore case.
const ID = /^[0-9a-f]{72}$/;
const SPKI = Buffer.from('302a300506032b6570032100', 'hex');

// Curve points of tiny order. Signatures for them can be forged by guessing, so
// they are never somebody's key. The top bit is only a sign, hence the mask.
const WEAK = new Set([
  '00'.repeat(32),
  '01' + '00'.repeat(31),
  '26e8958fc2b227b045c3f489f2ef98f0d5dfac05d3c63339b13802886d53fc05',
  'c7176a703d4dd84fba3c0b760d10670f2a2053fa2c39ccc64ec7fd7792ac037a',
  'ec' + 'ff'.repeat(30) + '7f',
  'ed' + 'ff'.repeat(30) + '7f',
  'ee' + 'ff'.repeat(30) + '7f',
]);
const isWeak = (key) => {
  const plain = Buffer.from(key);
  plain[31] &= 0x7f;
  return WEAK.has(plain.toString('hex'));
};

const hash = (...parts) => {
  const h = createHash('sha256');
  for (const part of parts) h.update(part);
  return h.digest();
};

export function isId(id) {
  if (typeof id !== 'string' || !ID.test(id)) return false;
  const raw = Buffer.from(id, 'hex');
  return hash(raw.subarray(0, 32)).subarray(0, 4).equals(raw.subarray(32));
}

export const cardOf = (ed, ml, xw) => Buffer.concat([ed, hash(ml), xw.length === 32 ? xw : hash(xw)]);

export function idOf(card) {
  const h = hash(card);
  return Buffer.concat([h, hash(h).subarray(0, 4)]).toString('hex');
}

export const newNonce = () => randomBytes(32);

/** What the phone signs. The domain stops a signature being used elsewhere. */
export const authMessage = (domain, id, nonce) =>
  Buffer.concat([Buffer.from(`nudge-auth-v15\n${domain}\n${id}\n`), nonce]);

const ED = 32, ML = 1952, XW = 32, ED_SIGNED = 64, ML_SIGNED = 3309;
export const ANSWER = ED + ML + XW + ED_SIGNED + ML_SIGNED;

/**
 * Whether [answer] proves the ID: the keys that belong to it, and a signature
 * by both of them. Somebody who breaks one of the two still cannot sign in.
 */
export function checkSignIn(id, domain, nonce, answer) {
  if (!isId(id) || answer.length !== ANSWER) return false;
  let at = 0;
  const [ed, ml, xw, edSigned, mlSigned] = [ED, ML, XW, ED_SIGNED, ML_SIGNED].map((n) => answer.subarray(at, (at += n)));
  if (isWeak(ed) || idOf(cardOf(ed, ml, xw)) !== id) return false;
  const message = authMessage(domain, id, nonce);
  try {
    const pub = createPublicKey({ key: Buffer.concat([SPKI, ed]), format: 'der', type: 'spki' });
    return verify(null, message, pub, edSigned) && ml_dsa65.verify(mlSigned, message, ml);
  } catch {
    return false;
  }
}
