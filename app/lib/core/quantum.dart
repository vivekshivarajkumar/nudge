import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'crypto.dart';

/// A second lock around every Olm packet, against somebody who records mail
/// now and opens it years later with a quantum computer. Both locks have to be
/// broken. It uses X-Wing (ML-KEM-768 with X25519) from libsodium.
///
/// The phone with the higher ID offers a public key. The other one answers with
/// a shared secret, which travels along with its messages until the first
/// packet that uses it comes back. Each new secret is an "epoch". A new one
/// starts after [renewAfter] packets or [renewEvery], and the one before the
/// last is thrown away.
class QuantumLock {
  final Account account;
  final String peer;
  final bool offers;
  QuantumLock(this.account, this.peer, {required this.offers});

  static var renewAfter = 100;
  static var renewEvery = const Duration(days: 1);

  /// Late packets may still need the last secret, for longer than the server
  /// keeps them.
  static const keepLast = Duration(days: 4);

  static const version = 0x84;
  static const _head = 6; // version, epoch (4), whether an answer follows

  final _keys = <int, _Epoch>{};
  var _used = 0;
  DateTime? _settled; // when both sides had the newest secret
  ({int epoch, Uint8List public, Uint8List secret})? _offer;
  Uint8List? _answer; // until they are known to have it

  int get epoch => _keys.keys.fold(0, (a, b) => a > b ? a : b);
  bool get on => epoch > 0;
  bool get isEmpty => !on && _offer == null && !supported;

  /// Both sides are known to use the newest secret.
  bool get safe => on && _answer == null;

  /// Their app has this lock. It says so inside the ordinary encryption, where
  /// the server cannot take it out.
  var supported = false;

  /// Their public key has to come first. Sending without it would let a server
  /// that holds it back keep the lock off.
  bool get waits => !offers && supported && !on;

  bool get _due =>
      !on ||
      _used >= renewAfter ||
      DateTime.now().difference(_settled!).abs() >= renewEvery;

  /// The public key to send, or null when there is nothing to offer now. The
  /// same one until it is answered.
  ({int epoch, Uint8List public, bool isNew})? offer() {
    if (!offers) return null;
    if (_offer case final o?) {
      return (epoch: o.epoch, public: o.public, isNew: false);
    }
    if (!_due) return null;
    final pair = account.kemPair();
    _offer = (epoch: epoch + 1, public: pair.public, secret: pair.secret);
    return (epoch: epoch + 1, public: pair.public, isNew: true);
  }

  /// Answers an offer. Returns whether they still need to hear from us.
  bool take(int next, Uint8List public) {
    if (offers) return false;
    if (on && next == epoch) return _answer != null;
    if (on ? next != epoch + 1 : next < 1) return false;
    final made = account.kemAnswer(public);
    _start(next, made.shared, public, made.answer);
    _answer = made.answer;
    _settled = null;
    return true;
  }

  void _start(int next, Uint8List shared, Uint8List public, Uint8List answer) {
    Uint8List key(String from, String to) => Uint8List.fromList(
      Hmac(sha256, shared).convert([
        ...utf8.encode('nudge-pq-v1\n$next\n$from\n$to\n'),
        ...sha256.convert(public).bytes,
        ...sha256.convert(answer).bytes,
      ]).bytes,
    );
    _keys
      ..removeWhere((e, _) => e < epoch)
      ..[next] = _Epoch(key(account.id, peer), key(peer, account.id));
    _used = 0;
  }

  Uint8List close(Uint8List packet) {
    if (!on) return packet;
    _used++;
    final n = epoch, answer = _answer;
    return Uint8List.fromList([
      version,
      ..._number(n),
      answer == null ? 0 : 1,
      ...?answer,
      ...account.lock(packet, _keys[n]!.send),
    ]);
  }

