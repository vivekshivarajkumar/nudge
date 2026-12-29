import 'protocol.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'crypto.dart';

/// One post-quantum double ratchet for each pair of phones.
///
/// It is the double ratchet with header encryption, with X-Wing (ML-KEM-768
/// with X25519) where Diffie-Hellman would be. Every time the conversation
/// turns, the phone that answers makes a fresh secret for the other one's
/// newest public key, and sends a new public key of its own. Every message has
/// its own key, which is gone once it is used.
///
/// Setting up: one phone makes an [invitation], a public key that waits in its
/// mailbox. The other one has its [fingerprint], from a link or from the owner,
/// and starts with [Ratchet.answer]. A secret that came the same way goes into
/// the first keys, and so do both IDs. Nothing is signed, so nobody can prove
/// to others who wrote what.
///
/// The secret says that somebody had the link, or is in the group, and a
/// classical key says who. For everybody else only a quantum computer is in the
/// way. So the first answer is also locked with the X-Wing key of whoever is
/// starting, which their ID stands for. Once they turn, it was them, and until
/// then the start is in [doubt].
///
/// See docs/turning-keys-1.5.md.
class Ratchet {
  final Account _account;
  final String _peer;
  _State _s;
  Ratchet._(this._account, this._peer, this._s);

  static const version = wireVersion;
  static const _first = 1, _later = 0, _checking = 2;
  static const _pk = Account.kemPublicBytes, _ct = Account.kemAnswerBytes;

  /// The header, locked: a nonce, two numbers, a public key, an answer, a tag.
  /// The first packets carry the answer in front instead, because it is needed
  /// to open the header, and the card of whoever is starting, locked as well.
  /// Their header has their X-Wing key.
  static const _counts = 8, _lockBytes = 40, _name = IdCard.length + 16;
  static const overhead = 2 + _lockBytes + _counts + _pk + _ct + 16;

  /// What is left for words in the shortest packet, with the key to the
  /// mailbox before them: in the first ones, and in all later ones.
  static const roomAtFirst = room - _name - _pk;
  static const room = 4096 - _seal - overhead - 1 - 16;

  /// What waits for whoever starts: a public key, and the locked card of whose
  /// it is.
  static const offerBytes = _pk + _name;

  /// How long the secret is that goes into the first keys.
  static const secretBytes = 16;

  /// How long a packet is on its way, with the seal around it. Nearly all of
  /// them fit the first. The last holds a piece of a file.
  static const lengths = [4096, 8192, 16384, 45056];
  static const _seal = 48;

  /// Typing hearts for a phone that is off are never kept, so gaps are normal.
  /// Only the friend can make one, as the header is checked first.
  static const mostSkipped = 100000;

  /// Keys kept for packets that are late, and for how long. The server throws
  /// mail away after three days.
  static const mostKept = 200;
  static const keepFor = Duration(days: 4);

  /// For [answer]. The secret stays here until [accept], and is used once.
  static ({Uint8List public, Uint8List secret}) invitation(Account me) =>
      me.kemPair();

  /// What a link says about an invitation.
  static Uint8List fingerprint(Uint8List invitation) => hashOf(invitation);

  /// What one start is known by.
  static Uint8List startOf(Uint8List answer) => hashOf(answer);

  static final _label = utf8.encode('nudge-ratchet-v15');

  /// An [invitation] with the card of this phone. The link only has the ID,
  /// and the server cannot open this either, as it lacks the [secret].
  static Uint8List offered(
    Account me,
    Uint8List invitation,
    Uint8List secret,
  ) => Uint8List.fromList([
    ...invitation,
    ...me.lockOnce(me.card.bytes, _cardKey(secret, me.id), utf8.encode(me.id)),
  ]);

