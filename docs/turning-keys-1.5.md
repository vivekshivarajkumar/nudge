# Turning Keys 1.5

This is the wire profile and implementation contract for the `elegance` branch. Normative words MUST, SHOULD and MAY describe requirements for this profile. The [older ratchet notes](ratchet.md) and 1.4 audit material describe earlier versions.

## Cutover

Use new relay storage, a matching app and fresh invitations. No version negotiation, import, multi-admin transition or fallback is defined. A mismatch MUST fail closed. The app uses local storage generation 4. On a populated older installation it blocks messaging until the user confirms deletion. This drops relationships, chats including hidden ones, membership, ratchets and verification state. The local profile, appearance and sticker packs can stay. Fresh privacy defaults apply. A failed reset can be retried. No remote deletion of copies on other devices is implied.

## Scope and boundaries

A conversation has a local identifier, a relationship identity and mailbox, shared lifetime policy, and private disclosure preferences. A participant uses fresh keys for each new relationship. A group consists of one membership record and independent pairwise sessions between group identities. An invitation bootstraps a conversation. An envelope carries one encrypted communication. A mailbox holds sealed envelopes temporarily.

| Reference module | Interface and state under app/lib |
| --- | --- |
| Identity | `core/crypto.dart`, `identity.dart` provide Account, IdCard, Invite and verification |
| Session | `core/ratchet.dart`, `ratchets.dart` manage the pairwise turns and persisted Talk records |
| Conversation | `core/models.dart`, `groups.dart`, Store and its group and activity extensions manage policy, membership and outboxes |
| Transport | ChatTransport, `xmpp.dart`, `line.dart`, `letterbox.dart`, `mailbox.dart`, Road and Tor carry traffic |
| Storage | `core/vault.dart`, `chat_log.dart`, `ageing.dart` maintain encrypted storage, recovery and expiry |
| Media | `core/files.dart`, voice, sticker and Android document adapters handle bounded file streams |

These are responsibility boundaries in one app. Store coordinates the modules. No global directory, public groups, backup recovery, linked devices or successor election is defined.

## Encoding

Bytes concatenate left to right. Quoted protocol labels use UTF-8 with `\n` denoting one LF. H is SHA-256, MAC is HMAC-SHA-256. Hex is lowercase. B64 is standard padded base64, U64 is URL-safe base64 without padding unless specified. JSON is compact UTF-8 with string keys. Hash inputs use the indicated array order, no spaces, unescaped non-ASCII, JSON escaping for quotes, backslashes and controls, and decimal integers. Times are Unix milliseconds unless specified. Reject a wrong version, malformed length, invalid authentication or unknown kind. Optional fields may be omitted. Ignore unknown extension fields. Never treat invalid input as authority for a change.

A card is Ed25519 public key (32), H(ML-DSA-65 public key) (32), H(identity X-Wing public key) (32). ID is hex(H(card) || H(H(card))[0:4]), 72 characters. Validate the checksum and match each received card to its expected ID. Reject self, invalid and weak keys. Use independent secure randomness for new keys, secrets and message IDs.

### Invitations and offers

- `nudge://add/15.CODE` or `https://host/add#15.CODE`. CODE is U64 of the 32-byte ID hash, 16-byte initial door key, H(offer public key) and 16-byte invitation secret S, in that order. Exactly 128 characters follow `15.`. Group links append `?g=1`. A custom relay may append `?s=host` or `&s=host` on the app link. Use the HTTPS host when present. Keep the fragment private.
- A normal direct invite is single-use. Unused direct links expire locally after 24 hours, with a displayed QR held while shown. Each joining device creates a fresh identity. An accepted invitation is replaced by peer-specific doors. A reusable group link has its own mailbox. The owner must approve shared-link requests in the app. Sending a one-use group invitation to a friend preauthorizes its first valid use.
- Offer bytes are a fresh 1216-byte X-Wing public key P followed by the 96-byte card encrypted with a 16-byte tag. Use AEAD below, key K(L,S,`card\n` || ID,1), associated data ID. Check the offer fingerprint before starting. For a group member, use the secret and fingerprint from the accepted list. Rotate group offers every seven days, retaining prior private keys for four days for delayed packets.
- A group opening door is U64(MAC(group secret, `nudge-group-door-v2:` || recipient ID)[0:16]). Other doors are private 16-byte capabilities. A peer learns its return door inside each packet. Relay door hashes are hex(H(raw door)). Do not log doors or invitations.

