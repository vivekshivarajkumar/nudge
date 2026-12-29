import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:xml/xml.dart';

import 'mailbox.dart';
import 'road.dart';

enum _Step { open, auth, reopen, bind, ready }

/// The connection of one mailbox: XMPP over WebSocket (RFC 7395), for this
/// app's own server. It collects mail and nothing else. Mail that goes out
/// takes another way, see letterbox.dart.
class Line {
  static const _framing = 'urn:ietf:params:xml:ns:xmpp-framing';
  static const _sasl = 'urn:ietf:params:xml:ns:xmpp-sasl';
  static const _bind = 'urn:ietf:params:xml:ns:xmpp-bind';
  static const _e2e = 'urn:nudge:e2e:15';

  final Mailbox box;
  final Uri server;
  final String domain;

  /// Who has no key any more.
  final bool Function(String peer) shut;

  /// Signed in, or no longer.
  final void Function(Line) changed;

  /// [seq] is null for what is only worth having now, and [hour] is when the
  /// server took it.
  final void Function(Line, Uint8List cipher, int? seq, int? hour) mail;

  /// The server knows something new about [box], so that has to be saved.
  final void Function(Line) told;

  Line(
    this.box,
    this.server,
    this.domain, {
    required this.shut,
    required this.changed,
    required this.mail,
    required this.told,
  });

  WebSocket? _socket;
  Timer? _retry;
  var _step = _Step.open, _fails = 0, _connecting = false, _closed = false;
  bool get ready => _step == _Step.ready && _socket != null;
  bool get closed => _closed;

  /// Whether it worked until just now.
  bool dropped = false;

  /// One connection is checked often. When that one breaks, so did all.
  static const often = Duration(seconds: 20), seldom = Duration(minutes: 4);

  /// The same, while the app is not on the screen.
  static const resting = Duration(minutes: 1);
  Duration _ping = seldom;
  set ping(Duration every) {
    if (_ping == every) return;
    _ping = every;
    _socket?.pingInterval = every;
  }

  Future<void> connect() async {
    if (_closed || _connecting || _socket != null) return;
    _retry?.cancel();
    _connecting = true;
    final way = Road.client('box-${box.id}');
    try {
      final s = await WebSocket.connect(
        server.toString(),
        protocols: ['xmpp'],
        // Finds the mailbox. Signing in still proves whose it is.
        headers: {'x-nudge-id': box.id},
        compression: CompressionOptions.compressionOff,
        customClient: way,
      ).timeout(Road.patience(const Duration(seconds: 10)));
      if (_closed) return unawaited(s.close());
      s.pingInterval = _ping;
      _socket = s;
      _step = _Step.open;
      s.listen(
        (data) => _receive(s, data),
        onError: (_) {},
        onDone: () => _lost(s),
      );
      _open();
    } catch (_) {
      if (_closed) return;
      dropped = false;
      _later();
      changed(this);
    } finally {
      // The connection has left it by now. One that is late must not stay.
      Road.done(way);
      _connecting = false;
    }
  }

  /// Back in front: now rather than after the delay.
  void wake() {
    if (_socket != null || _connecting) return;
    _fails = 0;
    connect();
  }

  void _lost(WebSocket s) {
    if (_socket != s) return;
    dropped = ready;
    _socket = null;
    _step = _Step.open;
    _answered(false);
    if (_closed) return;
    changed(this);
    _later();
  }

  void _later() {
    if (_closed) return;
    final wait = min(30000, 1000 << min(_fails++, 5));
    _retry?.cancel();
    _retry = Timer(
      Duration(milliseconds: wait ~/ 2 + Random().nextInt(wait)),
      connect,
    );
  }

  void drop() => _socket?.close();
  void _write(String xml) => _socket?.add(xml);
  void _open() =>
      _write('<open xmlns="$_framing" to="$domain" version="1.0"/>');