  /// The other side. Null when it is not the card behind [id].
  static IdCard? cardIn(
    Account me,
    String id,
    Uint8List offer,
    Uint8List secret,
  ) {
    if (offer.length != offerBytes) return null;
    try {
      final card = IdCard.behind(
        id,
        me.unlockOnce(
          offer.sublist(_pk),
          _cardKey(secret, id),
          utf8.encode(id),
        ),
      );
      return card != null && me.reaches(card) ? card : null;
    } catch (_) {
      return null;
    }
  }

  static Uint8List _cardKey(Uint8List secret, String id) =>
      _keys(_label, secret, utf8.encode('card\n$id'), 1).single;

  /// Starts with what was [offered] by [peer]. Null when it is not the
  /// invitation that [print] is about. [secret] came along with that.
  static Ratchet? answer(
    Account me,
    IdCard peer,
    Uint8List offer, {
    required Uint8List print,
    required Uint8List secret,
  }) {
    if (offer.length != offerBytes) return null;
    final invitation = offer.sublist(0, _pk);
    if (!sameHash(fingerprint(invitation), print)) return null;
    final made = me.kemAnswer(invitation), mine = me.kemPair();
    final k = _start(
      [...made.shared, ...me.between(peer), ...secret],
      me.id,
      peer.id,
      invitation,
      made.answer,
    );
    return Ratchet._(
      me,
      peer.id,
      _State(startOf(made.answer), here: true)
        ..root = k[0]
        ..sendChain = k[1]
        ..sendHead = k[2]
        ..nextSendHead = k[3]
        ..nextReadHead = k[4]
        ..secret = mine.secret
        ..public = mine.public
        ..answer = made.answer
        ..name = me.lockOnce(
          me.card.bytes,
          _nameKey(made.shared, secret, made.answer),
          utf8.encode(peer.id),
        )
        ..opening = true,
    );
  }

  /// The other side: opens the first packet that answers [invitation]. Null
  /// when it is not one, or whoever made it does not know [secret] or does not
  /// have the keys behind their ID. It is in [doubt] from here.
  static ({IdCard card, Ratchet ratchet, Uint8List plain})? accept(
    Account me,
    ({Uint8List public, Uint8List secret}) invitation,
    Uint8List packet, {
    required Uint8List secret,
  }) {
    if (!_shaped(packet) || packet[1] != _first) return null;
    try {
      final answer = packet.sublist(2, 2 + _ct);
      final shared = me.kemOpen(answer, invitation.secret);
      final card = IdCard.of(
        me.unlockOnce(
          packet.sublist(2 + _ct, 2 + _ct + _name),
          _nameKey(shared, secret, answer),
          utf8.encode(me.id),
        ),
      );
      if (card == null || card.id == me.id || !me.reaches(card)) return null;
      final k = _start(
        [...shared, ...me.between(card), ...secret],
        card.id,
        me.id,
        invitation.public,
        answer,
      );
      final r = Ratchet._(
        me,
        card.id,
        _State(startOf(answer))
          ..doubt = true
          ..root = k[0]
          ..readChain = k[1]
          ..readHead = k[2]
          ..nextReadHead = k[3]
          ..nextSendHead = k[4],
      );
      final plain = r.open(packet);
      // The key for the check is not the one their ID stands for.
      if (plain == null || !sameHash(hashOf(r._s.theirKey!), card.xw)) {
        return null;
      }
      return (card: card, ratchet: r, plain: plain);
    } catch (_) {
      return null;
    }
  }

  /// Which start an opening packet belongs to. Null for all others.
  static Uint8List? startIn(Uint8List packet) =>
      _shaped(packet) && packet[1] == _first
      ? startOf(Uint8List.sublistView(packet, 2, 2 + _ct))
      : null;

  static bool _shaped(Uint8List p) {
    if (p.length < 2 || p[0] != version || p[1] > _checking) return false;
    return p.length > overhead + _more(p[1]);
  }

  /// What a kind of packet has that others do not.
  static int _more(int kind) => switch (kind) {
    _first => _name + _pk,
    _checking => _ct,
    _ => 0,
  };

  /// What it began with.
  Uint8List get start => _s.start;

  /// Whether this phone made that.
  bool get startedHere => _s.here;