## Relay state machine

One connection per mailbox. Use TLS in production. WebSocket `/ws`, subprotocol `xmpp`, header `x-nudge-id` equal to the mailbox ID. Use one XML element per text frame up to 65,536 bytes with no DTD, comment or processing instruction. Namespaces are framing `urn:ietf:params:xml:ns:xmpp-framing`, SASL `urn:ietf:params:xml:ns:xmpp-sasl`, bind `urn:ietf:params:xml:ns:xmpp-bind`, streams `http://etherx.jabber.org/streams`, client `jabber:client` and TK `urn:nudge:e2e:15`.

| State | Required exchange | Next |
| --- | --- | --- |
| Open | Send framing `open` with to=domain and version=1.0. Receive framing open and stream features offering the required mechanism | Authenticate |
| Authenticate | SASL `auth` mechanism `X-ED25519-MLDSA65-TK15`, text B64(ASCII ID). Receive SASL challenge containing B64(32 random bytes) | Respond |
| Respond | SASL `response` with B64 of the proof below. Require SASL success | Reopen |
| Reopen | Repeat open and require bind and TK mailbox features | Bind |
| Bind | Client `iq` type=set, id=bind, empty bind child in bind namespace. Require result with bind/jid `ID@domain/phone` | Ready |
| Ready | Register doors, collect and acknowledge envelopes, refresh doors or retire the mailbox | Ready or closed |

Sign `nudge-auth-v15\n` || domain || LF || ID || LF || nonce. The proof contains Ed public key (32), ML public key (1952), X-Wing identity public key hash (32), Ed signature (64), ML signature (3309). Recompute the ID and require both detached signatures. Consume the challenge once. A failed authentication emits SASL failure and closes. Reject suspended sessions from other versions.

Send TK `doors` with optional `open` hash attribute, `keys` child with zero to 32 space-separated door hashes, optional `offer` child with B64(1328 bytes). Replace the full set atomically. Pad a group mailbox with dummy door hashes to 32 and sort. Wait for empty TK doors before relying on it. TK `gone` deletes a mailbox and receives gone then close.

A client-namespace `message` with type=chat and to=`ID@domain` carries a TK `payload` with B64(sealed bytes). Stored messages include decimal `seq` and `hour` (floor of receipt time in Unix hours). Live messages omit both. Allow 100 outstanding stored messages. After durable processing, send TK `received` with the same seq. This removes the queued copy. A duplicate already processed is acknowledged again. Drop irrecoverably malformed payloads, never acknowledge transient local storage failure as success. Reconnect for unconfirmed deliveries. Stream errors close the connection. Conditions include not-authorized, host-unknown, invalid-namespace, bad-format, unsupported-encoding, restricted-xml, not-well-formed, policy-violation, connection-timeout, internal-server-error and undefined-condition.

Use separate unsigned HTTPS connections per recipient, with no cookies or sender ID. Both endpoints require `x-nudge-version: 15`, `x-nudge-to` (ID) and `x-nudge-door` (U64 door, 22 characters).

| Request | Additional fields | Success |
| --- | --- | --- |
| GET /offer | No body | 200 with raw offer |
| POST /send | Binary sealed packet, `x-nudge-mid` of 8–64 URL-safe alphanumeric, minus or underscore characters, optional `x-nudge-live: 1` | 204 for accepted, duplicate or best-effort live dispatch |

Use an opaque stable mid per recipient, session start and logical delivery for retries. Never reuse across recipients. The default relay accepts at most 48,128 bytes, with a 1,000-message queue and three-day retention. Limits and sweep times can vary. Live delivery is never queued. 400 means malformed, 403 denied or stale door, 404 unknown route, 408 timeout, 413 oversized, 429 rate limited, 500 internal failure and 507 full. Do not follow redirects. Recover stale doors through current session or owner state. Back off and retry transient failures, preserving order. HTTP success means relay acceptance only.

## Session state machine and packet layout

Use the libsodium X-Wing KEM (ML-KEM-768 plus X25519), 1216-byte public keys, 1120-byte ciphertexts and 32-byte secrets. Both signature algorithms and hybrid key establishment are mandatory. Chat content is unsigned. There is no cipher selection.

