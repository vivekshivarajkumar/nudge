import 'files.dart';
import 'olm.dart';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:crypto/crypto.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:xml/xml.dart';

import 'chat_server.dart';
import 'crypto.dart';
import 'doors.dart';
import 'identity.dart' show newFriend;
import 'models.dart';
import 'quantum.dart';
import 'transport.dart';

/// A small XMPP-over-WebSocket client (RFC 7395) for this app's own server.
class XmppTransport extends ChatTransport {
  static const _framing = 'urn:ietf:params:xml:ns:xmpp-framing';
  static const _sasl = 'urn:ietf:params:xml:ns:xmpp-sasl';
  static const _bind = 'urn:ietf:params:xml:ns:xmpp-bind';
  static const _e2e = 'urn:nudge:e2e:1';

  final Account account;
  final Uri server;
  final String domain;
  final SharedPreferences prefs;
  XmppTransport(this.account, this.server, this.domain, this.prefs);

  factory XmppTransport.to(
    ChatServer s,
    Account account,
    SharedPreferences prefs,
  ) => XmppTransport(account, s.socket, s.domain, prefs);

  WebSocket? _socket;
  Timer? _retry, _pace;
  var _step = _Step.open;
  var _fails = 0;
  var _connecting = false, _closed = false;
  final _out = <String, String>{}; // message id -> stanza, in order

  /// Written, but the server has not answered yet.
  final _unsure = <String, Timer>{};
  static var patience = const Duration(seconds: 10);

  void _sure(String id) {
    final peer = _signed.remove(id);
    _unsure.remove(id)?.cancel();
    if (peer != null) _signal(peer);
  }

  // Mail that does not say who wrote it --------------------------------------

  late final doors = Doors(account, prefs);
  late final _box = Letterbox(server);

  /// Whether this server takes unsigned mail. It says so at sign-in.
  var _unsigned = false;

  /// On the signed-in connection and not answered yet: message id -> friend.
  final _signed = <String, String>{};

  /// Waiting for a friend's door, in order. One at a time for each friend.
  final _lanes = <String, List<_Letter>>{};

  /// Hellos sent since signing in, and the ones that carry this door's key.
  final _said = <String>{};
  final _telling = <String, (String, int)>{};

  /// How long to wait for a new key after an old one was refused. It is often
  /// on its way already.
  static var grace = const Duration(seconds: 4);

  @override
  String get door => doors.invite;

  @override
  void learnDoor(String peer, String door) => doors.learn(peer, door);

  @override
  Future<void> changeDoor() async {
    await doors.change();
    if (!_closed && online.value) _registerDoor();
  }

  void _registerDoor() {
    if (!_unsigned) return;
    _write(
      '<door xmlns="$_e2e" friends="${Doors.hash(doors.mine)}" '
      'invites="${Doors.hash(doors.invite)}"/>',
    );
  }

  /// Greetings that nobody waits for are spread out. All at once they would
  /// show the server a list of friends.
  static var spread = const Duration(seconds: 20);

  @override
  void tellDoor(Iterable<String> friends) {
    final s = _socket;
    if (s == null || !online.value) return;
    for (final peer in friends) {
      final news = doors.theirs(peer) != null && !doors.told(peer);
      if (!news && (lock(peer) == SecondLock.on || !doors.shouldGreet(peer))) {
        continue;
      }
      final wait = spread * Random.secure().nextDouble();
      Timer(wait, () {
        _serial(s, () async {
          if (!isFriend(peer)) return;
          await doors.setGreeted(peer);
          await _greet(s, peer, OlmChannel(account, peer, prefs));
        });
      });
    }
  }

  @override
  SecondLock lock(String peer) {
    final q = OlmChannel(account, peer, prefs).quantum;
    return q.safe
        ? SecondLock.on
        : q.supported || q.on
        ? SecondLock.waiting
        : SecondLock.off;
  }

  /// Written into messages until the second lock is on.
  static const _speaksLock = '{"lk":1,';

  /// Sessions of people without a chat: the oldest go when there are many.
  static const _mostStrangers = 200;
  Future<void> _stranger(String slot) async {
    final all = prefs.getStringList('strangers') ?? [];
    if (all.contains(slot)) return;
    all.add(slot);
    while (all.length > _mostStrangers) {
      final old = all.removeAt(0);
      if (!_met.contains(old)) await prefs.remove(old);
    }
    await prefs.setStringList('strangers', all);
  }

