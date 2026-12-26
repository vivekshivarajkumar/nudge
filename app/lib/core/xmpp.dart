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
import 'models.dart';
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

  void _sure(String id) => _unsure.remove(id)?.cancel();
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
  final _wireIds = <String, String>{};

  void _clearSetup() {
    for (final t in _setup.values) {
      t.cancel();
    }
    _setup.clear();
    _wireIds.clear();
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
        online.value = true;
        onReady();
      case _Step.ready:
        if (name == 'stored' || name == 'refused') {
          final wire = x.getAttribute('id');
          final id = _wireIds.remove(wire);
          if (id != null) {
            _sure(id);
            if (name == 'stored' && !id.startsWith('setup.')) onStored(id);
            if (name == 'refused') _drop();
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
      final channel = OlmChannel(account, peer, prefs);
      final result = channel.receive(opened.plain, live: seq == null);
      if (result != null) {
        final text = result.text;
        if (text != null && text.isNotEmpty) {
          await _deliver(peer, utf8.encode(text), seq == null);
        }
        if (_closed) return;
        await channel.save();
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
    if (s == _socket) _write('<received xmlns="$_e2e" seq="$seq"/>');
  }

  Future<void> _deliver(String peer, Uint8List plain, bool live) async {
    final note = Note.decode(peer, plain);
    if (note != null) {
      if (note.kind.live == live) await onNote(note);
      return;
    }
    if (live) return;
    final part = Part.decode(peer, plain);
    if (part != null) return onPart(part);
    final message = Envelope.decode(peer, plain);
    if (message != null) await onMessage(message);
  }

  @override
  void send(String friendId, Message m, String myName, String myFace) =>
      _queue(friendId, m.id, () => Envelope.encode(m, myName, myFace));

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
        _unsure.containsKey(id)) {
      return;
    }
    final channel = OlmChannel(account, peer, prefs);
    if (!channel.ready) {
      if (live) return;
      if (_setup.containsKey(peer)) return;
      final frame = channel.begin();
      await channel.save();
      if (s != _socket || _closed) return;
      _control(peer, frame);
      _setup[peer] = Timer(const Duration(minutes: 2), () {
        _setup.remove(peer);
        if (!_closed && s == _socket) {
          retryPeer(peer);
          onSetupChanged();
        }
      });
      onSetupChanged();
      return;
    }
    final frame = channel.encrypt(utf8.decode(plain));
    // Persist the next sending key before releasing any ciphertext.
    await channel.save();
    if (s == _socket && !_closed) _emit(peer, id, frame, live);
  }

  void _control(String peer, Uint8List frame) {
    final id = 'setup.${sha256.convert([...ascii.encode(peer), ...frame])}';
    if (!_out.containsKey(id) && !_unsure.containsKey(id)) {
      _emit(peer, id, frame, false);
    }
  }

  void _emit(String peer, String id, Uint8List frame, bool live) {
    // Opaque retry-stable IDs hide file chunk indices from the relay.
    final wire = Hmac(
      sha256,
      account.sessionKey,
    ).convert(utf8.encode('$peer:$id')).toString();
    final hint = live ? '<no-store xmlns="urn:xmpp:hints"/>' : '';
    final text =
        '<message xmlns="jabber:client" type="chat" id="$wire" '
        'to="$peer@$domain"><payload xmlns="$_e2e">'
        '${base64Encode(account.encryptFor(peer, frame))}</payload>'
        '$hint</message>';
    if (live) return _write(text);
    _wireIds[wire] = id;
    _out[id] = text;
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
    online.dispose();
  }
}

enum _Step { open, auth, reopen, bind, ready }
