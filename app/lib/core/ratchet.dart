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
/// mailbox. The other one has its [fingerprint], from a link or from an admin,
/// and starts with [Ratchet.answer]. A secret that came the same way goes into
/// the first keys, and so do both IDs. Nothing is signed, so nobody can prove
/// to others who wrote what.
///
/// In a group everybody has the secret, and only a classical key says who is
/// starting. So the first answer is also locked with the public key that the
/// list has for them ([check]). Once they turn, it was them, also if somebody
/// had a quantum computer.
///
/// See docs/ratchet.md.
class Ratchet {
  final Account _account;
  final String _peer;

  /// The ID of this phone that it belongs to.
  String get mine => _account.id;
  _State _s;
  Ratchet._(this._account, this._peer, this._s);

  static const version = 2;
  static const _first = 1, _later = 0, _checking = 2;
  static const _pk = Account.kemPublicBytes, _ct = Account.kemAnswerBytes;

  /// The header, locked: a nonce, two numbers, a public key, an answer, a tag.
  /// The first packets carry the answer in front instead, because it is needed
  /// to open the header, and the ID of whoever is starting, locked as well.
  static const _counts = 8, _lockBytes = 40, _id = 32 + 16;
  static const overhead = 2 + _lockBytes + _counts + _pk + _ct + 16;

  /// The first answer in a group has one more [_ct] in its header, and the
  /// [startOf] a start of its own that was given up.
  static const checkBytes = _ct + 32;

  /// How long the secret is that goes into the first keys.
  static const secretBytes = 16;

  /// How long a packet is on its way, with the seal around it. Nearly all of
  /// them fit the first. The last holds a piece of a file.
  static const lengths = [4096, 8192, 16384, 45056];
  static const _seal = 48;

  /// 2.0.0 throws away what is not filled up to a multiple of 160. This is for
  /// friends who may still have it, until [together].
  static const _rooms200 = [1600, 4800, 14400, 41600];

  /// From here on everybody is taken to have a newer one.
  static DateTime together = DateTime.utc(2027, 1, 12);

  /// From here on every start in a group is checked. Before that, only those
  /// from phones that say they can answer: 2.1.1 cannot.
  static DateTime checked = DateTime.utc(2027, 2, 1);

  /// Whether the friend has shown that they can read [lengths].
  bool get knowsLengths => _s.lengths;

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
  static Uint8List fingerprint(Uint8List invitation) =>
      Uint8List.fromList(sha256.convert(invitation).bytes);

  /// What one start is known by.
  static Uint8List startOf(Uint8List answer) =>
      Uint8List.fromList(sha256.convert(answer).bytes);

  /// Starts with somebody's [invitation]. Null when it is not the one that
  /// [print] is about. [secret] came along with that.
  static Ratchet? answer(
    Account me,
    String peer,
    Uint8List invitation, {
    required Uint8List print,
    required Uint8List secret,
  }) {
    if (invitation.length != _pk || !_same(fingerprint(invitation), print)) {
      return null;
    }
    final made = me.kemAnswer(invitation), mine = me.kemPair();
    final k = _start(
      [...made.shared, ...me.between(peer), ...secret],
      me.id,
      peer,
      invitation,
      made.answer,
    );
    return Ratchet._(
      me,
      peer,
      _State()
        ..root = k[0]
        ..sendChain = k[1]
        ..sendHead = k[2]
        ..nextSendHead = k[3]
        ..nextReadHead = k[4]
        ..secret = mine.secret
        ..public = mine.public
        ..answer = made.answer
        ..name = me.lockOnce(
          keyFromId(me.id)!,
          _nameKey(made.shared, secret, made.answer),
          utf8.encode(peer),
        )
        ..opening = true,
    );
  }

  /// The other side: opens the first packet that answers [invitation]. Null
  /// when it is not one, or whoever made it does not know [secret] or does not
  /// have the key behind their ID.
  ///
  /// [among] members of a group it is not certain yet that it was [peer], see
  /// [doubt].
  static ({String peer, Ratchet ratchet, Uint8List plain})? accept(
    Account me,
    ({Uint8List public, Uint8List secret}) invitation,
    Uint8List packet, {
    required Uint8List secret,
    bool among = false,
  }) {
    if (!_shaped(packet) || packet[1] != _first) return null;
    try {
      final answer = packet.sublist(2, 2 + _ct);
      final shared = me.kemOpen(answer, invitation.secret);
      final peer = encodeId(
        me.unlockOnce(
          packet.sublist(2 + _ct, 2 + _ct + _id),
          _nameKey(shared, secret, answer),
          utf8.encode(me.id),
        ),
      );
      if (peer == me.id) return null;
      final k = _start(
        [...shared, ...me.between(peer), ...secret],
        peer,
        me.id,
        invitation.public,
        answer,
      );
      final r = Ratchet._(
        me,
        peer,
        _State()
          ..root = k[0]
          ..readChain = k[1]
          ..readHead = k[2]
          ..nextReadHead = k[3]
          ..nextSendHead = k[4],
      );
      final plain = r.open(packet);
      if (plain == null) return null;
      if (among && (r._s.able || !DateTime.now().isBefore(checked))) {
        r._s.start = startOf(answer);
      }
      return (peer: peer, ratchet: r, plain: plain);
    } catch (_) {
      return null;
    }
  }

