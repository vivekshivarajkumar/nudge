import { createHash, createPublicKey, randomBytes, verify } from 'node:crypto';

// An ID is an Ed25519 public key plus a 4 byte checksum, in lowercase hex.
// Lowercase hex because XMPP addresses ignore case.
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

export function keyFromId(id) {
  if (typeof id !== 'string' || !ID.test(id)) return null;
  const raw = Buffer.from(id, 'hex');
  const key = raw.subarray(0, 32);
  const sum = createHash('sha256').update(key).digest().subarray(0, 4);
  return sum.equals(raw.subarray(32)) && !isWeak(key) ? key : null;
}

export const idFromKey = (key) =>
  Buffer.concat([key, createHash('sha256').update(key).digest().subarray(0, 4)]).toString('hex');

export const newNonce = () => randomBytes(32);

/** What the phone signs. The domain stops a signature being used elsewhere. */
export const authMessage = (domain, id, nonce) =>
  Buffer.concat([Buffer.from(`nudge-auth-v1\n${domain}\n${id}\n`), nonce]);

export const checkSignature = (id, domain, nonce, signature) => signedBy(id, authMessage(domain, id, nonce), signature);

function signedBy(id, message, signature) {
  const key = keyFromId(id);
  if (!key || signature.length !== 64) return false;
  try {
    const pub = createPublicKey({ key: Buffer.concat([SPKI, key]), format: 'der', type: 'spki' });
    return verify(null, message, pub, signature);
  } catch {
    return false;
  }
}
