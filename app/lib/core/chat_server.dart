import 'package:flutter/foundation.dart';

/// Where this phone's messages go: Nudge's own server, or one you run.
class ChatServer {
  /// The name, with a port when it has an unusual one.
  final String host;
  final Uri socket;
  const ChatServer._(this.host, this.socket);

  /// Set with --dart-define=SERVER=wss://... and --dart-define=DOMAIN=...
  /// Null in a release build without them, or without TLS.
  static final ChatServer? main = () {
    const url = String.fromEnvironment(
      'SERVER',
      defaultValue: kReleaseMode ? '' : 'ws://127.0.0.1:5280/ws',
    );
    const domain = String.fromEnvironment('DOMAIN', defaultValue: 'localhost');
    final uri = Uri.parse(url);
    if (url.isEmpty || uri.scheme != 'wss' && kReleaseMode) return null;
    return ChatServer._(domain, uri);
  }();

  bool get isMain => host == main?.host;

  /// What the server calls itself. It is part of what signing in proves, so
  /// one server can never pass a sign-in on to another.
  String get domain => host.split(':').first;

  String get label => host;

  // The official relay kept its Worker and mailbox namespace. Compare only
  // these exact invitation hosts. Socket sign-in still uses the actual host.
  bool acceptsInviteFrom(String other) =>
      host == other ||
      host == 'nudge.turningkeys.app' &&
          other == 'nudge.fastapps.workers.dev' ||
      host == 'nudge.fastapps.workers.dev' && other == 'nudge.turningkeys.app';

  static final _host = RegExp(
    r'^(?=.{4,253}$)([a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z0-9-]{2,63}$',
  );

  /// Reads `chat.example.com`, `https://chat.example.com` or the like. Null
  /// when it is not an address, or has no TLS.
  static ChatServer? parse(String text) {
    var t = text.trim().toLowerCase();
    if (t.isEmpty || t.contains(RegExp(r'\s'))) return null;
    if (!t.contains('://')) t = 'https://$t';
    final uri = Uri.tryParse(t);
    if (uri == null || !const {'https', 'wss'}.contains(uri.scheme)) {
      return null;
    }
    if (!_host.hasMatch(uri.host) || uri.userInfo.isNotEmpty) return null;
    if (!const {'', '/', '/ws', '/ws/'}.contains(uri.path)) return null;
    if (uri.hasQuery || uri.hasFragment) return null;
    final port = uri.hasPort && uri.port != 443 && uri.port != 0
        ? uri.port
        : null;
    final host = port == null ? uri.host : '${uri.host}:$port';
    if (host == main?.host) return main;
    return ChatServer._(host, Uri.parse('wss://$host/ws'));
  }
}
