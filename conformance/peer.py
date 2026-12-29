"""TK 1.5 conformance peer. Test identities and one ordered conversation only."""
import base64
import ctypes as c
import hashlib
import hmac
import json
import os
import sys

sodium = c.CDLL(sys.argv[1])
if sodium.sodium_init() < 0 or sodium.crypto_kem_publickeybytes() != 1216:
    raise RuntimeError("X-Wing support required")
label = b'nudge-ratchet-v15'
u64 = c.c_ulonglong


def call(fn, sizes, *args):
    out = [c.create_string_buffer(n) for n in sizes]
    if getattr(sodium, 'crypto_' + fn)(*out, *args) != 0:
        raise ValueError(fn)
    return [b.raw for b in out]


def digest(raw):
    return hashlib.sha256(raw).digest()


def identity(card):
    data = digest(card)
    return (data + digest(data)[:4]).hex().encode()


def mac(key, data):
    return hmac.digest(key, data, 'sha256')


def derive(salt, secret, info, count):
    key = mac(salt, secret)
    result = []
    block = b''
    for i in range(1, count + 1):
        block = mac(key, block + info + bytes([i]))
        result.append(block)
    return result


def aead(key, text, ad, encrypt=True):
    fn = 'aead_xchacha20poly1305_ietf_'
    if encrypt:
        return call(fn + 'encrypt', [len(text) + 16], None, text, u64(len(text)),
                    ad, u64(len(ad)), None, bytes(24), key)[0]
    return call(fn + 'decrypt', [len(text) - 16], None, None, text, u64(len(text)),
                ad, u64(len(ad)), bytes(24), key)[0]


def emit(blob):
    print(base64.b64encode(blob).decode(), flush=True)


def read():
    return base64.b64decode(input(), validate=True)


def curve(ed):
    return call('sign_ed25519_pk_to_curve25519', [32], ed)[0]


# Our public card is supplied by the fixture. Derive the matching local
# Ed25519 key from a fixed public test seed, never from user data.
card = read()
seed = derive(b'nudge-identity-v3', bytes([9])*32, b'ed25519', 1)[0]
ed, sk = call('sign_seed_keypair', [32, 64], seed)
assert card[:32] == ed
private = call('sign_ed25519_sk_to_curve25519', [32], sk)[0]
me = identity(card)
secret = bytes(range(16))
offer, waiting = call('kem_keypair', [1216, 32])
emit(offer + aead(derive(label, secret, b'card\n'+me, 1)[0], card, me))


def receive():
    sealed = read()
    assert len(sealed) in (4096, 8192, 16384, 45056)
    return call('box_seal_open', [len(sealed)-48], sealed, u64(len(sealed)), curve(ed), private)[0]


def unpack(packet, offset, size, hk, chain):
    nonce = packet[offset:offset+24]
    enc = packet[offset+24:offset+40+size]
    header = call('secretbox_open_easy', [size], enc, u64(len(enc)), nonce, hk)[0]
    end = offset + 40 + size
    ad = peer + b'\n' + me + b'\n' + packet[:end]
    body = aead(mac(chain, b'\x01'), packet[end:], ad, False).rstrip(b'\0')
    assert body[-1] == 128
    return header, body[16:-1]


def send(mode, plain_header, hk, chain, payload=b''):
    nonce = os.urandom(24)
    box = call('secretbox_easy', [len(plain_header)+16], plain_header,
               u64(len(plain_header)), nonce, hk)[0]
    front = bytes([15, mode]) + nonce + box
    body = (bytes(16) + payload + b'\x80').ljust(4096-48-len(front)-16, b'\0')
    ad = me + b'\n' + peer + b'\n' + front
    packet = front + aead(mac(chain, b'\x01'), body, ad)
    emit(call('box_seal', [4096], packet, u64(len(packet)), remote)[0])


first = receive()
assert first[:2] == bytes([15, 1])
ct = first[2:1122]
shared = call('kem_dec', [32], ct, waiting)[0]
name_key = derive(label, shared + secret, b'name\n' + digest(ct), 1)[0]
other = aead(name_key, first[1122:1234], me, False)
peer = identity(other)
remote = curve(other[:32])
dh = call('scalarmult', [32], private, remote)[0]
ctx = b'start\n' + peer + b'\n' + me + b'\n' + digest(offer) + digest(ct)
root, recv, hk, following, reply = derive(label, shared + digest(b'nudge-between-v2' + dh) + secret, ctx, 5)
head, hello = unpack(first, 1234, 2440, hk, recv)
assert head[:8] == bytes(8) and digest(head[1224:]) == other[64:]
greeting = json.loads(hello)
assert (greeting['v'], greeting['k'], greeting['b']) == (15, 'hello', '24')
pk, long_pk = head[8:1224], head[1224:]
answer, ss = call('kem_enc', [1120, 32], pk)
check, proof = call('kem_enc', [1120, 32], long_pk)
fresh, local = call('kem_keypair', [1216, 32])
ctx = b'check\n' + b''.join(map(digest, (pk, answer, long_pk, check)))
root, chain, next_send = derive(root, ss + proof, ctx, 3)
send(2, bytes(8) + fresh + answer + check, reply, chain)

# Only answer with application data after the starter completes the turn.
turn = receive()
assert turn[:2] == bytes([15, 0])
enc = turn[26:2386]
head = call('secretbox_open_easy', [2344], enc, u64(len(enc)), turn[2:26], following)[0]
answer = head[1224:]
ss = call('kem_dec', [32], answer, local)[0]
root, chain, _ = derive(root, ss, b'turn\n' + digest(fresh) + digest(answer), 3)
_, raw = unpack(turn, 2, 2344, following, chain)
text = json.loads(raw)
assert text['v'] == 15 and text['k'] == 'text'
pk = head[8:1224]
answer, ss = call('kem_enc', [1120, 32], pk)
fresh, _ = call('kem_keypair', [1216, 32])
_, chain, _ = derive(root, ss, b'turn\n' + digest(pk) + digest(answer), 3)
receipt = dict(v=15, id='a'*32, k='seen', b=text['id'])
send(0, bytes.fromhex('0000000100000000') + fresh + answer, next_send, chain,
     json.dumps(receipt, separators=(',', ':')).encode())