- L is the UTF-8 string `nudge-ratchet-v15`. K(salt,secret,info,n) is HKDF-SHA-256 output split into n successive 32-byte keys. Extract with MAC(salt,secret). Block i is MAC(extract, previous block || info || byte(i)), beginning at 1 with an empty previous block.
- AEAD uses XChaCha20-Poly1305-IETF, 24 zero nonce bytes and a single-use key, with the 16-byte tag appended. A repeated offer or encrypted card under the same key MUST have identical input. Header encryption uses XSalsa20-Poly1305 secretbox, fresh random 24-byte nonce followed by 16-byte MAC and ciphertext.
- Outer sealing uses libsodium crypto_box_seal to the recipient's Ed25519 public key converted to Curve25519, adding 48 bytes. Choose the smallest sealed size in 4096, 8192, 16384, 45056 that fits. A receiver checks lengths before parsing.
- Inside the seal, front = byte(15) || byte(mode) || mode-specific prefix || encrypted header. The remainder is AEAD of return door (16) || payload || byte(128) || zero padding to the chosen size. Associated data = sender ID || LF || recipient ID || LF || front. An empty payload is mandatory session traffic when a reply is due. Strip trailing zeros and require the delimiter.
- Every decrypted header starts with two unsigned 32-bit big-endian counts (length of previous sending chain, zero-based index in this chain), then the sender's fresh turn public key. The rest depends on mode. Use the same prefix, key pair and KEM answers throughout a sending chain.

| Mode | Prefix | After counts and public key | Plain header bytes |
| --- | --- | --- | --- |
| 1 opening | initial ciphertext C, encrypted starter card (112) | starter identity X-Wing public key | 2440 |
| 2 check | empty | turn ciphertext and identity check ciphertext | 3464 |
| 0 turn | empty | turn ciphertext | 2344 |

1. **Invited → opening.** Starter A encapsulates to B's validated offer P, producing C and Z. Encrypt A's card with AEAD, key K(L,Z || S,`name\n` || H(C),1), associated data B's ID. Compute D = H(`nudge-between-v2` || X25519(static A,static B)) using converted Ed25519 keys. Initial keys = K(L,Z || D || S,`start\n` || A || LF || B || LF || H(P) || H(C),5). In order these are root, A sending chain, A header, A next sending header, B first sending header. Use H(C) as the start identifier.
2. **Opening → awaiting proof.** B decapsulates, decrypts the card, verifies the identity key fingerprint in the opening header, and derives reciprocal keys. For its first reply B encapsulates independently to A's turn public key and A's identity X-Wing key. Use mode 2 and an empty application payload while uncertain. Keep unconfirmed starts separate. Defer group controls and membership decisions until authentication completes.
3. **Reply → established.** For a turn with peer public key U, ciphertext V and shared secret W, derive K(root,W,`turn\n` || H(U) || H(V),3). For the check replace the label by `check\n`, append the second secret to W and append H(identity public key) || H(check ciphertext) to info. Outputs are new root, new directional chain, next header key for this direction. Use the previously reserved header key for this turn. Require the check on the first answering turn. A decapsulates both and replies under a fresh mode 0 turn, even if empty. B's successful receipt confirms A. When simultaneous starts both become certain choose the lower starter ID. Keep up to four uncertain inbound starts, retaining superseded sessions for up to four days after settlement.
4. **Established → established.** For each direction change, encapsulate to the latest peer turn public key, generate a fresh local KEM pair and advance as above. Within a chain, message key = MAC(chain, byte(1)), next chain = MAC(chain, byte(2)). Save advanced state before transmission. On receipt try skipped keys, current header and next header. For a new turn finish skipping through the previous chain length, reset the receive index to zero and invalidate the old sending chain. Limit forward skips to 100,000 and retained skipped keys to 200 for four days. Consume each key once. Commit speculative state only after authentication succeeds. Erase retired secrets. Never advance on an invalid tag.
5. **Idle → quiet answer.** Receiving application traffic without a reply schedules an encrypted empty answer for renewal. The reference delay is randomized over 30–120 minutes, with shorter recovery retries for overdue timers. Empty answers do not trigger endless answers. Setup challenges, quiet answers and relay acknowledgements operate independently of every disclosure setting.

## Application envelopes

Use `v` = integer 15. Ordinary payloads are JSON objects. Generate a random 16-byte ID as 32 hex digits. For a group message use 16 random hex digits R followed by the first 16 hex digits of H(`nudge-group-v1\n` || sender ID || LF || R). Check authorship before accepting group messages and deletions. Application IDs are distinct from mailbox sequence numbers and HTTP mids.

