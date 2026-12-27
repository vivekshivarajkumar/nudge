import '../stickers/added.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../stickers/sticker_data.dart';
import '../text/word_art.dart';
import '../faces/face.dart';
import '../voice/voice.dart';
import 'files.dart';
import 'identity.dart';
import 'models.dart';

/// Splits `style|text`. Null when it is not lettering this app can draw.
(WordStyle, String)? wordsOf(String body) {
  final cut = body.indexOf('|');
  if (cut < 0) return null;
  final style = WordStyle.values.asNameMap()[body.substring(0, cut)];
  final text = body.substring(cut + 1);
  if (style == null || text.trim().isEmpty) return null;
  return text.characters.length > maxWordArt ? null : (style, text);
}

/// What travels inside the encryption.
class Envelope {
  final String from; // proven by the signature
  final String name; // what the sender calls themself
  final Message message;

  /// Their profile picture. Null from older apps.
  final String? face;
  const Envelope(this.from, this.name, this.message, [this.face]);

  static Uint8List encode(Message m, String myName, String myFace) =>
      utf8.encode(
        jsonEncode({
          'v': 1,
          'id': m.id,
          'k': m.kind.name,
          'b': m.body,
          't': m.at.millisecondsSinceEpoch,
          'n': myName,
          'p': myFace,
          if (m.reply != null) 'q': m.reply,
        }),
      );

  /// The ID of a hello from an app that does not say who is asking.
  static const nameless = 'nameless-hello';

  /// How far a phone's clock may be off before its date is not believed.
  static const _slack = Duration(minutes: 10);

  /// When a message is from. The sender writes the time inside the encryption,
  /// and the server says in which hour ([hour], since 1970) it took it. They
  /// have to agree, so neither can make up a date alone. If not, it is now:
  /// the moment it arrived. Older servers say nothing, but none of them keeps
  /// mail for longer than a few days.
  static DateTime when(DateTime said, DateTime now, int? hour) {
    final from = hour == null
        ? now.subtract(const Duration(days: 3))
        : DateTime.fromMillisecondsSinceEpoch(hour * 3600000);
    final to = hour == null ? now : from.add(const Duration(hours: 1));
    final fits =
        !said.isBefore(from.subtract(_slack)) && !said.isAfter(to.add(_slack));
    // A wrong clock must not put messages in the future.
    return fits && said.isBefore(now) ? said : now;
  }

  /// Null when the content is not something this app understands.
  static Envelope? decode(String from, Uint8List plain, {int? hour}) {
    try {
      final j = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
      final id = j['id'] as String, body = j['b'] as String;
      final kind = MsgKind.values.asNameMap()[j['k']];
      if (j['v'] != 1 || kind == null || kind.localOnly) return null;
      final reply = j['q'] as String?;
      if (id.length > 64 || body.length > 16000) return null;
      if (reply != null && reply.length > 64) return null;
      if (kind == MsgKind.sticker && !isSticker(body)) return null;
      if (kind == MsgKind.words && wordsOf(body) == null) return null;
      if (kind == MsgKind.voice) {
        if (!Files.isId(id) || Voice.parse(body) == null) return null;
      }
      if (kind == MsgKind.named && namedOf(body) == null) return null;
      if (kind == MsgKind.added && AddedRef.parse(body) == null) return null;
      final face = j['p'];
      final said = DateTime.fromMillisecondsSinceEpoch(j['t'] as int);
      return Envelope(
        from,
        cleanName(j['n'] as String?),
        Message(
          kind,
          body,
          mine: false,
          id: id,
          reply: reply,
          at: when(said, DateTime.now(), hour),
        ),
        face is String && isFace(face) ? face : null,
      );
    } catch (_) {
      return null; // malformed content from a stranger is simply dropped
    }
  }
}

/// Travels like a message, but is never shown as one. Apps from before notes
/// do not know these kinds and drop them.
class Note {
  final String from, id;
  final NoteKind kind;

