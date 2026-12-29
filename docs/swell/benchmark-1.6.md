# Turning Keys 1.6 against six other designs

Compared on 30 December 2026 against SimpleX, Threema, Session, Signal, WhatsApp and the Swell Protocol, from each project's own documents on that date. Where a document does not answer a question, the cell says so instead of guessing. Nothing here claims Turning Keys is safer than any of them; it says what each design does and what it leaves open.

Documents read: Swell eprint 2026/2924 abstract, the swell-protocol spec draft 3, its threat model, formal results and roadmap; SimpleX overview-tjr.md revision 4 (2026-03-09), the v5.6 quantum-resistance post and the Trail of Bits audit post of 21 November 2026; Session docs and the protocol v2 post of 13 October 2026; the Threema cryptography whitepaper, the Ibex posts and the IBM Research post of 24 February 2026; the WhatsApp Encryption Overview, version 10, dated 30 October 2026; Signal's SPQR post of 2 October 2025. Signal rows marked † were not re-verified against a current Signal document today.

## 1. The seven designs

| | Turning Keys 1.6 | Swell draft 3 | SimpleX | Session | Signal | WhatsApp | Threema |
| --- | --- | --- | --- | --- | --- | --- | --- |
| First contact | out-of-band invite link, direct link single-use, 24 h local expiry; no directory | out-of-band invite code, 162-byte payload; no prekey directory | one-time invitation or reusable address link; no user directory | Account ID published to a swarm | server prekey directory, phone number or username† | server prekey directory keyed by phone number | server directory keyed by Threema ID, or a hash of phone number or email |
| Identity | 72-hex ID over Ed25519, H(ML-DSA-65) and H(X-Wing); fresh keys for every relationship | one X25519 identity key, Ed25519-style SwellSig over it; 12-word phrase | no re-used identifier between queues | Ed25519 Account ID, 66 hex characters | long-term Curve25519 identity key† | long-term Curve25519 identity key | 8-character Threema ID over Curve25519 |
| Post-quantum handshake | X-Wing, X25519 with ML-KEM-768, 1216-byte offer | X25519 with ML-KEM-768, PQXDH style, no prekey signatures | sntrup761 with X25519, chosen over ML-KEM | v2 only, X-Wing style, in development | PQXDH, X25519 with ML-KEM-768† | none in version 10 of the whitepaper | announced with IBM Research, nothing shipped |
| Post-quantum ratchet | KEM encapsulation on every turn | epoch key renewed after at least 25 messages or 6 hours | two lock-step KEM exchanges inside the ratchet | keys rotate about every 12 hours in v2 | SPQR epoch ratchet beside the double ratchet, the triple ratchet† | none | none |
| Post-quantum authentication | yes, Ed25519 with ML-DSA-65 on decisions and at the relay | no, classical, stated as a known limit | signatures authorise relay commands only | no | no† | no | no |
| Forward secrecy | per turn, 200 skipped keys kept 4 days | per message, up to 2000 skipped keys kept 15 days, link frames have none | per message | none in v1, planned in v2 | per message† | per message | per message with Ibex, otherwise none |
| Groups | pairwise sessions, no group content key, at most 32 active members | pairwise sessions, "Swell groups never had sender keys" | pairwise fan-out, designed for about 100 members, super-peers planned | not documented in the pages read | server-held encrypted membership under anonymous credentials† | sender keys with server-side fan-out, server holds membership | pairwise fan-out, "managed without any involvement of the servers" |
| Group authority | one owner, signed handoffs, last 32 retained, group frozen on equivocation | identity-signed group states | not verified | not verified | server enforces the member list† | server enforces the member list | the creator, with no consistency check documented |
| What the relay sees | door hash, timing, size class, retries, live flags; nothing about groups | channelId and ciphertext type in clear, timing, size, and the identity key in an invite-path HELLO | per-queue sender and recipient IDs, timing | Account ID at the swarm, timing | sender hidden by sealed sender, recipient and timing seen† | both ends, the group, timing, the whole social graph | both ends, timing |
| Padding | 4096, 8192, 16384 or 45056 bytes | 1, 4, 16, 64 or 256 KiB | fixed 16 KB blocks | not found | 160-byte granularity, as SimpleX reports it | not covered | random PKCS#7 |
| Undelivered mail | 3 days, 1000-message queue, 48,128 bytes maximum | not read | days, set by the operator | 14 days in the swarm | until delivery† | until delivery | 14 days |
| Sender address | Tor on by default where supported | app and transport matter, outside the library | 2-hop private routing on by default since v6.0 | onion requests by default | not hidden by the protocol† | not hidden | not hidden |
| Multi-device, backup | neither defined | no sessions in backups; multi-device not stated | one profile per device, data migration by QR | device groups in progress in v2 | both† | companion linking, encrypted backups | multi-device protocol, password-encrypted key backup |
| Independent audit | none | none, "has not had an independent security audit yet" | Trail of Bits 2022, 2024 and November 2026 | Quarkslab 2021 | several† | Meta and external review | external app audits |
| Formal work | ProVerif 43 queries, CryptoVerif 34, across 27 models, Z3 76 obligations | ProVerif and Tamarin on simplified models, 5 proved, 1 known attack, 1 no result, no computational proof | formal modelling inside the 2026 audit, no published proof | none found | SPQR formally verified† | none published | academic reduction for Ibex to Gap-Diffie-Hellman |