  /// Strangers' sessions that now belong to a chat, and so are kept.
  Future<void> _meet(String slot) async {
    if (!_met.add(slot)) return;
    final all = prefs.getStringList('strangers');
    if (all != null && all.remove(slot)) {
      await prefs.setStringList('strangers', all);
    }
  }

  final _met = <String>{};

  /// Gives a friend the key to this door, and anybody we talk to a public key
  /// for the second lock.
  Future<void> _greet(WebSocket s, String peer, OlmChannel channel) async {
    if (isFriend(peer)) {
      final ask = doors.shouldAsk(peer);
      if (ask || !doors.told(peer)) {
        final turn = doors.turn;
        final hello = Hello(
          asks: ask,
          door: (turn: turn, door: Doors.bytes(doors.mine)),
        );
        if (ask) await doors.setAsked(peer);
        if (s != _socket || _closed) return;
        final id = _setupId(peer, hello.encode());
        if (_said.add(id)) {
          _telling[id] = (peer, turn);
          _control(peer, hello.encode());
        }
      }
    }
    final offer = channel.quantum.offer();
    if (offer == null) return;
    if (offer.isNew) await channel.save();
    if (s != _socket || _closed) return;
    final hello = Hello(key: (epoch: offer.epoch, public: offer.public))
        .encode();
    if (_said.add(_setupId(peer, hello))) _control(peer, hello);
  }

  Future<void> _hello(WebSocket s, String peer, Hello hello) async {
    if (hello.door case final d?) {
      await doors.learn(
        peer,
        Doors.text(d.door),
        turn: d.turn,
        kept: isKnown(peer),
      );
    }
    final channel = OlmChannel(account, peer, prefs);
    if (!channel.quantum.supported && isKnown(peer)) {
      channel.quantum.supported = true;
      await channel.save();
      if (s != _socket || _closed) return;
    }
    final waited = channel.quantum.waits;
    if (hello.key case final k?) {
      var answer = false;
      try {
        answer = channel.quantum.take(k.epoch, k.public);
      } on Exception {
        return; // not a key
      }
      if (answer) {
        final frame = channel.ready && isFriend(peer)
            ? channel.encrypt('')
            : null;
        await channel.save();
        if (s != _socket || _closed) return;
        if (frame != null) _control(peer, frame);
        if (waited) retryPeer(peer);
        onSetupChanged();
      }
    }
    if (isFriend(peer) && (hello.asksKey || hello.asks)) {
      _said.clear();
      if (hello.asks) await doors.setTold(peer, -1);
      if (s == _socket && !_closed) await _greet(s, peer, channel);
    }
  }

  bool _canSlip(String peer) =>
      _unsigned &&
      doors.theirs(peer) != null &&
      // What is under way on the other connection has to arrive first.
      !_signed.containsValue(peer);

  Future<void> _carry(WebSocket s, String peer, List<_Letter> lane) async {
    bool over() => s != _socket || _closed;
    var tries = 0;
    while (lane.isNotEmpty) {
      final door = doors.theirs(peer);
      if (door == null || !_unsigned) break;
      final letter = lane.first;
      final code = await _box.post(
        peer,
        door,
        letter.wire,
        letter.sealed,
        patience: patience * (1 + letter.sealed.length / 12000),
      );
      if (over()) return;
      if (code == 204) {
        tries = 0;
        lane.removeAt(0);
        _kept(letter.id);
      } else if (code == 403) {
        for (var left = 20; left > 0 && doors.theirs(peer) == door; left--) {
          await Future.delayed(grace ~/ 20);
          if (over()) return;
        }
        await doors.refused(peer, door);
        if (over()) return;
      } else if (code == 404 || code == 405) {
        _unsigned = false; // a proxy in between does not know the address
      } else if (code == 400 || code == 413) {
        // Never signed instead: this one can only be tried again later.
        lane.removeAt(0);
      } else {
        await Future.delayed(
          Duration(milliseconds: min(30000, 1000 << min(tries++, 5))),
        );
        if (over()) return;
      }
    }
    _lanes.remove(peer);
    // No key that works. Being delivered matters more, so sign in for these,
    // and ask for the new key.
    if (lane.isEmpty) return _signal(peer);
    for (final letter in lane) {
      _sendSigned(peer, letter);
    }
    _serial(s, () => _greet(s, peer, OlmChannel(account, peer, prefs)));
  }