  /// This phone started, and has no answer yet.
  bool get opening => _s.opening;

  /// They started, and somebody else could still have done it in their name.
  bool get doubt => _s.doubt;

  /// Both of them have proved who they are.
  bool get certain => !opening && !doubt;

  /// Whether the other side is waiting for a first word from here.
  bool get owes => !_s.opening && (_s.sendHead == null || _s.asked);

  /// Since when they wait for a turn from here, with something that they said.
  /// Without one, the same keys go on for as long as only they write.
  int? get heard => _s.heard;
  int? get due => _s.due;
  void schedule(Duration delay) {
    if (_s.heard != null) _s.due ??= _s.heard! + delay.inMilliseconds;
  }

  /// Whether a packet asks this phone to prove who it is.
  static bool isCheck(Uint8List packet) =>
      _shaped(packet) && packet[1] == _checking;

  /// Save before the packet leaves: a key must never be used twice.
  Uint8List close(List<int> plain) {
    // Nobody is told anything before it is certain who they are.
    if (doubt && plain.length > 16) throw StateError('In doubt');
    final s = _s.copy();
    if (s.sendChain == null) _turn(s);
    final counts = ByteData(_counts)
      ..setUint32(0, s.before)
      ..setUint32(4, s.sent);
    final front = Uint8List.fromList([
      version,
      if (s.opening) ...[_first, ...s.answer!, ...s.name!],
      if (!s.opening) s.check == null ? _later : _checking,
      ..._account.lock(
        Uint8List.fromList([
          ...counts.buffer.asUint8List(),
          ...s.public!,
          ...s.opening ? _account.checkKey : s.answer!,
          ...?s.check,
        ]),
        s.sendHead!,
      ),
    ]);
    // One more byte says where the filling starts.
    final body = Uint8List(_room(plain.length, front.length + 16 + _seal))
      ..setAll(0, plain)
      ..[plain.length] = 0x80;
    final key = _message(s.sendChain!);
    s
      ..heard = null
      ..due = null
      ..sendChain = _next(s.sendChain!)
      ..sent = s.sent + 1;
    _s = s;
    return Uint8List.fromList([
      ...front,
      ..._account.lockOnce(body, key, _about(_account.id, _peer, front)),
    ]);
  }

  /// What a message is filled up to, when [around] more goes with it. Nothing
  /// changes when it is too long, as no key was used yet.
  static int _room(int length, int around) => lengths
      .map((n) => n - around)
      .firstWhere(
        (n) => n > length,
        orElse: () => throw ArgumentError('Too long for a packet: $length'),
      );

  /// Whether the header opens, so that this packet is from them. Only for
  /// packets after the first ones.
  bool fits(Uint8List packet) {
    if (!isNameless(packet)) return false;
    final head = Uint8List.sublistView(
      packet,
      2,
      2 + _lockBytes + _counts + _pk + _ct + _more(packet[1]),
    );
    return [
      ?_s.readHead,
      ?_s.nextReadHead,
      for (final (i, k) in _s.late.indexed)
        if (i == 0 || !sameHash(k.head, _s.late[i - 1].head)) k.head,
    ].any((key) => _read(head, key) != null);
  }

  /// Whether a packet says nothing about its sender.
  static bool isNameless(Uint8List packet) =>
      _shaped(packet) && packet[1] != _first;

  /// The message inside, or null. Nothing changes unless all of it is good.
  Uint8List? open(Uint8List packet) {
    if (!_shaped(packet)) return null;
    final first = packet[1] == _first;
    final from = first ? 2 + _ct + _name : 2;
    final to =
        from +
        _lockBytes +
        _counts +
        _pk +
        (first ? _pk : _ct + _more(packet[1]));
    final front = Uint8List.sublistView(packet, 0, to);
    final head = Uint8List.sublistView(packet, from, to);
    final body = Uint8List.sublistView(packet, to);
    try {
      final s = _s.copy();
      final key = _keyFor(s, head, first);
      if (key == null) return null;
      final padded = _account.unlockOnce(
        body,
        key,
        _about(_peer, _account.id, front),
      );
      final end = padded.lastIndexWhere((b) => b != 0);
      if (end < 0 || padded[end] != 0x80) return null;
      // An empty answer needs none itself, or it would go on for ever.
      if (end > 16 && s.sendChain == null) s.heard ??= _now();
      _s = s;
      return Uint8List.fromList(Uint8List.sublistView(padded, 0, end));
    } catch (_) {
      return null;
    }
  }

