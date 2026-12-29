# ProVerif models of Turning Keys

Models of the design specification Turning Keys. The first three are of version
1.1, and [the ones of today](#the-post-quantum-version) are further down. They say
nothing about any implementation.

In all of them, the relay is the attacker: it controls the network and can read, drop,
change and repeat every packet. The building blocks (X-Wing, X25519, HKDF, AEAD)
are taken as perfect. "True" means that ProVerif found no attack under these
assumptions.

## Run

With [ProVerif](https://bblanche.gitlabpages.inria.fr/proverif/) 2.05:

```bash
proverif turning-keys.pv
proverif groups-start.pv
proverif groups-check.pv
proverif groups-check-reached.pv
```

The first takes about 20 minutes, nearly all of it for the two questions about
recovery. The others take a minute or less each, or a little more for `groups-check.pv`.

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

## The check of the starter: `groups-check.pv`

The check in groups (Section 5.7), against an attacker who also has a quantum
computer while a conversation starts. It gets the private identity key from any
ID. X-Wing and symmetric encryption still hold. X starts with M.

| Question | Answer |
|---|---|
| Do messages between two honest members stay secret, before and after the check? | true |
| Before the check: does a start that opens come from the member it names? | **false** |
| After the check: does it, unless that member is dishonest? | true |
| Does an answer that X opens come from M? | true |
| Was a start that M gave up, and names in its answer, really from M? | true |

- **The second answer** is the reason for the check. Until it is done, a device
  must mark messages and put everything else aside.
- **The check can be completed.** ProVerif cannot decide that in the full model.
  `groups-check-reached.pv` has one starter and one receiver, and there the last
  step is reached: `not event(Checked(...)) is false`.

## What is not shown

- Door keys, late messages, the seal and padding.
- Groups beyond the first message: how lists are merged, two members who start at
  once, joining, and who wrote a message. Merging needs a model checker rather
  than ProVerif.
- For a link: an attacker with a quantum computer while the conversation starts,
  and who has the link. The specification gives no protection there.
- That a member can always finish the check. Somebody with a quantum computer who
  starts first in the name of a member keeps that member from starting.
- That any implementation follows the specification.

## The post-quantum version

Models of the design in [docs/post-quantum.md](../docs/post-quantum.md), which is
Turning Keys 1.4. Here the attacker has a quantum computer from the beginning, and DH between identities is
left out, as nothing may rest on it. `python3 each.py quantum-link.pv` asks each
question on its own, which takes seconds; add the path of ProVerif if it is not
installed.

| Model | Question | Answer |
|---|---|---|
| `quantum-identity.pv` | Did whoever signs in sign for this relay and this nonce, once, even if Ed25519 or ML-DSA is broken? | true |
| | Was a code in person shown by that device, to this one? | true |
| `quantum-link.pv` | Do messages stay secret, also after the lasting keys and the link are stolen later? | true |
| | Once checked, is a start from the ID it names, also if others have the link? | true |
| | Is an answer from whoever made the link? | true |
| | Is a start from the ID it names before the check, if others have the link? | **false**, the reason for the check |
| `quantum-groups.pv` | The same questions between two members, with dishonest members | the same answers |
| `quantum-link-reached.pv`, `quantum-groups-reached.pv` | Can the check be completed? | yes (`not event(Checked(...)) is false`) |

`python3 quantum-crossing.py` goes through every order in which two members can
start at once while others make false starts: both always end up with the same
real one. With the argument `first` it shows that "the first that becomes
certain stays" does not do that.

`python3 quantum-recovery.py` answers what a thief can read who copies everything
one phone has, its lasting X-Wing key and the link included, and listens from
then on. It works out everything that follows in one conversation with the new
start in front, for a copy after each of the first seven turns:

- nothing from before the copy;
- at most the messages up to the next turn of the phone that was copied;
- nothing after that.

With the argument `silent` the copied phone only reads. Then the thief reads
everything that is sent to it, without end. That is why a phone that only reads
sends an empty answer after a while.

This is a calculation for one conversation and a thief who changes nothing.
`quantum-recovery.pv` asks ProVerif the same for any number of conversations and
an attacker who changes packets until the copy, which comes after the first turn
of the phone that started:

| Question | Answer |
|---|---|
| Does what was sent before the copy stay secret, with the start and with the first turn? | true, true |
| Can the thief read the next answer, made for a key it copied? | **false**, as expected |
| Does the answer after that stay secret from a thief who only listens? | true |
| Was what B opens after the check sent by A? | true |
| Does the model get that far? | yes (`not event(BRecv4(...)) is false`) |

To finish, the model derives keys from the secrets and the label only, counts
names per conversation, and states which keys the thief never gets. The first two
can only add attacks, so the answers hold for the full model too; ProVerif proves
the third (26 statements) before it uses it. `python3 each.py quantum-recovery.pv
1800` takes about 10 minutes.

Everything under "What is not shown" above is not shown here either.
