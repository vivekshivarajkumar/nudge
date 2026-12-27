import 'chat_server.dart';
import 'crypto.dart';

/// What a friend is called until their first encrypted word tells their name.
const newFriend = 'New friend';

/// Longest name, in letters.
const maxName = 24;

/// Names come from other people, so they are cleaned before use.
String cleanName(String? raw) {
  final name = (raw ?? '')
      .replaceAll(
        RegExp(r'[\s\u0000-\u001f\u200e\u200f\u202a-\u202e\u2066-\u2069]+'),
        ' ',
      )
      .trim();
  return name.isEmpty
      ? newFriend
      : String.fromCharCodes(name.runes.take(maxName));
}

/// A friend invite: only an ID, never a name, because anyone could change a
/// name in a link. People share https://SERVER/add#ID, because chat apps only
/// make web links tappable. That page opens nudge://add/ID.
class Invite {
  final String id;

  /// The server they are on. Null when the link does not say.
  final String? host;

  /// Opens their door, see doors.dart. Null in older links.
  final String? door;
  const Invite(this.id, [this.host, this.door]);

  static final _main = const String.fromEnvironment('DOMAIN').isEmpty
      ? null
      : ChatServer.main?.host;

  String get link => door == null ? _plain : '$_plain?k=$door';
  String get _plain => switch (host ?? _main) {
    null || 'localhost' => 'nudge://add/$id',
    final h => 'https://$h/add#$id',
  };

  static bool isValidId(String id) => keyFromId(id) != null;

  static final _link = RegExp(
    r'(?:nudge://add/|https://([a-z0-9.-]+(?::\d+)?)/add#)([0-9a-f]{72})(?![0-9a-f])(?:\?s=([a-z0-9.:-]+))?(?:[?&]k=([A-Za-z0-9_-]{22})(?![A-Za-z0-9_-]))?',
  );

  /// Accepts a full link, text containing one, or a bare ID. Links from the
  /// first version end in a name, which is ignored.
  static Invite? parse(String text) {
    final t = text.trim();
    if (isValidId(t)) return Invite(t);
    final m = _link.firstMatch(t.replaceAll('%3A', ':'));
    if (m == null || !isValidId(m[2]!)) return null;
    // The page on Nudge's own server does not name itself.
    return Invite(m[2]!, m[1] ?? m[3] ?? _main, m[4]);
  }
}