  /// The Olm packet inside, or null. Nothing may be saved until that packet has
  /// proven good as well.
  Uint8List? open(Uint8List data) {
    if (data.length < _head) return null;
    final n = readNumber(data, 1);
    var at = _head;
    if (data[5] == 1) {
      at += Account.kemAnswerBytes;
      if (data.length < at) return null;
      final o = _offer;
      if (o != null && o.epoch == n) {
        final answer = Uint8List.sublistView(data, _head, at);
        _start(n, account.kemOpen(answer, o.secret), o.public, answer);
        _offer = null;
        _settled = DateTime.now();
      }
    }
    final key = _keys[n];
    if (key == null) return null;
    final packet = account.unlock(Uint8List.sublistView(data, at), key.receive);
    _used++;
    if (n == epoch && _answer != null) {
      _answer = null;
      _settled = DateTime.now();
    }
    return packet;
  }

  static List<int> _number(int n) =>
      [n >> 24, n >> 16, n >> 8, n].map((b) => b & 0xff).toList();
  static int readNumber(Uint8List d, int at) =>
      ByteData.sublistView(d).getUint32(at);

  Map<String, dynamic> toJson() {
    if (_settled case final at? when DateTime.now().difference(at) > keepLast) {
      _keys.removeWhere((e, _) => e < epoch);
    }
    return {
      'used': _used,
      if (supported) 'new': true,
      if (_settled != null) 'at': _settled!.millisecondsSinceEpoch,
      if (_answer != null) 'answer': base64Encode(_answer!),
      if (_offer case final o?)
        'offer': [o.epoch, base64Encode(o.public), base64Encode(o.secret)],
      'keys': {
        for (final MapEntry(:key, :value) in _keys.entries)
          '$key': [base64Encode(value.send), base64Encode(value.receive)],
      },
    };
  }

  void load(Map<String, dynamic> j) {
    _used = j['used'];
    supported = j['new'] == true;
    if (j['at'] case final int at) {
      _settled = DateTime.fromMillisecondsSinceEpoch(at);
    }
    if (j['answer'] case final String a) _answer = base64Decode(a);
    if (j['offer'] case [final int e, final String p, final String s]) {
      _offer = (epoch: e, public: base64Decode(p), secret: base64Decode(s));
    }
    for (final MapEntry(:key, :value) in (j['keys'] as Map).entries) {
      _keys[int.parse(key)] = _Epoch(
        base64Decode(value[0]),
        base64Decode(value[1]),
      );
    }
  }
}

class _Epoch {
  final Uint8List send, receive;
  const _Epoch(this.send, this.receive);
}

/// Travels before and beside the Olm session, signed and sealed like all mail:
/// the sender's door key, or a public key for [QuantumLock]. Apps from before
/// this do not know the first byte and drop it.
class Hello {
  static const version = 0x83;
  static const _ask = 1, _door = 2, _key = 4, _askKey = 8;

  /// They have no key to this door that works, and would like one.
  final bool asks;

  /// They wait for a public key from here.
  final bool asksKey;
  final ({int turn, Uint8List door})? door;
  final ({int epoch, Uint8List public})? key;
  const Hello({this.asks = false, this.asksKey = false, this.door, this.key});

  Uint8List encode() => Uint8List.fromList([
    version,
    (asks ? _ask : 0) |
        (asksKey ? _askKey : 0) |
        (door != null ? _door : 0) |
        (key != null ? _key : 0),
    if (door case final d?) ...[...QuantumLock._number(d.turn), ...d.door],
    if (key case final k?) ...[...QuantumLock._number(k.epoch), ...k.public],
  ]);

  static Hello? decode(Uint8List d) {
    if (d.length < 2 || d.first != version || d[1] > 15) return null;
    final has = d[1];
    var at = 2;
    Uint8List? take(int n) =>
        d.length < at + n ? null : Uint8List.fromList(d.sublist(at, at += n));
    ({int turn, Uint8List door})? door;
    ({int epoch, Uint8List public})? key;
    if (has & _door != 0) {
      final n = take(4), v = take(16);
      if (n == null || v == null) return null;
      door = (turn: QuantumLock.readNumber(n, 0), door: v);
    }
    if (has & _key != 0) {
      final n = take(4), v = take(Account.kemPublicBytes);
      if (n == null || v == null) return null;
      key = (epoch: QuantumLock.readNumber(n, 0), public: v);
    }
    if (at != d.length) return null;
    return Hello(
      asks: has & _ask != 0,
      asksKey: has & _askKey != 0,
      door: door,
      key: key,
    );
  }
}
