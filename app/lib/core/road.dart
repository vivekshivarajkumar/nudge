import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'only_tcp.dart';
import 'phone.dart';
import 'tor.dart';

/// The way to the network. Everything the app loads takes it: directly, or
/// through Tor when "Hide my IP address" is on. Then there is no way around:
/// as long as Tor is not there, nothing leaves the phone.
///
/// Web pages and videos are shown by Android itself, see [PageRoad].
class Road extends HttpOverrides {
  Road._();

  static var _hidden = false;
  static int? _port;
  static var _password = '';
  static final _open = <HttpClient>{};

  static bool get hidden => _hidden;

  /// Hidden, but Tor could not be started.
  static bool get blocked => _hidden && _port == null && !_starting;
  static var _starting = false;

  /// Tor has found its way. Until then connections wait in the tunnel.
  static var up = false;

  /// Tor started, and has not got through for so long that something here
  /// probably stops it. It goes on trying.
  static bool get stuck =>
      _hidden && !up && !blocked && DateTime.now().difference(_since) > enough;
  static var _since = DateTime(9999);
  static var enough = const Duration(minutes: 1);

  /// For what is loaded without [client], like pictures.
  static void lay() => HttpOverrides.global = Road._();

  @visibleForTesting
  static Future<int> Function(String folder, String password) begin = Tor.start;
  @visibleForTesting
  static Future<void> Function(String folder) end = Tor.stop;
  @visibleForTesting
  static int Function() far = () => Tor.ready;

  static Future<void> _last = Future.value();

  /// From here on nothing takes the other way, and what is open is cut off.
  /// [folder] is for Tor's own files.
  static Future<void> hide(bool on, String folder) {
    final before = _hidden;
    _hidden = on;
    if (before != on) {
      _since = DateTime.now();
      OnlyTcp.names(!on);
      cut();
    }
    return _last = _last
        .then((_) async {
          if (on != _hidden || on == (_port != null)) return;
          if (!on) {
            _port = null;
            return end(folder);
          }
          _starting = true;
          try {
            final random = Random.secure();
            _password = base64UrlEncode([
              for (var i = 0; i < 24; i++) random.nextInt(256),
            ]);
            final port = await begin(folder, _password);
            _port = port == 0 ? null : port;
          } finally {
            _starting = false;
          }
        })
        .catchError((Object _) {});
  }

  /// Waits until Tor has found its way. False when it was switched off or
  /// could not start.
  /// [slow] is called once when it is [stuck].
  static Future<bool> arrive({void Function()? slow}) async {
    up = false;
    while (_hidden && _port != null) {
      if (far() >= 100) return up = true;
      if (stuck) {
        slow?.call();
        slow = null;
      }
      await Future.delayed(const Duration(milliseconds: 500));
    }
    return false;
  }

  static void cut() {
    for (final c in _open.toList()) {
      c.close(force: true);
    }
    _open.clear();
    PageRoad._cut();
  }

  /// Thrown while it is not there, so that nothing goes out.
  static String _way(String who) => !_hidden
      ? 'DIRECT'
      : 'PROXY $who:$_password@127.0.0.1:'
            '${_port ?? (throw const HttpException('Tor is off'))}';

  /// [who] has a path of its own through Tor, so nobody at the other end can
  /// tell that two of them are one phone. Close it with [done].
  static HttpClient client(String who) {
    final c = HttpClient(context: trust)
      ..userAgent = null
      ..connectionTimeout = const Duration(seconds: 10)
      ..findProxy = (_) => _way(who);
    _open.add(c);
    return c;
  }

  static void done(HttpClient c, {bool force = true}) {
    _open.remove(c);
    c.close(force: force);
  }

  /// Everything takes longer on the way through Tor. Without it there is
  /// nothing to wait for.
  static Duration patience(Duration direct) =>
      _hidden && !blocked ? direct * 4 : direct;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context ?? trust)
        ..findProxy = (uri) => _way('web-${uri.host}');

  /// Only for tests, which have a server without a real certificate.
  @visibleForTesting
  static SecurityContext? trust;
}

/// The way for web pages, which Android shows by itself. It can only be told
/// one proxy without a password of its own, so there is a door for pages on
/// this phone that asks for one, and leads into Tor and nowhere else.
class PageRoad {
  static ServerSocket? _door;
  static final _inside = <Socket>{};

