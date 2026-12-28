# ProVerif models of Turning Keys

Two models of the design specification Turning Keys 1.1. They need nothing but
ProVerif and say nothing about any implementation.

In both, the relay is the attacker: it controls the network and can read, drop,
change and repeat every packet. The building blocks (X-Wing, X25519, HKDF, AEAD)
are taken as perfect. "True" means that ProVerif found no attack under these
assumptions.

## Run

With [ProVerif](https://bblanche.gitlabpages.inria.fr/proverif/) 2.05:

```bash
proverif turning-keys.pv
proverif groups-start.pv
```

The first takes about 20 minutes, nearly all of it for the two questions about
recovery. The second takes seconds.

## A conversation from a link: `turning-keys.pv`

The start from a link (Section 5.3), the first two turns of the ratchet with
header keys (5.4, 5.5), a thief who copies the state of A after the second turn,
and two more turns after that. Any number of links run at once.

| Question | Answer |
|---|---|
| Do messages 0, 1 and 2 stay secret? | true |
| Do they stay secret after the state of A is copied (forward secrecy)? | true |
| Was a message that B opens at the start sent by A, between these two IDs? | true |
| The same for the answer of B, and for the second turn of A? | true |
| Recovery: is the next answer of B secret from the thief? | false, as the specification says |
| Recovery: is the answer of A after that secret from a thief who only listens? | true |

The last line of the output says that B can open the last message. ProVerif
prints this as `not event(BRecv4(...)) is false`. It shows that the model gets
that far.

## The start between two members of a group: `groups-start.pv`

The first message between two members (Section 8). The group secret is public
here, because a dishonest member knows it. R is a member, and is then removed.

| Question | Answer |
|---|---|
| Does a message between two honest members stay secret, from the relay and from every other member? | true |
| Does a start that opens come from the member it names, unless that member is dishonest? | true |
| Is no start from R accepted after the removal, new or repeated? | true |
| Is each start accepted only once? | **false** |

- **The third answer** rests on the check of the starter's ID against the
  member's own list. It holds for members who have the new list. Without the
  check, ProVerif finds that R gets in.
- **The last answer** is expected. The waiting key of a member is used by
  everybody who starts with it, so the keys alone do not stop an old opening
  packet. The rule in Section 6.2 has to: a device drops it if it has an
  established ratchet with the sender, and handles the packets of one mailbox
  one after another. The model does not contain that rule.

## What is not shown

- Door keys, late messages, the seal and padding.
- Groups beyond the first message: how lists are merged, two members who start at
  once, joining, and who wrote a message. Merging needs a model checker rather
  than ProVerif.
- An attacker with a quantum computer who breaks the identity keys.
- That any implementation follows the specification.