| Message field | Value |
| --- | --- |
| v, id, k, b | Version, message ID, kind string and body string. IDs and reply IDs are bounded at 64 characters. Text is bounded at 16,000 UTF-16 units and 36,000 UTF-8 bytes, subject to packet fit |
| t, n, p | Write time, display name (24 Unicode scalars after cleanup), avatar string or empty. Group avatars use drawn faces only |
| o, q | Optional placement time and reply message ID |
| x | Optional lifetime in hours, 24 or 168. Omit for persistent messages |
| h, l | Optional group stamp and previous message ID for this recipient |
| w | Optional object of up to six group message IDs to U64(first 20 bytes of H(`nudge-said-v1\n` || JSON([id,k,b,q,x,t]))). Use null for absent entries in the digest array |

Senders MUST fit the final encoding including JSON escaping. Treat placement older than four days or more than ten minutes ahead as absent. Clamp future display times to receipt time. Check display time against the relay hour with ten minutes slack, falling back to receipt on disagreement. Order by placement and ID where possible, tracking late, duplicate and missing messages.

| k | Body |
| --- | --- |
| hello | Decimal initial lifetime 0, 24 or 168 for a new direct relationship. Zero means never. Subsequent greetings cannot reset policy |
| text, nudge | Text, or empty for a nudge |
| words | Style, vertical bar, 1–24 grapheme clusters. Styles are love, party, night, laugh, angry, sorry, hello, wow, chill, neon |
| sticker, named | Built-in sticker catalogue ID, or a name-enabled ID then vertical bar and a single-line name of 1–40 graphemes |
| invited | One-use group link then vertical bar and group name |
| added | 32-hex file ID then vertical bar and decimal part count |
| voice | Decimal milliseconds (1–6 digits), vertical bar, 1–48 lowercase hex amplitude digits, vertical bar and decimal part count. Reference recorder limits recordings to two minutes |
| document | Compact JSON string encoding [filename, byte count, lowercase hex SHA-256 of the file] |

Use the [presentation catalogue](../conformance/catalogue.json) for sendable sticker IDs, name-enabled stickers, avatar IDs, background colors and the zero-based chat theme index. A drawn avatar is an avatar ID, sticker ID or `mix-ABCDE` (five digits with inclusive maxima 7,4,5,5,6 respectively), optionally followed by `~` and a zero-based decimal background index. A private profile photo uses `photo|fileID|parts`, with a 32-hex file ID and 1–5 parts. Do not forward a photo descriptor to a group. Missing art may use a local placeholder. Theme revisions range from 1 through 2^53−1 and direct lifetime revisions from 1 through 2^40.

Local nick, event and theme rows never travel as message kinds. Treat unknown presentation catalogue items as unsupported. A document must have 1–600,000 bytes and a clean, trimmed name of 1–100 Unicode scalars without leading dot, slashes, control or directional override characters. Never interpret this as a path. Use the system save picker. A user-exported copy is outside the disappearance policy.

Media uses separate encrypted JSON objects with v, k=`part`, id=`messageID-index`, f=file ID, i=zero-based integer index, b=B64(raw bytes). Pad JSON on the right with spaces to at least 30,000 bytes. Use 1–20 chunks of 30,000 bytes except the final 1–30,000 bytes. Voice and document file IDs equal the message ID. Added stickers may reuse a separate file ID. Deduplicate by file and index. Require the declared parts before exposing a document and verify total length and digest. Purge unreferenced files on expiration or deletion.

### Notes, receipts and consent

Notes contain v, id, k and b (string up to 64 UTF-16 units). Use a new ID per operation, retained on retransmission. Only typing, here and gone use the live transport flag. Drop mismatched live/stored notes.

| k | b and handling |
| --- | --- |
| typing | Empty. Throttle to once per four seconds and clear after six seconds |
| here | `ask` requests presence, empty answers online |
| gone | Nonnegative decimal seconds since leaving (empty means zero), or `hide` to clear disclosure |
| delivered, seen | Newest received or read message ID. A read implies receipt. Group controls target only the author |
| name, nick, face | Display name, nickname (empty clears) or avatar descriptor |
| theme, life | Decimal revision, vertical bar, theme index or lifetime in hours. Higher revision wins, then lexicographically greater change ID |
| themeApplied, lifeApplied | Accepted change ID. Retry outstanding changes until confirmed or superseded |
| retract, retracted | Original message ID for deletion request and acknowledgement |
| react | Message ID, vertical bar, one emoji grapheme or empty to remove |
| verified | Empty. Peer reports its scan. Does not verify it locally |