  /// Nothing may go past the door either.
  @visibleForTesting
  static bool Function() quiet = () => OnlyTcp.on;
  @visibleForTesting
  static Future<bool> Function(int? port) lead = Phone.pagesThrough;
  static var _password = '', _realm = '', _visit = 0, _laid = false;

  /// Pages take Tor right now.
  static bool get laid => _laid;

  static String _any() {
    final random = Random.secure();
    return base64UrlEncode([for (var i = 0; i < 18; i++) random.nextInt(256)]);
  }

  /// Before a page is opened: leads all pages the way that was chosen. False
  /// when this phone cannot do it, and then a page would go directly.
  static Future<bool> lay() async {
    if (!Road.hidden) {
      if (_laid) _laid = !await lead(null);
      return !_laid;
    }
    if (_door == null) {
      _password = _any();
      _realm = _any();
      _door = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0)
        ..listen((s) => _serve(s).catchError((_) {}));
    }
    OnlyTcp.names(false);
    if (!quiet()) return false;
    _visit++; // each visit has a path of its own
    return _laid = await lead(_door!.port);
  }

  /// For one page that somebody wants to see without Tor all the same.
  static Future<void> leave() async {
    OnlyTcp.names(true); // until the next page is opened
    if (_laid) _laid = !await lead(null);
  }

  /// The password, if it is the door that asks. Any website can ask for one,
  /// but does not know what the door calls itself.
  static (String, String)? answer(String host, String? realm) =>
      host.startsWith('127.0.0.1') && realm == _realm && _realm.isNotEmpty
      ? ('page', _password)
      : null;

  static void _cut() {
    for (final s in _inside.toList()) {
      s.destroy();
    }
    _inside.clear();
  }

  /// Up to the empty line, or null.
  static Future<String?> _head(StreamIterator<Uint8List> from) async {
    final head = <int>[];
    while (head.length < 16384 && await from.moveNext()) {
      head.addAll(from.current);
      final text = latin1.decode(head);
      if (text.endsWith('\r\n\r\n')) return text;
    }
    return null;
  }

  static Stream<Uint8List> _rest(StreamIterator<Uint8List> from) async* {
    while (await from.moveNext()) {
      yield from.current;
    }
  }

  static Future<void> _serve(Socket page) async {
    _inside.add(page);
    Socket? tor;
    try {
      final from = StreamIterator(page);
      final head = await _head(from).timeout(const Duration(seconds: 10));
      final right = base64Encode(utf8.encode('page:$_password'));
      if (head == null) return;
      if (!RegExp(
        '\r\nproxy-authorization: basic ${RegExp.escape(right)}\r\n',
        caseSensitive: false,
      ).hasMatch(head)) {
        page.write(
          'HTTP/1.1 407 No\r\nProxy-Authenticate: Basic realm="$_realm"\r\n'
          'Content-Length: 0\r\nConnection: close\r\n\r\n',
        );
        return await page.flush();
      }
      final to = RegExp(r'^CONNECT ([^\s/]+:\d+) ').firstMatch(head)?.group(1);
      final port = Road._port;
      if (to != null && Road.hidden && port != null) {
        final out = tor = await Socket.connect('127.0.0.1', port);
        _inside.add(out);
        final who = base64Encode(utf8.encode('page-$_visit:${Road._password}'));
        out.write(
          'CONNECT $to HTTP/1.1\r\nProxy-Authorization: Basic $who\r\n\r\n',
        );
        final back = StreamIterator(out);
        if ((await _head(back))?.startsWith('HTTP/1.1 200') ?? false) {
          page.write('HTTP/1.1 200 OK\r\n\r\n');
          // One side may be done before the other.
          await Future.wait([
            page.addStream(_rest(back)).then((_) => page.close()),
            out.addStream(_rest(from)).then((_) => out.close()),
          ]);
          return;
        }
      }
      // Not encrypted, or no way into Tor.
      page.write(
        'HTTP/1.1 502 No\r\nContent-Length: 0\r\nConnection: close\r\n\r\n',
      );
      await page.flush();
    } finally {
      for (final s in [page, ?tor]) {
        s.destroy();
        _inside.remove(s);
      }
    }
  }
}
