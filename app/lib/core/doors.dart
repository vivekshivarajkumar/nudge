import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'crypto.dart';

/// A door key lets someone leave mail here without signing in, so the server
/// is not told who writes to whom. It opens nothing else. Friends get theirs
/// encrypted. Invite links carry another one, with little room behind it,
/// because links get around. Both change when you block somebody.
class Doors {
  final Account account;
  final SharedPreferences prefs;
  Doors(this.account, this.prefs);

  static final shape = RegExp(r'^[A-Za-z0-9_-]{22}$');
  static String text(List<int> key) => base64UrlEncode(key).substring(0, 22);
  static Uint8List bytes(String door) => base64Url.decode('$door==');

  /// How many times mine has changed. A friend ignores an older one.
  int get turn => prefs.getInt('door.turn') ?? 0;
  String _make(String kind) => text(
    Hmac(
      sha256,
      account.sessionKey,
    ).convert(utf8.encode('nudge-$kind-v1:$turn')).bytes.sublist(0, 16),
  );
  String get mine => _make('door');
  String get invite => _make('invite');

  /// All the server learns of one.
  static String hash(String door) => sha256.convert(bytes(door)).toString();
  Future<void> change() => prefs.setInt('door.turn', turn + 1);

  final _cache = <String, Map<String, dynamic>>{};
  String _slot(String peer) =>
      'door.${Hmac(sha256, account.sessionKey).convert(ascii.encode(peer))}';

  Map<String, dynamic> _of(String peer) => _cache[peer] ??= () {
    final saved = prefs.getString(_slot(peer));
    if (saved == null) return <String, dynamic>{};
    return jsonDecode(account.openLocal(saved)) as Map<String, dynamic>;
  }();

  Future<void> _save(String peer) =>
      prefs.setString(_slot(peer), account.sealLocal(jsonEncode(_of(peer))));

  /// The key to a friend's door, when they gave one that works.
  String? theirs(String peer) => _of(peer)['key'];

  /// [turn] is null for a key from an invite link, which may be an old one.
  /// A stranger's is not [kept] on the phone, only used to answer them.
  Future<void> learn(
    String peer,
    String door, {
    int? turn,
    bool kept = true,
  }) async {
    if (!kept && _cache.length > 500) _cache.clear();
    final r = _of(peer);
    if (turn == null ? r['key'] != null : turn < (r['turn'] ?? 0)) return;
    r['key'] = door;
    if (turn != null) r['turn'] = turn;
    if (kept) await _save(peer);
  }

  /// A stranger is waiting to be accepted now, so their key is worth saving.
  Future<void> keep(String peer) async {
    if (theirs(peer) != null) await _save(peer);
  }

  /// It did not open. Asks for the new one straight away.
  Future<void> refused(String peer, String door) async {
    final r = _of(peer);
    if (r['key'] != door) return;
    r
      ..remove('key')
      ..remove('asked');
    await _save(peer);
  }

  bool told(String peer) => _of(peer)['told'] == turn;
  Future<void> setTold(String peer, int turn) {
    _of(peer)['told'] = turn;
    return _save(peer);
  }

  static const _day = Duration.millisecondsPerDay;

  /// Greeting friends who are quiet, once a day at most.
  bool shouldGreet(String peer) =>
      DateTime.now().millisecondsSinceEpoch - (_of(peer)['greeted'] ?? 0) >
      _day;
  Future<void> setGreeted(String peer) {
    _of(peer)['greeted'] = DateTime.now().millisecondsSinceEpoch;
    return _save(peer);
  }

  /// Older apps never answer, so they are asked once a day at most.
  bool shouldAsk(String peer) =>
      theirs(peer) == null &&
      DateTime.now().millisecondsSinceEpoch - (_of(peer)['asked'] ?? 0) > _day;
  Future<void> setAsked(String peer) {
    _of(peer)['asked'] = DateTime.now().millisecondsSinceEpoch;
    return _save(peer);
  }
}

/// Leaves mail at a friend's door. It never says who is writing, and shares no
/// connection with the one that signs in.
class Letterbox {
  final Uri _address;
  Letterbox(Uri socket)
    : _address = socket.replace(
        scheme: socket.scheme == 'wss' ? 'https' : 'http',
        path: '/send',
      );

  /// One for each friend, so that no connection ties two of them together.
  final _lines = <String, HttpClient>{};
  HttpClient _line(String peer) => _lines[peer] ??= HttpClient()
    ..userAgent = null
    ..connectionTimeout = const Duration(seconds: 10);

  /// The server's answer, or 0 when there was none.
  Future<int> post(
    String to,
    String door,
    String mid,
    Uint8List sealed, {
    bool live = false,
    required Duration patience,
  }) async {
    HttpClientRequest? request;
    try {
      return await () async {
        final r = request = await _line(to).postUrl(_address);
        r
          ..followRedirects = false
          ..contentLength = sealed.length
          ..headers.contentType = ContentType.binary
          ..headers.set('x-nudge-to', to)
          ..headers.set('x-nudge-door', door)
          ..headers.set('x-nudge-mid', mid);
        if (live) r.headers.set('x-nudge-live', '1');
        r.add(sealed);
        final answer = await r.close();
        await answer.drain<void>();
        return answer.statusCode;
      }().timeout(patience);
    } catch (_) {
      request?.abort();
      return 0;
    }
  }

  void close() {
    for (final line in _lines.values) {
      line.close(force: true);
    }
    _lines.clear();
  }
}