  Uint8List? _keyFor(_State s, Uint8List head, bool first) {
    // Late ones first: their header keys may be gone from the chains.
    for (final head_ in {for (final k in s.late) base64Encode(k.head)}) {
      final h = _read(head, base64Decode(head_));
      if (h == null) continue;
      final at = s.late.indexWhere(
        (k) => k.n == h.n && base64Encode(k.head) == head_,
      );
      if (at >= 0) return s.late.removeAt(at).key;
      break;
    }
    if (s.readHead case final now?) {
      if (_read(head, now) case final h?) {
        // The very first packet also brings their public keys.
        if (s.theirs == null) {
          s
            ..theirs = h.public
            ..theirKey = h.more;
        }
        return _skipTo(s, h.n);
      }
    }
    // A header under the next key: the conversation has turned.
    final h = first ? null : _read(head, s.nextReadHead!);
    if (h == null || s.secret == null) return null;
    if (s.readChain != null) _skipTo(s, h.before, keepLast: true);
    final check = h.check;
    // The first answer has to come with a check, or it is not from them.
    if (s.opening != (check != null)) return null;
    final shared = _account.kemOpen(h.more, s.secret!);
    final k = _mix(
      s.root,
      shared,
      s.public!,
      h.more,
      check == null
          ? null
          : (
              shared: _account.openCheck(check),
              public: _account.checkKey,
              answer: check,
            ),
    );
    s
      // Only they could turn, so everything before was from them.
      ..doubt = false
      ..check = null
      ..asked = check != null
      ..readHead = s.nextReadHead
      ..root = k[0]
      ..readChain = k[1]
      ..nextReadHead = k[2]
      ..read = 0
      ..theirs = h.public
      // Used once. The next message from here makes a new pair.
      ..secret = null
      ..public = null
      ..answer = null
      ..before = s.sent
      ..sent = 0
      ..sendChain = null
      ..opening = false;
    return _skipTo(s, h.n);
  }

  /// Our turn. Done when there is something to say, so that the new secret is
  /// not lying around until then.
  void _turn(_State s) {
    final made = _account.kemAnswer(s.theirs!), mine = _account.kemPair();
    ({Uint8List shared, Uint8List public, Uint8List answer})? check;
    if (s.doubt) {
      final key = s.theirKey!;
      final (:answer, :shared) = _account.kemAnswer(key);
      check = (shared: shared, public: key, answer: answer);
    }
    final k = _mix(s.root, made.shared, s.theirs!, made.answer, check);
    s
      ..check = check?.answer
      ..theirKey = null
      ..asked = false
      ..sendHead = s.nextSendHead
      ..root = k[0]
      ..sendChain = k[1]
      ..nextSendHead = k[2]
      ..secret = mine.secret
      ..public = mine.public
      ..answer = made.answer;
  }

  /// The key of message [n], keeping the ones before it for late packets. With
  /// [keepLast] it only keeps, up to [n].
  Uint8List? _skipTo(_State s, int n, {bool keepLast = false}) {
    if (n < s.read) return keepLast ? null : throw StateError('Used');
    if (n - s.read > mostSkipped) {
      // The chain before is over anyway. Its late packets are lost, not the chat.
      if (keepLast) return null;
      throw StateError('Too far');
    }
    final now = _now();
    var chain = s.readChain!;
    for (; s.read < n; s.read++) {
      if (n - s.read <= mostKept) {
        s.late.add(_Late(s.readHead!, s.read, _message(chain), now));
      }
      chain = _next(chain);
    }
    if (s.late.length > mostKept) {
      s.late.removeRange(0, s.late.length - mostKept);
    }
    if (keepLast) return null;
    s
      ..readChain = _next(chain)
      ..read = n + 1;
    return _message(chain);
  }