  bool _busy(String peer) =>
      _lanes[peer] != null || _signed.containsValue(peer);

  /// Typing and presence that wait until the messages before them are out.
  final _signals = <String, List<(String, List<int>, DateTime)>>{};
  void _signal(String peer) {
    final s = _socket;
    if (s == null || _busy(peer)) return;
    final waiting = _signals.remove(peer);
    if (waiting == null) return;
    for (final (id, plain, at) in waiting) {
      if (DateTime.now().difference(at) > const Duration(seconds: 8)) continue;
      _serial(s, () => _sendSecure(s, peer, id, plain, true));
    }
  }

  /// The server has it.
  void _kept(String id) {
    if (_telling.remove(id) case (final peer, final turn)) {
      doors.setTold(peer, turn);
    } else if (!id.startsWith('setup.')) {
      onStored(id);
    }
  }

  /// Friends whose mailbox had no room, and how often in a row.
  final _full = <String, int>{};
  final _again = <String, Timer>{};

  /// Tries again, less and less often. Hanging up instead would let one full
  /// mailbox keep this phone from everybody else.
  void _noRoom(WebSocket s, String peer) {
    if (_again.containsKey(peer)) return;
    final n = _full.update(peer, (n) => n + 1, ifAbsent: () => 0);
    _again[peer] = Timer(Duration(minutes: min(60, 1 << min(n, 6))), () {
      _again.remove(peer);
      if (_closed || s != _socket) return;
      // The setup may be what was refused, so it is said again as well.
      _setup.remove(peer)?.cancel();
      _said.clear();
      retryPeer(peer);
    });
  }

  void _forgetUnsure() {
    for (final t in _unsure.values) {
      t.cancel();
    }
    _unsure.clear();
  }

  var _work = Future<void>.value();
  @override
  bool settingUp(String peer) => _setup.containsKey(peer);
  final _setup = <String, Timer>{};
  final _tries = <String, int>{};
  final _wireIds = <String, String>{};

  void _clearSetup() {
    for (final t in _setup.values) {
      t.cancel();
    }
    _setup.clear();
    _tries.clear();
    for (final t in _again.values) {
      t.cancel();
    }
    _again.clear();
    _wireIds.clear();
    _signed.clear();
    _signals.clear();
    _lanes.clear();
    _said.clear();
    _telling.clear();
  }

  void _serial(WebSocket s, Future<void> Function() job) {
    _work = _work
        .then((_) async {
          if (!_closed && s == _socket) await job();
        })
        .catchError((Object _) {
          debugPrint('Secure delivery interrupted');
          s.close();
        });
  }

  @override
  void start() => _connect();

  @override
  void wake() {
    if (_socket != null || _connecting) return;
    _fails = 0;
    _connect();
  }

  Future<void> _connect() async {
    if (_closed || _connecting || _socket != null) return;
    _retry?.cancel();
    _connecting = true;
    try {
      final s = await WebSocket.connect(
        server.toString(),
        protocols: ['xmpp'],
        // Finds this phone's mailbox. Signing in still proves who it is.
        headers: {'x-nudge-id': account.id},
        compression: CompressionOptions.compressionOff,
      ).timeout(const Duration(seconds: 10));
      if (_closed) return unawaited(s.close());
      s.pingInterval = const Duration(seconds: 20);
      _socket = s;
      _step = _Step.open;
      s.listen(
        (data) => _receive(s, data),
        onError: (_) {},
        onDone: () => _lost(s),
      );
      _open();
    } catch (_) {
      _later();
    } finally {
      _connecting = false;
    }
  }

  void _lost(WebSocket s) {
    if (_socket != s) return;
    _socket = null;
    _pace?.cancel();
    _pace = null;
    _out.clear(); // unsent messages are kept by the Store
    _forgetUnsure();
    _clearSetup();
    if (_closed) return;
    online.value = false;
    _later();
  }