## 2. Swell head to head, mechanism by mechanism

Read from the spec draft 3 in the swell-protocol repository, dated 11 November 2026, and its threat model.

| Mechanism | Turning Keys 1.6 | Swell draft 3 | Same |
| --- | --- | --- | --- |
| Account | no phone number, no account at the relay; the key is the account | the same | yes |
| Identity scope | a fresh identity for every relationship: every mailbox is created from its own 32-byte seed, with its own Ed25519, ML-DSA-65 and X-Wing keys and its own 72-character ID | one long-term 33-byte identity key for every contact and every group, restored from 12 words | no |
| Per-relationship keys | kept, and groups are built on them: a fresh membership credential per admission, distinct from every pair endpoint | had them in draft 2 and dropped them, because "groups, 'already connected' detection and the contact record all rest on one identity per person" (spec 3) | they retreated from it |
| Choosing the operator | a custom relay on the invite link, `?s=host`, and the relay is the only service to run | the invite names a mailbox onion, so the format allows another; nothing read says the app lets a person pick one. Version 6 makes the phone itself the onion service | here only, as far as the documents show |
| First contact | out-of-band code, no prekey directory, no prekey signature | the same | yes |
| Code layout | `nudge://add/15.` and 128 characters: ID hash, door key, H(offer key), secret S | `swell:` and 216 characters: onion, queueId, sealKey, identity key, or onion, secret, identity key, authKey | same idea |
| Invite life | single use, 24 hours | single use, bundle expires 24 hours ahead for an invite, 7 days for a link offer | yes |
| Reusable link | group link, owner approves each request | version 16 group link; otherwise one published demo contact only | yes |
| Where mail waits | a door, a 16-byte capability, per pair, the whole set replaced atomically; the relay sees door hashes | a queue per contact at a mailbox onion; the MSG frame carries channelId in clear | close; the routing label is hidden here, theirs is not |
| Padding | 4096, 8192, 16384, 45056 bytes | 1, 4, 16, 64, 256 KiB | same idea |
| Groups | no group content key, no sender keys, every message over the pair's own session | "no server side, no shared key and no sender keys", every frame over that pair's own session | yes |
| A new pair inside a group | a signed private introduction carrying a sealed endpoint offer, forwarded by a member | a one-use invite made for that one identity, sent as INVITE through an admin inside the sessions | yes |
| The group record | revision, prev, one owner, signed; the handoff names the successor | version, previousHash, one sequencer, signed; the state names the next sequencer | yes |
| Equivocation | conflicting verified handoffs freeze the group; an in-person code covers the whole roster | not documented | here only |
| Comparison code | twelve groups of five digits | 60 digits in twelve groups of five | yes |
| Handshake | X-Wing, the published combiner of X25519 and ML-KEM-768, taken from libsodium: 1216-byte public key, 1120-byte answer | the same two primitives, composed by hand; deviation D3 says the combiner has no computational proof | same primitives, different construction |
| Ratchet | X-Wing replaces Diffie-Hellman at every turn, so no turn is classical only | the X25519 Double Ratchet, with a post-quantum epoch key mixed in after at least 25 messages or 6 hours | no |
| Authentication | Ed25519 with ML-DSA-65, on decisions and at the relay | classical only: stolen 12 words impersonate, and a quantum attacker can impersonate (D16) | here only |
| Skipped keys | 200 keys, 4 days, forward skip 100,000 | up to 2000 keys, 15 days | tighter here |
| Repairing a lost session | over the trusted relationship and the current offer | link frames under the static-static DH of the two identity keys, with no forward secrecy (D16) | no |
| Backup | none defined | an SWBK file keyed from the account entropy, holding no sessions, repaired afterwards by link frames | opposite choices |
| Relay accountability | none | an hourly statement signed under a pinned key in a hash-chained log, for an external witness | theirs only |
| Calls | none | DTLS-SRTP, not post-quantum yet | theirs only |
| Independent audit | none | none | yes |

**How near.** The shape is the same, and it was reached independently: no phone number, an out-of-band invite instead of a directory, X25519 with ML-KEM-768, a queue or door per contact, groups with no server side, no group key and no sender keys, a signed roster chain, one operator, a published spec, no independent audit. Of the twenty-six mechanisms above, nineteen are the same or the same idea.

The seven that differ are the ones this design is built on. Every Swell contact and every group state carries one long-term identity key, so one person is linkable across every relationship and group, and their mailbox operator sees that key in clear in an invite-path HELLO (D7). Draft 2 of Swell had per-relationship keys and draft 3 removed them, saying groups and the contact record rest on one identity per person; here the opposite was done, and groups are built on per-relationship endpoints with a separate membership credential per admission. Authentication here is post-quantum, with Ed25519 and ML-DSA-65 together; theirs is classical, and D16 admits a quantum attacker can impersonate an identity. The KEM here replaces Diffie-Hellman at every turn, so no turn is classical only, while Swell ratchets with X25519 and mixes a post-quantum epoch key in every 25 messages or 6 hours. The combiner here is X-Wing, which is published and analysed; theirs is composed by hand and D3 admits no computational proof. A person can point this app at their own relay. Against that, Swell has backups, calls, a witnessed relay log, two implementations with shared vectors and a funded audit plan.