  /// [more] is their answer, or in the first packets their key for the check.
  ({int before, int n, Uint8List public, Uint8List more, Uint8List? check})?
  _read(Uint8List head, Uint8List key) {
    final Uint8List d;
    try {
      d = _account.unlock(head, key);
    } catch (_) {
      return null;
    }
    final counts = ByteData.sublistView(d, 0, _counts);
    const end = _counts + _pk;
    final check = d.length == end + _ct + _ct;
    return (
      before: counts.getUint32(0),
      n: counts.getUint32(4),
      public: d.sublist(_counts, end),
      more: check ? d.sublist(end, end + _ct) : d.sublist(end),
      check: check ? d.sublist(end + _ct) : null,
    );
  }

  // Keys ----------------------------------------------------------------------

  static Uint8List _hmac(List<int> key, List<int> data) =>
      Uint8List.fromList(Hmac(sha256, key).convert(data).bytes);
  static Uint8List _message(Uint8List chain) => _hmac(chain, const [1]);
  static Uint8List _next(Uint8List chain) => _hmac(chain, const [2]);

  /// HKDF with SHA-256.
  static List<Uint8List> _keys(
    List<int> salt,
    List<int> secret,
    List<int> about,
    int count,
  ) {
    final base = _hmac(salt, secret), keys = <Uint8List>[];
    for (var i = 1; i <= count; i++) {
      keys.add(_hmac(base, [...?keys.lastOrNull, ...about, i]));
    }
    return keys;
  }

  /// Only whoever made the invitation can find out who is starting. Neither the
  /// server nor a quantum computer that opens the outer seal one day.
  static Uint8List _nameKey(
    Uint8List shared,
    Uint8List secret,
    Uint8List answer,
  ) => _keys(
    _label,
    [...shared, ...secret],
    [...utf8.encode('name\n'), ...sha256.convert(answer).bytes],
    1,
  ).single;

  /// Both IDs and everything that was sent go in, so the two phones only get
  /// the same keys when they agree on all of it. [shared] is what only the one
  /// with the invitation can work out, then what only the owners of both IDs
  /// can, then the secret from the link.
  static List<Uint8List> _start(
    List<int> shared,
    String starter,
    String inviter,
    Uint8List public,
    Uint8List answer,
  ) => _keys(_label, shared, [
    ...utf8.encode('start\n$starter\n$inviter\n'),
    ...sha256.convert(public).bytes,
    ...sha256.convert(answer).bytes,
  ], 5);

  static List<Uint8List> _mix(
    Uint8List root,
    Uint8List shared,
    Uint8List public,
    Uint8List answer, [
    ({Uint8List shared, Uint8List public, Uint8List answer})? check,
  ]) => _keys(
    root,
    [...shared, ...?check?.shared],
    [
      ...utf8.encode(check == null ? 'turn\n' : 'check\n'),
      ...sha256.convert(public).bytes,
      ...sha256.convert(answer).bytes,
      if (check != null) ...[
        ...sha256.convert(check.public).bytes,
        ...sha256.convert(check.answer).bytes,
      ],
    ],
    3,
  );

  static Uint8List _about(String from, String to, Uint8List front) =>
      Uint8List.fromList([...utf8.encode('$from\n$to\n'), ...front]);

  static int _now() => DateTime.now().millisecondsSinceEpoch;

  Map<String, dynamic> toJson() {
    final now = _now();
    _s.late.removeWhere((k) => (now - k.at).abs() > keepFor.inMilliseconds);
    return _s.toJson();
  }