  static bool _shaped(Uint8List p) {
    if (p.length < 2 || p[0] != version || p[1] > _checking) return false;
    return p.length > overhead + _more(p[1]);
  }

  /// What a kind of packet has that others do not.
  static int _more(int kind) => switch (kind) {
    _first => _id,
    _checking => checkBytes,
    _ => 0,
  };

  /// Whether the other side is not known to have answered yet.
  bool get opening => _s.opening;

  /// Whether the other side is waiting for a first word from here.
  bool get owes => !_s.opening && (_s.sendHead == null || _s.asked);

  /// The start that this came from, as long as somebody else could have made
  /// it in the name of the other side.
  Uint8List? get doubt => _s.start;

  /// What is sent carries the check, or is about to.
  bool get checking => _s.start != null || _s.check != null;

  /// Nothing can be sent before [check].
  bool get wantsKey => _s.start != null && _s.sendHead == null && !_s.ready;

  /// With the public key that the list has for them. False when it is another.
  bool check(Uint8List key, Uint8List print) {
    if (key.length != _pk || !_same(fingerprint(key), print)) return false;
    _s = _s.copy()..theirKey = key;
    return true;
  }

  /// What this phone started, as long as nobody has answered.
  Uint8List? get started => _s.opening ? startOf(_s.answer!) : null;

  /// Something else that this phone had started, given up for this one. They
  /// have to know that it was from here.
  set gaveUp(Uint8List? start) => _s.was = start;

  /// What the other side gave up for this one.
  Uint8List? get theirOther => _s.other;