  void _receive(WebSocket s, dynamic data) {
    if (s != _socket || _closed || s.readyState != WebSocket.open) return;
    if (data is! String || data.contains(RegExp('<[!?]'))) return drop();
    final XmlElement x;
    try {
      x = XmlDocument.parse(data).rootElement;
    } on XmlException {
      return drop();
    }
    final name = x.name.local;
    if (name == 'error' || name == 'failure' || name == 'close') return drop();
    switch (_step) {
      case _Step.open:
        if (name != 'features') return;
        _step = _Step.auth;
        _write(
          '<auth xmlns="$_sasl" mechanism="X-ED25519-MLDSA65-TK15">'
          '${base64Encode(ascii.encode(box.id))}</auth>',
        );
      case _Step.reopen:
        if (name != 'features') return;
        // An older server would not know what to do with any of this.
        if (x.getElement('mailbox', namespaceUri: _e2e) == null) return drop();
        _step = _Step.bind;
        _write(
          '<iq xmlns="jabber:client" type="set" id="bind">'
          '<bind xmlns="$_bind"/></iq>',
        );
      case _Step.auth:
        if (name == 'challenge') {
          final Uint8List nonce;
          try {
            nonce = base64Decode(x.innerText);
          } on FormatException {
            return drop();
          }
          if (nonce.length != 32) return drop();
          _write(
            '<response xmlns="$_sasl">'
            '${base64Encode(box.account.signIn(domain, nonce))}</response>',
          );
        } else if (name == 'success') {
          _step = _Step.reopen;
          _open();
        }
      case _Step.bind:
        if (name != 'iq' || x.getAttribute('type') != 'result') return drop();
        _step = _Step.ready;
        _fails = 0;
        // Always once, as the server forgets those that nobody mentions.
        _tell();
        changed(this);
      case _Step.ready:
        if (name == 'doors') {
          box.told = _asked;
          _asked = null;
          told(this);
          _answered(true);
        } else if (name == 'gone') {
          _over?.complete(true);
          _over = null;
        } else if (name == 'message') {
          final payload = x.getElement('payload', namespaceUri: _e2e);
          if (payload == null) return;
          final seq = int.tryParse(payload.getAttribute('seq') ?? '');
          final hour = int.tryParse(payload.getAttribute('hour') ?? '');
          try {
            mail(this, base64Decode(payload.innerText), seq, hour);
          } on FormatException {
            if (seq != null) confirm(seq);
          }
        }
    }
  }

  /// This phone has it, so the server can forget it.
  void confirm(int seq) {
    if (ready) _write('<received xmlns="$_e2e" seq="$seq"/>');
  }

  // Which keys open it --------------------------------------------------------

  String? _asked;
  Completer<bool>? _answer;
  void _answered(bool ok) {
    final a = _answer;
    _answer = null;
    if (!ok) _asked = null;
    a?.complete(ok);
    if (!ok) {
      _over?.complete(false);
      _over = null;
    }
  }

  String _short(({String open, List<String> keys, String offer}) d) =>
      '${d.open}|${d.keys.join(' ')}|${d.offer.isEmpty}${box.offerAt ?? ''}';

  /// Whether the server knows all the keys.
  bool get settled => box.told == _short(box.doors(shut));

  void _tell() {
    final d = box.doors(shut);
    _asked = _short(d);
    _answer ??= Completer();
    _write(
      '<doors xmlns="$_e2e"${d.open.isEmpty ? '' : ' open="${d.open}"'}>'
      '<keys>${d.keys.join(' ')}</keys>'
      '${d.offer.isEmpty ? '' : '<offer>${d.offer}</offer>'}</doors>',
    );
  }

  /// Completes once the server knows which keys open this mailbox. False when
  /// it could not be told now. It hears about it with the next connection.
  Future<bool> settle(Duration patience) async {
    final end = DateTime.now().add(patience);
    while (!settled) {
      if (_closed || DateTime.now().isAfter(end)) return false;
      if (!ready) {
        await Future.delayed(const Duration(milliseconds: 30));
        continue;
      }
      if (_answer == null) _tell();
      final ok = await _answer!.future.timeout(
        end.difference(DateTime.now()),
        onTimeout: () => false,
      );
      if (!ok && ready) return false;
    }
    return true;
  }

  Completer<bool>? _over;

  /// Has the server delete the mailbox and all that is in it.
  Future<bool> end(Duration patience) {
    if (!ready) return Future.value(false);
    final answer = _over ??= Completer();
    _write('<gone xmlns="$_e2e"/>');
    return answer.future.timeout(patience, onTimeout: () => false);
  }

  void close() {
    _closed = true;
    _retry?.cancel();
    _answered(false);
    _socket?.close();
    _socket = null;
  }
}
