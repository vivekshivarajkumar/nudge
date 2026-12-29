# Everything post-quantum: the design

Built in version 3.0.0 of the app, and modelled (see
[proverif/](../proverif/README.md)). There is one version only: no switch date,
and nothing for older phones.

## An identity

An identity has three key pairs, made together and used for one contact or one
group:

| Key | Public part | What it does |
|---|---|---|
| Ed25519 | 32 bytes | signs, together with ML-DSA; opens the seal |
| ML-DSA-65 | 1952 bytes | signs, together with Ed25519 |
| X-Wing | 1216 bytes | answers the check at a start |

```
card = pk_ed ‖ H(pk_mldsa) ‖ H(pk_xwing)      96 bytes
ID   = hex( H(card) ‖ checksum )              72 characters, as before
```

The hash of the X-Wing key is in the ID as well. Tying it to the ID with a
signature instead would make the first packet four times as long, 16384 bytes
in place of 4096.

- **Link:** hash of the card, door, H(pk0), s. Still 96 bytes.
- **The card of whoever made a link** waits at the relay, locked with a key from
  s. The relay cannot read it, so a copy of its storage does not show the ID.
- **Groups:** the list has the card of each member and, as before, the hash of
  the key that waits in their mailbox and is replaced every week.

## Signing in, and the code in person

Both signatures have to be good. One alone is worth nothing.

- **Relay:** the device sends pk_ed, pk_mldsa, H(pk_xwing) and both signatures
  over the relay's name, the ID and the nonce: 5389 bytes. The relay compares
  the keys with the ID and stores none of them.
- **In person:** an ML-DSA signature is 3309 bytes, and a QR code holds 2953 at
  most. So pk_mldsa and this signature go through the chat, and the code has the
  Ed25519 signature and the hash of the other: 96 bytes.

## Every start is checked

From a link and in a group alike:

1. The first packets of A bring its card, locked, and its X-Wing key. B refuses
   them if the key does not belong to the card.
2. B answers at once. Its answer is locked with the X-Wing key of A as well, and
   it is **empty**: until the start is certain, what B writes waits. Otherwise
   it could be read by somebody who made a false start and steals the X-Wing key
   of A one day.
3. A turns at once. Now B knows that it was A.

Nothing rests on Diffie-Hellman between the identities any more. It stays in the
first keys as an extra: without it, any member of a group could make false
starts in the name of another. They would never become certain, but they are a
nuisance, and this way it takes a quantum computer.

**From a link**, B takes one start and erases sk0 and s with it, as before.

**In a group**, false and real starts can cross:

- A start that is not certain never replaces another one, nor a start of one's
  own. They stay side by side, four for each member at most. Then the oldest
  goes.
- Whoever has a certain start does not answer new ones.
- If two become certain, the one that the smaller ID made is used, on both
  sides. "The first one stays" is wrong: the two can then use different ones.
- What was sent in a start that is given up is sent again in the other.

## The seal stays

It is X25519, and hides only which kind of packet it is, and in the first
packets the locked card. X-Wing would add 1088 bytes to every packet. A quantum
computer that opens it learns no text and no ID.

## Room in a packet of 4096 bytes

| Packet | Text that fits |
|---|---|
| Regular | 1629 bytes, as before |
| First packets | 301 bytes, was 1581. Longer ones take 8192 |
| Answer with the check | empty |

## What still depends on older kinds of keys

- **The seal**, as above.
- **The connection to the relay** (TLS) and **Tor**. Both are outside the
  protocol. They hide who talks to the relay, not what is written.
- **Updates of the app and the sticker catalog.** The app checks both with an
  Ed25519 key, and Android checks the update with the key that signed the app.

## Where it is

| Part | File |
|---|---|
| IDs, signing in, the code in person | [crypto.dart](../app/lib/core/crypto.dart), [identity.js](../server/src/identity.js) |
| ML-DSA-65 | [sign.rs](../app/tor/src/sign.rs) with the Rust crate `ml-dsa` in the app, `@noble/post-quantum` on the server |
| The start and the check | [ratchet.dart](../app/lib/core/ratchet.dart) |
| Starts side by side | [ratchets.dart](../app/lib/core/ratchets.dart), [xmpp.dart](../app/lib/core/xmpp.dart) |

The two libraries were written by different people. A test makes 25 keys and
signatures with both and compares every byte.

ML-DSA-65 is in the part of the app that also has Tor, which exists for Android.
An iPhone version would need that part first.