  factory Ratchet.load(Account me, String peer, Map<String, dynamic> j) =>
      Ratchet._(
        me,
        peer,
        _State.load(j)
          ..late.removeWhere(
            (k) => (_now() - k.at).abs() > keepFor.inMilliseconds,
          ),
      );
}

/// The key of a packet that has not come yet.
class _Late {
  final Uint8List head, key;
  final int n, at;
  const _Late(this.head, this.n, this.key, this.at);
}

class _State {
  final Uint8List start;

  /// Whether this phone made it, and whether it is not certain that they did.
  final bool here;
  var doubt = false;
  late Uint8List root;
  Uint8List? sendChain, sendHead, nextSendHead;
  Uint8List? readChain, readHead, nextReadHead;

  /// Our newest pair, until they have answered it. Then their newest key.
  Uint8List? secret, public, theirs;

  /// Goes with every packet until the conversation turns, as any may be lost.
  Uint8List? answer;

  /// Our card, locked, for the first packets.
  Uint8List? name;

  /// On the side that was started with: their key for the check until it is
  /// used, and what goes with every packet of the first answer.
  Uint8List? theirKey, check;

  /// On the side that started: they wait for an answer to their check.
  var asked = false;
  int? heard, due;
  var sent = 0, before = 0, read = 0;
  var opening = false;
  var late = <_Late>[];

  _State(this.start, {this.here = false});
  _State copy() => _State(start, here: here)
    ..doubt = doubt
    ..root = root
    ..sendChain = sendChain
    ..sendHead = sendHead
    ..nextSendHead = nextSendHead
    ..readChain = readChain
    ..readHead = readHead
    ..nextReadHead = nextReadHead
    ..secret = secret
    ..public = public
    ..theirs = theirs
    ..answer = answer
    ..name = name
    ..theirKey = theirKey
    ..check = check
    ..asked = asked
    ..heard = heard
    ..due = due
    ..sent = sent
    ..before = before
    ..read = read
    ..opening = opening
    ..late = [...late];

  Map<String, dynamic> toJson() => {
    for (final (name, value) in [
      ('root', root),
      ('sc', sendChain),
      ('sh', sendHead),
      ('sn', nextSendHead),
      ('rc', readChain),
      ('rh', readHead),
      ('rn', nextReadHead),
      ('secret', secret),
      ('public', public),
      ('theirs', theirs),
      ('answer', answer),
      if (opening) ('name', name),
      ('start', start),
      ('key', theirKey),
      ('check', check),
    ])
      if (value != null) name: base64Encode(value),
    'counts': [sent, before, read],
    if (here) 'here': true,
    if (doubt) 'doubt': true,
    if (opening) 'opening': true,
    if (asked) 'asked': true,
    'heard': ?heard,
    'due': ?due,
    if (late.isNotEmpty)
      'late': [
        for (final k in late)
          [base64Encode(k.head), k.n, base64Encode(k.key), k.at],
      ],
  };

  factory _State.load(Map<String, dynamic> j) {
    Uint8List? get(String name) =>
        j[name] == null ? null : base64Decode(j[name] as String);
    final [sent as int, before as int, read as int] = j['counts'] as List;
    return _State(get('start')!, here: j['here'] == true)
      ..doubt = j['doubt'] == true
      ..root = get('root')!
      ..sendChain = get('sc')
      ..sendHead = get('sh')
      ..nextSendHead = get('sn')
      ..readChain = get('rc')
      ..readHead = get('rh')
      ..nextReadHead = get('rn')
      ..secret = get('secret')
      ..public = get('public')
      ..theirs = get('theirs')
      ..answer = get('answer')
      ..name = get('name')
      ..theirKey = get('key')
      ..check = get('check')
      ..asked = j['asked'] == true
      ..heard = j['heard'] as int?
      ..due = j['due'] as int?
      ..sent = sent
      ..before = before
      ..read = read
      ..opening = j['opening'] == true
      ..late = [
        for (final k in (j['late'] as List? ?? const []))
          _Late(base64Decode(k[0]), k[1], base64Decode(k[2]), k[3]),
      ];
  }
}
