import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'chat_server.dart';
import 'crypto.dart';
import 'mailbox.dart';

/// What a friend is called until their first encrypted word tells their name.
const newFriend = 'New friend';

/// A saved display identity. Only the name and allowed picture are shared.
/// The local reference stays on this phone. An empty reference means Profile.
typedef SeenAs = ({String localId, String name, String face});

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

/// Letters that look like others, most of them Cyrillic or Greek.
final _twins = Map.fromIterables(
  'l10авеікмнорсстухѕјԁԛԝαβεικνορτυχ'.split(''),
  'iioabeikmhopcctyxsjdqwabeiknoptux'.split(''),
);

/// Characters that show nothing and still count as letters or marks.
final _unseen = RegExp('[\u034f\u115f\u1160\u3164\ufe00-\ufe0f\uffa0]');

/// Whether two names could be taken for each other: "Meera", "MEERA ✓" and
/// "Meera new number". Only as good as the eye it helps.
bool looksLike(String a, String b) {
  List<String> words(String name) => [
    for (final word in name.toLowerCase().split(RegExp(r'\s+')))
      word
          .replaceAll(_unseen, '')
          .replaceAll(RegExp(r'[^\p{L}\p{M}\p{N}]', unicode: true), '')
          .split('')
          .map((l) => _twins[l] ?? l)
          .join(),
  ].where((w) => w.isNotEmpty).toList();
  final x = words(a), y = words(b);
  if (x.isEmpty || y.isEmpty || a == newFriend || b == newFriend) return false;
  if (x.join() == y.join()) return true;
  final short = min(x.length, y.length);
  return x.take(short).join(' ') == y.take(short).join(' ');
}

/// An invite, to a friend or into a group. Never a name, because anyone could
/// change a name in a link. People share https://SERVER/add#CODE, because chat
/// apps only make web links tappable. That page opens nudge://add/CODE.
///
/// The code is the hash in the ID of a mailbox made for this link alone, a key that opens
/// it, the fingerprint of the public key that waits in it, and a secret that
/// the server never sees. So whoever opens the link knows that they talk to the
/// phone that made it, and that phone knows that they had the link.
class Invite {
  final String id;
  final String door;
  final Uint8List print, secret;

  /// The server they are on. Null when the link does not say.
  final String? host;

  /// It leads into a group, not to a friend.
  final bool group;

  /// Opaque reference to an invitation for one authenticated direct chat.
  final String? ticket;
  const Invite(
    this.id,
    this.door,
    this.print,
    this.secret, {
    this.host,
    this.group = false,
    this.ticket,
  });
  Invite on(String? host) =>
      Invite(id, door, print, secret, host: host, group: group, ticket: ticket);

  Invite forChat(String token) =>
      Invite(id, door, print, secret, host: host, group: true, ticket: token);

  static final _main = const String.fromEnvironment('DOMAIN').isEmpty
      ? null
      : ChatServer.main?.host;

  /// What it takes to write to whoever made it.
  Contact get contact => Contact(door: door, print: print, secret: secret);

  String get code =>
      '15.${base64UrlEncode([...hashInId(id)!, ...keyBytes(door), ...print, ...secret])}';
  String get link {
    final end = ticket != null
        ? '$code?g=3.$ticket'
        : '$code${group ? '?g=2' : ''}';
    return switch (host ?? _main) {
      null || 'localhost' => 'nudge://add/$end',
      final h => 'https://$h/add#$end',
    };
  }

  static bool isValidId(String id) => isId(id);

  static final _link = RegExp(
    r'(?:nudge://add/|https://([a-z0-9.-]+(?::\d+)?)/add#)15\.([A-Za-z0-9_-]{128})(?![A-Za-z0-9_-])(\?g=(?:2(?![0-9])|3\.[a-f0-9]{32}(?![A-Za-z0-9_-])))?(?!\?g=)(?:[?&]s=([a-z0-9.:-]+))?',
  );

  /// Accepts a full link, or text containing one.
  static Invite? parse(String text) {
    final m = _link.firstMatch(text.replaceAll('%3A', ':'));
    if (m == null) return null;
    final Uint8List all;
    try {
      all = base64Url.decode(m[2]!);
    } on FormatException {
      return null;
    }
    // The page on Nudge's own server does not name itself.
    return Invite(
      idOfHash(all.sublist(0, 32)),
      keyText(all.sublist(32, 48)),
      all.sublist(48, 80),
      all.sublist(80),
      host: m[1] ?? m[4] ?? _main,
      group: m[3] != null,
      ticket: m[3]?.startsWith('?g=3.') == true ? m[3]!.substring(5) : null,
    );
  }

  /// A link from before every chat had its own mailbox. It leads nowhere now.
  static bool isOld(String text) => RegExp(
    r'(?:nudge://add/|/add#)(?:[0-9a-f]{72}|[A-Za-z0-9_-]{128})(?![0-9A-Za-z_-])',
  ).hasMatch(text);
}
