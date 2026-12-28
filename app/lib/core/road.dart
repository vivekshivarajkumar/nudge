import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'tor.dart';

/// The way to the network. Everything the app loads takes it: directly, or
/// through Tor when "Hide my IP address" is on. Then there is no way around:
/// as long as Tor is not there, nothing leaves the phone.
///
/// Only web pages and videos that somebody opens are shown by Android itself.
/// The app asks before those, see links/browser_page.dart.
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
    if (before != on) cut();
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
  static Future<bool> arrive() async {
    up = false;
    while (_hidden && _port != null) {
      if (far() >= 100) return up = true;
      await Future.delayed(const Duration(milliseconds: 500));
    }
    return false;
  }

  static void cut() {
    for (final c in _open.toList()) {
      c.close(force: true);
    }
    _open.clear();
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