  void _later() {
    if (_closed) return;
    final wait = min(30000, 1000 << min(_fails++, 5));
    _retry?.cancel();
    _retry = Timer(
      Duration(milliseconds: wait ~/ 2 + Random().nextInt(wait)),
      _connect,
    );
  }

  void _drop() => _socket?.close();
  void _write(String xml) => _socket?.add(xml);
  void _open() =>
      _write('<open xmlns="$_framing" to="$domain" version="1.0"/>');

  void _receive(WebSocket s, dynamic data) {
    if (s != _socket) return;
    if (data is! String || data.contains(RegExp('<[!?]'))) return _drop();
    final XmlElement x;
    try {
      x = XmlDocument.parse(data).rootElement;
    } on XmlException {
      return _drop();
    }
    final name = x.name.local;
    if (name == 'error' || name == 'failure' || name == 'close') return _drop();
    switch (_step) {
      case _Step.open || _Step.reopen:
        if (name != 'features') return;
        if (_step == _Step.open) {
          _step = _Step.auth;
          _write(
            '<auth xmlns="$_sasl" mechanism="X-ED25519-CHALLENGE">'
            '${base64Encode(ascii.encode(account.id))}</auth>',
          );
        } else {
          _step = _Step.bind;
          _unsigned = x.getElement('unsigned', namespaceUri: _e2e) != null;
          _write(
            '<iq xmlns="jabber:client" type="set" id="bind">'
            '<bind xmlns="$_bind"/></iq>',
          );
        }
      case _Step.auth:
        if (name == 'challenge') {
          final Uint8List nonce;
          try {
            nonce = base64Decode(x.innerText);
          } on FormatException {
            return _drop();
          }
          if (nonce.length != 32) return _drop();
          _write(
            '<response xmlns="$_sasl">'
            '${base64Encode(account.signIn(domain, nonce))}</response>',
          );
        } else if (name == 'success') {
          _step = _Step.reopen;
          _open();
        }
      case _Step.bind:
        if (name != 'iq' || x.getAttribute('type') != 'result') return _drop();
        _step = _Step.ready;
        _fails = 0;
        _registerDoor();
        online.value = true;
        onReady();
      case _Step.ready:
        if (name == 'stored' || name == 'refused') {
          final wire = x.getAttribute('id');
          final id = _wireIds.remove(wire);
          if (id != null) {
            final peer = _signed[id];
            _sure(id);
            if (name == 'stored') {
              _full.remove(peer);
              _kept(id);
            } else if (peer != null) {
              _noRoom(s, peer);
            }
          }
        } else if (name == 'message') {
          _serial(s, () => _message(s, x));
        }
    }
  }

  Future<void> _message(WebSocket s, XmlElement x) async {
    final payload = x.getElement('payload', namespaceUri: _e2e);
    final seq = int.tryParse(payload?.getAttribute('seq') ?? '');
    if (payload == null) return;
    final hour = int.tryParse(payload.getAttribute('hour') ?? '');
    Uint8List? cipher;
    try {
      cipher = base64Decode(payload.innerText);
    } on FormatException {
      cipher = null;
    }
    final opened = cipher == null ? null : account.decrypt(cipher);
    if (opened != null &&
        opened.from != account.id &&
        !isBlocked(opened.from)) {
      final peer = opened.from;
      final hello = seq == null ? null : Hello.decode(opened.plain);
      if (hello != null) await _hello(s, peer, hello);
      if (seq != null && opened.plain.firstOrNull == _knock) {
        await _knocked(peer, Uint8List.sublistView(opened.plain, 1), hour);
      }
      if (s != _socket || _closed) return;
      final channel = OlmChannel(account, peer, prefs);
      if (hello != null && !isKnown(peer) && prefs.containsKey(channel.slot)) {
        await _stranger(channel.slot);
      }
      final wasSafe = channel.quantum.safe;
      final result = channel.receive(opened.plain, live: seq == null);
      if (result != null) {
        final text = result.text;
        if (!channel.quantum.on && (text?.startsWith(_speaksLock) ?? false)) {
          channel.quantum.supported = true;
        }
        if (text != null && text.isNotEmpty) {
          await _deliver(peer, utf8.encode(text), seq == null, hour);
        }
        if (_closed) return;
        await channel.save();
        await (isKnown(peer) ? _meet(channel.slot) : _stranger(channel.slot));
        if (s != _socket || _closed) return;
        if (channel.quantum.safe != wasSafe) onSetupChanged();
        // An answer would tell a stranger that this phone is on. What it would
        // have said is saved, and goes out when they are accepted.
        if (!isFriend(peer)) {
          if (result.reply != null && !isKnown(peer)) await _knocked(peer);
          if (seq != null && s == _socket) _confirm(seq);
          return;
        }
        // The public key goes first, so that even the first message is locked.
        await _greet(s, peer, channel);
        if (s != _socket || _closed) return;
        if (result.reply case final reply?) _control(peer, reply);
        if (channel.ready && _setup.containsKey(peer)) {
          _setup.remove(peer)!.cancel();
          retryPeer(peer);
          onSetupChanged();
        }
      }
    }
    if (seq == null) return;
    // Broken messages are confirmed too, or they would come back for ever.
    if (s == _socket) _confirm(seq);
  }