A direct identity proof instead uses raw `proof15\n` followed by the 1952-byte ML public key and 3309-byte signature over `nudge-contact-v2\n` || sender ID || LF || recipient ID. The QR string is `nudge-verify-v2:` followed by U64(Ed signature on the same bytes || H(ML signature)). Check the card binding, both signatures, direction and hash. Only local comparison marks this exact identity verified. A different identity requires fresh verification.

Device defaults for online, last seen, typing, read and delivery are all off. Each local conversation stores independent inherit, enabled or disabled choices. Inherit reads the current device default. No choices appear in relay state or a membership snapshot. Live presence and typing display require both peers to opt in. Disabling sharing cancels pending optional disclosures where still locally queued. It cannot recall a packet already sent. The default lifetime of 24 hours seeds new relationships. Direct participants share changes. A group owner sets group lifetime. Changes affect future messages. Local countdown starts at send completion or receipt.

## Membership state machine

Group control payloads are JSON with v=15, k=`group`, o=operation, id=32 hex digits (omitted on setup replies). They travel over authenticated pairwise sessions. Never trust a sender ID supplied by JSON. A newly created group has revision 1, one owner, a fresh 16-byte secret, and at most 32 active members including the owner. Every addition uses a new group identity. Link mailboxes and direct identities have no administrative authority.

| State or operation | Preconditions and transition |
| --- | --- |
| Joining | Open the link, send `knock` with c=B64(card), n=name, p=B64(offer fingerprint) and optional f=drawn face. Retry on reconnect. The link verifies sender, enrollment mode and capacity. `wait` leaves the applicant pending, `no` or `full` ends the attempt. An accepted link returns a list containing the applicant and a distinct owner |
| Member | Exchange messages directly with current members. A member cannot publish a roster. `key` with p=B64(new fingerprint), r=increasing revision updates the sending member only. `proof` carries b=B64(contact proof), `verified` reports a comparison. `react` carries i=message ID and e=emoji or empty. `drop` carries i=sender's own message ID. `seen` and `delivered` carry i=target message ID |
| Owner | Admit, remove, rename, set lifetime or transfer. Publish full `list` at a higher revision for each decision. On removal rotate the opening secret, distribute it only to remaining members and send `out` using the removed member's previous access. Revoke outstanding links on a departure or transfer |
| Transfer | Old owner changes itself to member and exactly one current member to owner. Persist the new list and outbound copies with a signed transfer record before sending. Former owner immediately loses administrative rights. It retains a local copy of the authenticated handoff to replay directly to an offline successor on a stamp mismatch or recovery request. A newer snapshot or loss of membership retires the copy |
| Departure | `bye` means the sender leaves. Include proof for forwarding. Forwarding requires who=leaver ID and valid proof. Record a permanent tombstone, discard queued ordinary sends to them and exclude their traffic. If an owner remains, it rotates the secret and publishes a new snapshot |
| Frozen | Owner leaves without a transfer. Continue among remaining peers, allow voluntary departures, deny administration. An unreachable owner similarly stalls administration. Form a fresh group for recovery |
| Left | No messages or administration. Rejoining uses a new invitation and identity |
| Repair | A different stamp prompts `lost` with h=local stamp and rev=local revision. Empty h requests refreshed key information. Return missing signed `transfer` records, then request a current snapshot from the resulting owner. A known signed departure can be forwarded on disagreement |

### Snapshot and evidence

A list contains rev, n=group name (1–40 Unicode scalars), nr=name revision, s=B64(opening secret), sr=secret revision, lh=lifetime hours (0,24,168), lv=lifetime revision, m=array of unique member records. Revisions are integers from 1 through 2^40. Active records carry c=B64(card), n=name, r=1 member or 2 owner, v=role revision, at=nonnegative join time, p=B64(32-byte offer fingerprint), optional pv=fingerprint revision (default 1), optional f=drawn face up to 64 UTF-16 units. A tombstone carries id, r=0, v and at. Send up to 80 recent tombstones. Locally retain the departed IDs. Omission from the active list removes a prior member. A removal requires an increased secret revision. An offline mailbox can still advertise a previous opening door. For the removal alone, on 403 the sender may try earlier retained doors predating removal, keeping the recipient card and offer fingerprint pinned. The reference app keeps at most three prior group secrets. Join time confers no authority.

