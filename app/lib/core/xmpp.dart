import 'files.dart';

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
  XmppTransport(this.account, this.server, this.domain);

  factory XmppTransport.to(ChatServer s, Account account) =>
      XmppTransport(account, s.socket, s.domain);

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
          _sure(x.getAttribute('id') ?? '');
        }
        if (name == 'stored') {
          onStored(x.getAttribute('id') ?? '');
        } else if (name == 'message') {
          // One at a time, so messages are saved in the order they arrive.
          _work = _work.then((_) => _message(s, x)).catchError((Object e) {
            debugPrint('message not saved: $e');
            s.close(); // not confirmed, so the server will send it again
          });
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
    final note = opened == null ? null : Note.decode(opened.from, opened.plain);
    // Only live notes may come without a number, and only without one.
    final live = note?.kind.live ?? false;
    if (_closed) return;
    if (seq == null) return live ? onNote(note!) : null;
    if (note != null && !live) await onNote(note);
    final part = opened == null || note != null
        ? null
        : Part.decode(opened.from, opened.plain);
    if (_closed) return;
    if (part != null) await onPart(part);
    final e = opened == null || note != null || part != null
        ? null
        : Envelope.decode(opened.from, opened.plain);
    if (_closed) return;
    if (e != null) await onMessage(e);
    // Broken messages are confirmed too, or they would come back for ever.
    if (s == _socket) _write('<received xmlns="$_e2e" seq="$seq"/>');
  }

  @override
  void send(String friendId, Message m, String myName, String myFace) =>
      _queue(friendId, m.id, () => Envelope.encode(m, myName, myFace));

  @override
  void sendPart(String friendId, Part p) => _queue(friendId, p.id, p.encode);

  @override
  void sendNote(String friendId, Note n) {
    if (!n.kind.live) return _queue(friendId, n.id, n.encode);
    if (!online.value) return;
    _write(
      _stanza(friendId, n.id, n.encode(), '<no-store xmlns="urn:xmpp:hints"/>'),
    );
  }

  void _queue(String friendId, String id, List<int> Function() plain) {
    if (!online.value || _out.containsKey(id)) return;
    if (_unsure.containsKey(id)) return;
    _out[id] = _stanza(friendId, id, plain());
    if (_pace == null) _next();
  }

  String _stanza(
    String friendId,
    String id,
    List<int> plain, [
    String hint = '',
  ]) =>
      '<message xmlns="jabber:client" type="chat" id="$id" '
      'to="$friendId@$domain"><payload xmlns="$_e2e">'
      '${base64Encode(account.encryptFor(friendId, plain))}</payload>'
      '$hint</message>';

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
    _socket?.close();
    online.dispose();
  }
}

enum _Step { open, auth, reopen, bind, ready }