  void _confirm(int seq) => _write('<received xmlns="$_e2e" seq="$seq"/>');

  /// Says who is asking, before there is an answer to encrypt with. It is
  /// signed and sealed like all mail, and older apps drop it.
  static const _knock = 0x85;

  /// Somebody would like to be let in. Older apps do not say their name.
  Future<void> _knocked(String peer, [Uint8List? plain, int? hour]) async {
    final e = plain == null
        ? Envelope(
            peer,
            newFriend,
            Message(MsgKind.hello, '', mine: false, id: Envelope.nameless),
          )
        : Envelope.decode(peer, plain, hour: hour);
    if (e == null || e.message.kind != MsgKind.hello) return;
    await onMessage(e);
    if (isKnown(peer)) await doors.keep(peer);
  }

  Future<void> _deliver(
    String peer,
    Uint8List plain,
    bool live,
    int? hour,
  ) async {
    final note = Note.decode(peer, plain);
    if (note != null) {
      if (note.kind.live == live) await onNote(note);
      return;
    }
    if (live) return;
    final part = Part.decode(peer, plain);
    if (part != null) return onPart(part);
    final message = Envelope.decode(peer, plain, hour: hour);
    if (message != null) await onMessage(message);
  }

  @override
  void send(String friendId, Message m, String myName, String myFace) {
    final s = _socket;
    if (m.kind == MsgKind.hello && s != null && online.value) {
      final plain = Envelope.encode(m, myName, myFace);
      _serial(s, () async {
        if (s != _socket || _closed || isBlocked(friendId)) return;
        final channel = OlmChannel(account, friendId, prefs);
        if (channel.ready) return;
        // The door key goes first. Whoever accepts can then answer without
        // telling the server who they are.
        await _greet(s, friendId, channel);
        if (s != _socket || _closed) return;
        final frame = Uint8List.fromList([_knock, ...plain]);
        if (_said.add(_setupId(friendId, frame))) _control(friendId, frame);
      });
    }
    _queue(friendId, m.id, () => Envelope.encode(m, myName, myFace));
  }

  @override
  void sendPart(String friendId, Part p) => _queue(friendId, p.id, p.encode);

  @override
  void sendNote(String friendId, Note n) {
    _queue(friendId, n.id, n.encode, live: n.kind.live);
  }

  void _queue(
    String peer,
    String id,
    List<int> Function() plain, {
    bool live = false,
  }) {
    final s = _socket;
    if (s == null || !online.value) return;
    final data = plain();
    _serial(s, () => _sendSecure(s, peer, id, data, live));
  }