  /// delivered, seen: the newest message they have, or have seen. name: what they call themself.
  /// theme: revision|catalog index. themeApplied: the accepted change ID.
  /// retract and retracted carry the original message ID.
  /// react: `message id|emoji`, with no emoji to take it back.
  /// verified: they scanned your code in person.
  /// nick: what they call you, or nothing. face: their profile picture. here: they are in the app, and with
  /// `ask` they would like to know if you are too. gone: they are not, and left
  /// this many seconds ago (now, if empty), or `hide` when they do not share it.
  final String body;
  const Note(this.kind, this.id, [this.body = '', this.from = '']);

  Uint8List encode() =>
      utf8.encode(jsonEncode({'v': 1, 'id': id, 'k': kind.name, 'b': body}));

  static Note? decode(String from, Uint8List plain) {
    try {
      final j = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
      final id = j['id'] as String, body = j['b'] as String;
      final kind = NoteKind.values.asNameMap()[j['k']];
      if (j['v'] != 1 || kind == null) return null;
      return id.length > 64 || body.length > 64
          ? null
          : Note(kind, id, body, from);
    } catch (_) {
      return null;
    }
  }
}

enum NoteKind {
  typing,
  delivered,
  seen,
  name,
  react,
  theme,
  themeApplied,
  retract,
  retracted,
  nick,
  verified,
  face,
  here,
  gone;

  /// Only true right now, so it never waits for a friend who is offline.
  bool get live => this == typing || this == here || this == gone;
}

/// waiting: both apps have the second lock, and still it has not started.
enum SecondLock { off, waiting, on }

/// The only seam between the app and a server.
abstract class ChatTransport {
  /// Must finish saving before it completes: only then is the server told to
  /// forget the message.
  late Future<void> Function(Envelope e) onMessage;
  late Future<void> Function(Note n) onNote;
  late Future<void> Function(Part p) onPart;
  late void Function(String messageId) onStored;

  /// Signed in. Anything still waiting should be sent again.
  late void Function() onReady;

  // Re-read the outbox when setup finishes so deleted messages stay deleted.
  late void Function(String peer) retryPeer;
  late bool Function(String peer) isBlocked;
  late void Function() onSetupChanged;
  bool settingUp(String peer) => false;

  /// Friends get the key to this phone's door. Strangers do not.
  late bool Function(String peer) isFriend;

  /// Whether there is a chat with them, also one still to be accepted.
  late bool Function(String peer) isKnown;

  /// The key to this phone's door, for invite links. Null without a server.
  String? get door => null;

  /// One that came with an invite.
  void learnDoor(String peer, String door) {}

  /// After blocking somebody: the old key stops working.
  Future<void> changeDoor() async {}

  /// Gives [friends] this door's key if they have an old one.
  void tellDoor(Iterable<String> friends) {}

  /// The second lock on messages with them, see quantum.dart.
  SecondLock lock(String peer) => SecondLock.off;

  final online = ValueNotifier(false);
  void start();
  void send(String friendId, Message message, String myName, String myFace);
  void sendPart(String friendId, Part part);

  /// Waits for a friend who is offline, unless it is a live one.
  void sendNote(String friendId, Note note);

  /// The app came back to the front: connect now rather than after the delay.
  void wake();
  void dispose();
}

/// The sample contacts answer with a sticker, without any server.
class DemoReplies {
  final void Function(String chatId, Message reply) onReply;
  DemoReplies(this.onReply);
  final _timers = <Timer>{};
  var _turn = 0;
  static const _replies = [
    'pals_1',
    'mochi_4',
    'tiny_2',
    'pals_8',
    'mochi_1',
    'tiny_0',
  ];

  void send(String chatId, Message message) {
    final reply = message.kind == MsgKind.nudge
        ? Message(MsgKind.nudge, '', mine: false)
        : Message(
            MsgKind.sticker,
            _replies[_turn++ % _replies.length],
            mine: false,
          );
    late final Timer t;
    t = Timer(const Duration(milliseconds: 1400), () {
      _timers.remove(t);
      onReply(chatId, reply);
    });
    _timers.add(t);
  }

  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
  }
}