Swell's spec came first in public, on 11 November 2026, with the paper on 21 November and the app on 20 November; this repository starts on 26 December 2026. So the shape is no longer anybody's to claim first. What is unclaimed is the narrower result: an invite-bound messenger whose authentication is also post-quantum, whose identities are per relationship, and whose groups are built on those identities rather than on one key per person.

## 3. Our limitations, and who shares them

Verdicts are a recommendation, not a decision.

| Limitation of Turning Keys 1.6 | Who else has it | Verdict |
| --- | --- | --- |
| No independent audit | Swell. SimpleX, Session, Signal, WhatsApp and Threema have been audited | improve: the cheapest useful step is Swell's, a numbered list of open problems and deviations an auditor can start from |
| Recovery acceptance criteria not yet exercised on mobile | our own test debt, nobody else's | improve: it is the one claim in 1.6 that no report backs |
| A malicious owner can equivocate at the same revision | Threema has no documented consistency check; SimpleX and Session do not document one. Signal and WhatsApp let the server enforce one list | improve, small: members already hold the stamp, so gossiping it between pairs would turn a silent fork into a frozen group |
| No multi-device, no backup | SimpleX is close, one profile per device. Everyone else has both | ignore: deliberate, and the fresh-start recovery story depends on it |
| At most 32 members, no large files | Threema and SimpleX also fan out pairwise, SimpleX designing for about 100. Signal and WhatsApp scale with server fan-out | ignore: the cost is one ratchet per pair and a relay that is told nothing about groups |
| One operator | Swell, Signal, WhatsApp and Threema. SimpleX and Session have many | ignore: short links, one service to run |
| Three days of undelivered mail | Session keeps 14 days, Threema 14, SimpleX days by operator, Signal and WhatsApp until delivery | ignore: less is stored |
| Relay sees destination, timing and size class | all seven, in some form. Signal hides the sender, SimpleX and Session hide the address by routing | ignore: Tor by default is the answer we already chose |
| A leaked invite admits whoever redeems it first | Swell says the same; SimpleX one-time links lock on first access | ignore: comparison codes exist for this |
| No proof covers the whole app and relay | all seven | ignore: keep extending CryptoVerif instead |
| No relay transparency log | Signal, WhatsApp, SimpleX, Session, Threema. Swell has one | ignore: there is no directory and no prekey store here to equivocate about, so a signed hourly statement would attest to little |
| Nothing forces the relay or a recipient to erase a copy | all seven | ignore: already stated in the document |

## 4. Where this design is unusual

Three properties are not matched by any of the six: post-quantum authentication of identities and group decisions, rather than post-quantum confidentiality alone; a fresh KEM on every ratchet turn rather than an epoch; and separate keys for every relationship with no account identifier anywhere at the relay. Two are matched only by SimpleX: no persistent identifier at the server, and address hiding on by default. One is matched only by Threema and SimpleX: a relay that is never told which groups exist.

## 5. Next steps, in the order they are worth doing

1. Publish the open problems and deviations list, as Swell does, so an audit has a starting point.
2. Run the recovery acceptance criteria on real phones and fold the results into the report.
3. Gossip the membership stamp between pairs so same-revision equivocation freezes the group instead of splitting it quietly.
4. Shared test vectors, if a second implementation is ever wanted.

## 6. Publishing this

The venue Swell used is the Cryptology ePrint Archive, which runs no refereeing beyond a check that the work is within the scope of cryptology. A submission needs an author account, a PDF, an abstract, keywords, a category and a licence chosen at submission time; Swell's paper was received on 17 November 2026 and approved on 21 November, so a few days is the usual wait. Posting a preprint there is not treated as a parallel submission, so a conference remains open afterwards.

Already in hand: the 1.6 specification, its eighteen-page report, and the proof results, which are stronger than Swell's on this one point, because 34 of the queries are computational and they state plainly that they have no computational proof.

Still missing for a paper:

- an abstract that states the result in one paragraph, and the claim in one sentence;
- related work: Swell (eprint 2026/2924), PQXDH and SPQR, the post-quantum ciphersuites now going through MLS, SimpleX's sntrup761 ratchet, Threema's Ibex proof;
- the ProVerif, CryptoVerif and Z3 models in a public repository, so that a reader can run them;
- the recovery acceptance criteria run on real phones, or the claim marked untested;
- the sentence that there has been no independent audit, as plainly as Swell says it.

The claim worth making, and not more: an invite-bound messenger with no directory, where authentication is post-quantum as well as confidentiality, where every relationship has its own identity, where groups are built on those identities rather than on one key per person, and where the KEM replaces Diffie-Hellman at every turn rather than mixing an epoch key into a classical ratchet. Not "the first invite-bound post-quantum messenger": Swell published that shape on 11 November 2026.