  Future<void> _sendSecure(
    WebSocket s,
    String peer,
    String id,
    List<int> plain,
    bool live,
  ) async {
    if (s != _socket ||
        _closed ||
        isBlocked(peer) ||
        _out.containsKey(id) ||
        _unsure.containsKey(id) ||
        (_lanes[peer]?.any((l) => l.id == id) ?? false)) {
      return;
    }
    // A signal sent now would overtake what is still waiting, and their phone
    // can only catch up with a few messages that were skipped.
    if (live && _busy(peer)) {
      final later = _signals[peer] ??= [];
      if (later.length == 4) later.removeAt(0);
      later.add((id, plain, DateTime.now()));
      return;
    }
    final channel = OlmChannel(account, peer, prefs);
    if (!live) {
      await _greet(s, peer, channel);
      if (s != _socket || _closed) return;
    }
    if (!channel.ready) {
      if (live) return;
      if (_setup.containsKey(peer)) return;
      final frame = channel.begin();
      await channel.save();
      if (s != _socket || _closed) return;
      _control(peer, frame);
      // They may take days to accept, and every try wakes their phone.
      final n = _tries.update(peer, (n) => n + 1, ifAbsent: () => 1);
      _setup[peer] = Timer(Duration(minutes: min(60, 1 << min(n, 6))), () {
        _setup.remove(peer);
        if (!_closed && s == _socket) {
          retryPeer(peer);
          onSetupChanged();
        }
      });
      onSetupChanged();
      return;
    }
    if (channel.quantum.waits) {
      if (!live) _control(peer, const Hello(asksKey: true).encode());
      return; // sent again as soon as the key is here
    }
    var text = utf8.decode(plain);
    if (!channel.quantum.on && text.startsWith('{')) {
      text = '$_speaksLock${text.substring(1)}';
    }
    final frame = channel.encrypt(text);
    // Persist the next sending key before releasing any ciphertext.
    await channel.save();
    if (s == _socket && !_closed) _emit(peer, id, frame, live);
  }

  static String _setupId(String peer, Uint8List frame) =>
      'setup.${sha256.convert([...ascii.encode(peer), ...frame])}';

  void _control(String peer, Uint8List frame) {
    final id = _setupId(peer, frame);
    if (!_out.containsKey(id) && !_unsure.containsKey(id)) {
      _emit(peer, id, frame, false);
    }
  }

  void _emit(String peer, String id, Uint8List frame, bool live) {
    // From a broken invite, added before those were refused.
    if (!account.reaches(peer)) return;
    // Opaque retry-stable IDs hide file chunk indices from the relay.
    final wire = Hmac(
      sha256,
      account.sessionKey,
    ).convert(utf8.encode('$peer:$id')).toString();
    final letter = _Letter(id, wire, account.encryptFor(peer, frame));
    // Keeps the order, whichever way these end up going.
    if (!live && _lanes[peer] != null) return _lanes[peer]!.add(letter);
    if (!_canSlip(peer)) return _sendSigned(peer, letter, live: live);
    if (live) {
      _box.post(
        peer,
        doors.theirs(peer)!,
        wire,
        letter.sealed,
        live: true,
        patience: patience,
      );
      return;
    }
    _carry(_socket!, peer, _lanes[peer] = [letter]);
  }

  /// Without a key to their door, the way it was before: the server sees who
  /// it is from.
  void _sendSigned(String peer, _Letter letter, {bool live = false}) {
    final hint = live ? '<no-store xmlns="urn:xmpp:hints"/>' : '';
    final text =
        '<message xmlns="jabber:client" type="chat" id="${letter.wire}" '
        'to="$peer@$domain"><payload xmlns="$_e2e">'
        '${base64Encode(letter.sealed)}</payload>'
        '$hint</message>';
    if (live) return _write(text);
    _signed[letter.id] = peer;
    _wireIds[letter.wire] = letter.id;
    _out[letter.id] = text;
    if (_pace == null) _next();
  }

  /// Slow enough that a long backlog never trips the server's flood limit.
  void _next() {
    _pace = null;
    if (_out.isEmpty) return;
    final id = _out.keys.first;
    final text = _out.remove(id)!;
    _write(text);
    // No answer: connect again, and everything unconfirmed is sent again. The
    // server keeps only one copy.
    _unsure[id] = Timer(patience * (1 + text.length / 16000), _drop);
    _pace = Timer(const Duration(milliseconds: 120), _next);
  }

  @override
  void dispose() {
    _closed = true;
    _retry?.cancel();
    _pace?.cancel();
    _forgetUnsure();
    _clearSetup();
    _socket?.close();
    _box.close();
    online.dispose();
  }
}

class _Letter {
  final String id, wire;
  final Uint8List sealed;
  const _Letter(this.id, this.wire, this.sealed);
}

enum _Step { open, auth, reopen, bind, ready }