Only an expected link may bootstrap the first snapshot. Subsequently require the authenticated current owner, strictly increasing revision, exactly one matching owner, own inclusion, unique IDs and no rollback of policy revisions. Reject a changed property at an unchanged property revision. Validate a complete snapshot before applying it. Ignore stale snapshots and duplicate decisions. Locally known departures dominate late lists. Keep the most recent member offer revision.

A handoff list includes `transfer` = {from, next, rev, proof}. The old owner's ID and the successor ID must differ. The signed revision must equal the list revision. For repair, operation `transfer` carries the same object. Accept only a valid decision from the current owner at a higher revision. A forwarded record selects a known successor and requires its snapshot. The chosen successor requires the original authenticated handoff list. An `out` from a new owner may include the latest handoff as evidence if it arrives first.

Proof = B64(Ed signature || ML public key || ML signature) over `turning-keys-1.5/group\n` || signing ID || LF || decimal revision || LF || next ID. A voluntary departure uses revision 0 and empty next ID. Verify the signer's card binding and both signatures. Group IDs MUST be unique per relationship because this evidence is bound to them. Only governance evidence is transferable here. No signature is added to chat messages.

The stamp is the first 16 hex digits of H(JSON([rev,n,nr,s,lh,lv,...rows])) with each row [ID,r,v] for active members sorted by ID. For in-person group comparison compute D for each active member in this order as H(ID || LF || B64(fingerprint) || LF || decimal at || LF || decimal r || LF). Compute P = H(`nudge-group-code-v15\n` || concatenated D values). QR is `nudge-group-v15:` plus padded URL-safe base64 of P followed by the first four bytes of each D. Compare full P. Short prefixes only help locate differences. The spoken code uses the first 48 bytes of SHA-512(P) as twelve big-endian uint32 values modulo 100000, zero-padded to five digits.

### Consistency and limits

Assume one honest non-equivocating owner at a time, fresh identities, durable local state, authenticated sessions, and eventual delivery or repair of missing authority transitions, final snapshot and departures. Within an ownership term a newer full revision supersedes earlier revisions. Under these assumptions a valid handoff fixes the authority for the next term and tombstones only grow. Taking the latest authorized active set minus final departures therefore gives the same surviving participants. This is a design argument. Same-revision equivocation by a malicious owner is outside it. Compare group codes independently when uncertain.

A finite queue cannot guarantee repair after indefinite disconnection. Missing successor enrollment, a lost handoff when the former owner is also gone or departure of the only peer retaining required evidence can leave administration unavailable. No automatic takeover is permitted. A removed participant may retain previous messages and learn anything sent by a peer still unaware of the removal.

## Evidence and limits

The security objectives are relationship separation, hybrid authentication, forward secrecy, recovery after a fresh uncompromised turn, unsigned content, durable delivery and minimal metadata. Assume secure random generation, appropriate primitive implementations, uncompromised endpoints after recovery, protection against storage rollback and a trusted channel for sharing invitation secrets or comparing identities. Neither the relay nor a device that has copied content can be compelled to erase it. Tor is enabled by default where supported. The relay still observes destination, delivery timing, packet size class, per-door activity, retries and live flags. Optional signals and receipt timing can reveal activity to recipients. A quiet answer is traffic even with all five preferences off.

| Evidence | Reproduce from repository root | Scope |
| --- | --- | --- |
| Bounded state exploration | `python3 conformance/membership.py` | Five identities, duplicate and reordered snapshots, one handoff, removal, voluntary exit, fair repair and freeze |
| Machine-readable vectors | [vectors.json](../conformance/vectors.json) and `cd app && flutter test test/protocol_test.dart` | Invitation, ID, door derivation, group ID, receipt, document, rejected versions, roster limits and all 32 preference combinations |
| Independent implementation | `cd app && flutter test test/interop_test.dart` | [Python peer](../conformance/peer.py) and Dart exchange offer, opening, identity check, text and receipt. Requires Python 3 and X-Wing-enabled libsodium. Set TK_SODIUM to its path on non-macOS hosts |
| Integration and recovery | `cd app && flutter test` and `cd server && npm test` | Local relay, ordering, offline delivery, restarts, fresh start, membership, disabled activity, file delivery and identity checks |
| Formal proof | No completed 1.5 proof | Earlier symbolic work is historical. The bounded model abstracts signatures and transport. The Python peer shares a primitive library and covers one ordered session, not a full second client or independent audit |

This development profile still needs independent review and wider interoperability testing before production use. App-specific rendering catalogues, group repair under prolonged loss and platform user interfaces are outside the cross-implementation fixture.