  /// Save before the packet leaves: a key must never be used twice.
  Uint8List close(List<int> plain) {
    final s = _s.copy();
    if (s.sendChain == null) _turn(s);
    final counts = ByteData(_counts)
      // There is no chain before the first one, so 1 has a meaning of its own:
      // this phone can answer a check.
      ..setUint32(0, s.opening ? 1 : s.before)
      ..setUint32(4, s.sent);
    final front = Uint8List.fromList([
      version,
      if (s.opening) ...[_first, ...s.answer!, ...s.name!],
      if (!s.opening) s.check == null ? _later : _checking,
      ..._account.lock(
        Uint8List.fromList([
          ...counts.buffer.asUint8List(),
          ...s.public!,
          if (!s.opening) ...s.answer!,
          if (s.check case final check?) ...[
            ...check,
            ...s.was ?? Uint8List(32),
          ],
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
      ..sendChain = _next(s.sendChain!)
      ..sent = s.sent + 1;
    _s = s;
    return Uint8List.fromList([
      ...front,
      ..._account.lockOnce(body, key, _about(_account.id, _peer, front)),
    ]);
  }

  /// What a message is filled up to, when [around] more goes with it.
  int _room(int length, int around) {
    final rooms =
        _s.lengths || _s.start != null || !DateTime.now().isBefore(together)
        ? [for (final n in lengths) n - around]
        : _rooms200;
    return rooms.firstWhere(
      (n) => n > length,
      // Nothing is this long, and the server would not take it.
      orElse: () => (length ~/ 160 + 1) * 160,
    );
  }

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
        if (i == 0 || !_same(k.head, _s.late[i - 1].head)) k.head,
    ].any((key) => _read(head, key) != null);
  }

  /// Whether a packet says nothing about its sender.
  static bool isNameless(Uint8List packet) =>
      _shaped(packet) && packet[1] != _first;

  static bool _same(Uint8List a, Uint8List b) {
    if (a.length != 32 || b.length != 32) return false;
    var other = 0;
    for (var i = 0; i < 32; i++) {
      other |= a[i] ^ b[i];
    }
    return other == 0;
  }

  /// The message inside, or null. Nothing changes unless all of it is good.
  /// [mine] is what this phone has on the list, to answer a [check].
  Uint8List? open(
    Uint8List packet, {
    ({Uint8List public, Uint8List secret})? mine,
  }) {
    if (!_shaped(packet)) return null;
    final first = packet[1] == _first;
    final from = first ? 2 + _id + _ct : 2;
    final to = first
        ? from + _lockBytes + _counts + _pk
        : from + _lockBytes + _counts + _pk + _ct + _more(packet[1]);
    final front = Uint8List.sublistView(packet, 0, to);
    final head = Uint8List.sublistView(packet, from, to);
    final body = Uint8List.sublistView(packet, to);
    try {
      final s = _s.copy();
      final key = _keyFor(s, head, first, mine);
      if (key == null) return null;
      final padded = _account.unlockOnce(
        body,
        key,
        _about(_peer, _account.id, front),
      );
      final end = padded.lastIndexWhere((b) => b != 0);
      if (end < 0 || padded[end] != 0x80) return null;
      // 2.0.0 never fills up more than it has to.
      if (padded.length != (end ~/ 160 + 1) * 160) s.lengths = true;
      _s = s;
      return Uint8List.fromList(Uint8List.sublistView(padded, 0, end));
    } catch (_) {
      return null;
    }
  }

  Uint8List? _keyFor(
    _State s,
    Uint8List head,
    bool first,
    ({Uint8List public, Uint8List secret})? mine,
  ) {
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
        // The very first packet also brings their public key.
        s.theirs ??= h.public;
        if (first && h.before == 1) s.able = true;
        return _skipTo(s, h.n);
      }
    }
    // A header under the next key: the conversation has turned.
    final h = first ? null : _read(head, s.nextReadHead!);
    if (h == null || s.secret == null) return null;
    if (s.readChain != null) _skipTo(s, h.before, keepLast: true);
    final check = h.check;
    if (check != null && mine == null) return null;
    final shared = _account.kemOpen(h.answer!, s.secret!);
    final k = _mix(
      s.root,
      shared,
      s.public!,
      h.answer!,
      check == null
          ? null
          : (
              shared: _account.kemOpen(check, mine!.secret),
              public: mine.public,
              answer: check,
            ),
    );
    s
      // Only they could turn, so everything before was from them.
      ..start = null
      ..check = null
      ..was = null
      ..asked = check != null
      ..other = h.other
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
    if (s.start != null) {
      final key = s.theirKey ?? (throw StateError('Not checked'));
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

  ({
    int before,
    int n,
    Uint8List public,
    Uint8List? answer,
    Uint8List? check,
    Uint8List? other,
  })?
  _read(Uint8List head, Uint8List key) {
    final Uint8List d;
    try {
      d = _account.unlock(head, key);
    } catch (_) {
      return null;
    }
    final counts = ByteData.sublistView(d, 0, _counts);
    const end = _counts + _pk, more = end + _ct, last = more + _ct;
    final other = d.length > last ? d.sublist(last) : null;
    return (
      before: counts.getUint32(0),
      n: counts.getUint32(4),
      public: d.sublist(_counts, end),
      answer: d.length == end ? null : d.sublist(end, more),
      check: d.length > more ? d.sublist(more, last) : null,
      other: other?.any((b) => b != 0) == true ? other : null,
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
    utf8.encode('nudge-ratchet-v2'),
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
  ) => _keys(utf8.encode('nudge-ratchet-v2'), shared, [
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
      Ratchet._(me, peer, _State.load(j));
}

/// The key of a packet that has not come yet.
class _Late {
  final Uint8List head, key;
  final int n, at;
  const _Late(this.head, this.n, this.key, this.at);
}

class _State {
  late Uint8List root;
  Uint8List? sendChain, sendHead, nextSendHead;
  Uint8List? readChain, readHead, nextReadHead;

  /// Our newest pair, until they have answered it. Then their newest key.
  Uint8List? secret, public, theirs;

  /// Goes with every packet until the conversation turns, as any may be lost.
  Uint8List? answer;

  /// Our ID, locked, for the first packets.
  Uint8List? name;

  /// For the check in a group. On the side that was started with: the start in
  /// question until it is certain, their public key from the list until it is
  /// used, what goes with every packet of the first answer, and what this phone
  /// had started itself.
  Uint8List? start, theirKey, check, was;

  /// On the side that started: what the other one had started, and whether
  /// they wait for an answer to their check.
  Uint8List? other;
  var asked = false;

  /// Whether they can answer a check. Only known while accepting.
  var able = false;
  bool get ready => theirKey != null;
  var sent = 0, before = 0, read = 0;
  var opening = false, lengths = false;
  var late = <_Late>[];

  _State();
  _State copy() => _State()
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
    ..start = start
    ..theirKey = theirKey
    ..check = check
    ..was = was
    ..other = other
    ..asked = asked
    ..able = able
    ..sent = sent
    ..before = before
    ..read = read
    ..opening = opening
    ..lengths = lengths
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
      ('was', was),
      ('other', other),
    ])
      if (value != null) name: base64Encode(value),
    'counts': [sent, before, read],
    if (opening) 'opening': true,
    if (asked) 'asked': true,
    if (lengths) 'lengths': true,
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
    return _State()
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
      ..start = get('start')
      ..theirKey = get('key')
      ..check = get('check')
      ..was = get('was')
      ..other = get('other')
      ..asked = j['asked'] == true
      ..sent = sent
      ..before = before
      ..read = read
      ..opening = j['opening'] == true
      ..lengths = j['lengths'] == true
      ..late = [
        for (final k in (j['late'] as List? ?? const []))
          _Late(base64Decode(k[0]), k[1], base64Decode(k[2]), k[3]),
      ];
  }
}
