import 'protocol.dart';
import '../stickers/added.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';

import '../stickers/sticker_data.dart';
import '../text/word_art.dart';
import '../faces/face.dart';
import '../voice/voice.dart';
import 'battery.dart' show Effort;
import 'crypto.dart';
import 'files.dart';
import 'groups.dart';
import 'identity.dart';

import 'ageing.dart';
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

/// The link into a group and what the group is called.
(Invite, String)? groupInviteOf(String body) {
  final cut = body.indexOf('|');
  final invite = cut < 0 ? null : Invite.parse(body.substring(0, cut));
  if (invite == null || !invite.group) return null;
  final name = Group.cleanTitle(body.substring(cut + 1));
  return name.isEmpty ? null : (invite, name);
}

/// Whether a text can go out in one piece, with all that goes around it.
bool fitsPacket(String text) =>
    text.length <= Envelope.longest && utf8.encode(text).length <= 36000;

/// What travels inside the encryption.
class Envelope {
  static const longest = 16000;

  final String from; // proven by the ratchet
  final String name; // what the sender calls themself
  final Message message;

  /// Their profile picture. Null from older apps.
  final String? face;

  /// What the group looks like to them, see [Group.stamp].
  final String? stamp;

  /// Which ID of this phone it was for.
  final String to;

  /// The message they sent here before this one. If it is not here, the two
  /// phones do not have the same chat.
  final String? before;

  /// About all of it as it was sent, so that members can compare.
  final String? print;

  /// The [print] of what they got from others in the group, by message.
  final Map<String, String> heard;
  const Envelope(
    this.from,
    this.name,
    this.message, [
    this.face,
    this.stamp,
    this.to = '',
    this.before,
    this.print,
    this.heard = const {},
  ]);

  /// 160 bits, so that nobody finds two messages with the same one.
  static String _printOf(Map<String, dynamic> j) => base64Url
      .encode(
        sha256
            .convert(
              utf8.encode(
                'nudge-said-v1\n${jsonEncode([
                  for (final k in const ['id', 'k', 'b', 'q', 'x', 't']) j[k],
                ])}',
              ),
            )
            .bytes
            .sublist(0, 20),
      )
      .replaceAll('=', '');

  static Uint8List encode(
    Message m,
    String myName,
    String myFace, {
    String? stamp,
    String? before,
    Map<String, String> heard = const {},
    int room = 0,
  }) {
    m.leave();
    final what = {
      'v': wireVersion,
      'id': m.id,
      'k': m.kind.name,
      'b': m.original,
      't': m.wrote.millisecondsSinceEpoch,
      'o': ?m.place,
      'n': myName,
      'p': myFace,
      if (m.reply != null) 'q': m.reply,
      'x': ?m.life,
      'h': ?stamp,
      'l': ?before,
    };
    final short = utf8.encode(jsonEncode(what));
    // Only as much as fits without a longer packet.
    final spare = (room - short.length - 8) ~/ 64;
    if (spare < 1 || heard.isEmpty) return short;
    what['w'] = Map.fromEntries(heard.entries.toList().reversed.take(spare));
    return utf8.encode(jsonEncode(what));
  }

  static bool _isId(Object? v) =>
      v is String && RegExp(r'^[0-9a-f]{32}$').hasMatch(v);

  static const mostHeard = maxHeard;

  /// How far a phone's clock may be off before its date is not believed.
  static const _slack = Message.slack;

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

  /// Where it belongs in the chat, as its writer says. Null when that cannot be
  /// true at [now]: then it belongs where it arrives. It may be long ago, when
  /// one member of a group gets it much later than the others. The date that
  /// is shown still comes from [when].
  static int? placeOf(Object? said, DateTime now) {
    if (said is! int) return null;
    final ago = now.millisecondsSinceEpoch - said;
    return ago > -_slack.inMilliseconds && ago < _longest.inMilliseconds
        ? said
        : null;
  }

  /// Nothing waits on the server for longer.
  static const _longest = Duration(days: 4);

  /// Null when the content is not something this app understands. [clock] is
  /// the time by the server, if this phone is far off.
  static Envelope? decode(
    String from,
    Uint8List plain, {
    int? hour,
    String to = '',
    DateTime? clock,
  }) {
    try {
      final j = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
      final id = j['id'] as String, body = j['b'] as String;
      final kind = MsgKind.values.asNameMap()[j['k']];
      if (j['v'] != wireVersion || kind == null || kind.localOnly) return null;
      final reply = j['q'] as String?;
      if (id.length > 64 || body.length > longest) return null;
      if (reply != null && reply.length > 64) return null;
      final life = j['x'] as int?;
      if (life == 0 || life != null && !lifetimes.contains(life)) return null;
      if (kind == MsgKind.sticker && !isSticker(body)) return null;
      if (kind == MsgKind.words && wordsOf(body) == null) return null;
      if (kind == MsgKind.document &&
          (!Files.isId(id) || DocumentRef.parse(body) == null)) {
        return null;
      }
      if (kind == MsgKind.voice) {
        if (!Files.isId(id) || Voice.parse(body) == null) return null;
      }
      if (kind == MsgKind.invited && groupInviteOf(body) == null) return null;
      if (kind == MsgKind.named && namedOf(body) == null) return null;
      if (kind == MsgKind.added && AddedRef.parse(body) == null) return null;
      final face = j['p'];
      final now = DateTime.now();
      final place = placeOf(j['o'], clock ?? now);
      final said = DateTime.fromMillisecondsSinceEpoch(place ?? j['t'] as int);
      return Envelope(
        from,
        cleanName(j['n'] as String?),
        Message(
          kind,
          body,
          mine: false,
          id: id,
          reply: reply,
          at: when(said, now, hour),
          place: place,
          life: life,
        ),
        face is String && isFace(face) ? face : null,
        j['h'] is String ? j['h'] : null,
        to,
        _isId(j['l']) ? j['l'] : null,
        _printOf(j),
        {
          if (j['w'] case final Map<String, dynamic> w)
            for (final MapEntry(:key, :value) in w.entries.take(mostHeard))
              if (_isId(key) && value is String && value.length == 27)
                key: value,
        },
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
  /// rename: revision|display name. nameApplied: revision.
  /// theme: revision|catalog index. themeApplied: the accepted change ID.
  /// life: revision|hours that messages stay. lifeApplied: like themeApplied.
  /// retract and retracted carry the original message ID.
  /// react: `message id|emoji`, with no emoji to take it back.
  /// verified: they scanned your code in person. proof: the long half of that
  /// code, see [Account.contactProof].
  /// nick: what they call you, or nothing. face: their profile picture. here: they are in the app, and with
  /// `ask` they would like to know if you are too. gone: they are not, and left
  /// this many seconds ago (now, if empty), or `hide` when they do not share it.
  final String body;
  const Note(this.kind, this.id, [this.body = '', this.from = '']);

  Uint8List encode() => kind == NoteKind.proof
      // So that it fits into the second length.
      ? Uint8List.fromList([..._proof, ...base64Decode(body)])
      : utf8.encode(
          jsonEncode({'v': wireVersion, 'id': id, 'k': kind.name, 'b': body}),
        );
  static final _proof = utf8.encode('proof15\n');

  static Note? decode(String from, Uint8List plain) {
    if (plain.length > _proof.length &&
        listEquals(plain.sublist(0, _proof.length), _proof)) {
      final body = base64Encode(plain.sublist(_proof.length));
      return Note(NoteKind.proof, '', body, from);
    }
    try {
      final j = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
      final id = j['id'] as String, body = j['b'] as String;
      final kind = NoteKind.values.asNameMap()[j['k']];
      if (j['v'] != wireVersion || kind == null || kind == NoteKind.proof) {
        return null;
      }
      final limit = kind == NoteKind.edit ? Envelope.longest + 128 : 64;
      return id.length > 64 || body.length > limit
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
  rename,
  nameApplied,
  react,
  edit,
  edited,
  theme,
  themeApplied,
  life,
  lifeApplied,
  retract,
  retracted,
  nick,
  verified,
  proof,
  face,
  here,
  gone;

  /// Only true right now, so it never waits for a friend who is offline.
  bool get live => this == typing || this == here || this == gone;
}

/// A group membership credential. The pairwise endpoints are separate.
typedef GroupSelf = IdCard;

/// The only seam between the app and a server.
abstract class ChatTransport {
  /// The time, by the server if this phone is far off.
  DateTime get time => DateTime.now();

  /// Must finish saving before it completes: only then is the server told to
  /// forget the message.
  late Future<void> Function(Envelope e) onMessage;
  late Future<void> Function(Note n) onNote;
  late Future<void> Function(Part p) onPart;
  late void Function(String messageId) onStored;
  int nextPart(String? me, String peer, String message) => 0;
  bool Function(String me, String peer, String message) canSendPart = (
    _,
    _,
    _,
  ) => false;

  /// Comes before [onStored], once for each person it is for.
  void Function(String messageId, {required bool tor})? onWay;

  /// Signed in. Anything still waiting should be sent again.
  late void Function() onReady;

  // Re-read the outbox when setup finishes so deleted messages stay deleted.
  late void Function(String peer) retryPeer;
  late bool Function(String peer) isBlocked;
  late void Function() onSetupChanged;

  /// Something came for the chat with this friend that cannot be opened, and
  /// that is not a second copy either.
  void Function(String peer) onUnfit = (_) {};

  /// The pair has a newer offer than the last introduction.
  void Function(String to, String peer) onStale = (_, _) {};

  /// How much fits into the shortest packet to [peer].
  int room(String me, String peer) => 1500;

  /// Whether both phones have the ratchet, and know it.
  bool settled(String peer) => false;

  /// Nobody but friends and members of a group gets an answer.
  late bool Function(String peer) isFriend;

  /// The link they gave does not work, or not any more.
  late void Function(String to, String peer) onDead;

  /// The identity that [peer] knows this phone by. Everybody has another one.
  Account? mine(String peer) => null;
  Account? groupIdentity(String chat) => null;

  /// What the ID of a friend stands for, once that is known here.
  IdCard? card(String peer) => null;

  /// Whether [peer] can write to this phone and back.
  bool reaches(String peer) => true;
  bool isMine(String id) => false;

  /// An invite of this phone that nobody has opened yet.
  bool isUnused(String id) => false;

  /// A new mailbox, for a link that works for one friend. Null without a
  /// connection. The one [toShow] as a code stays the same until it is used.
  Future<Invite?> freshInvite({bool toShow = false, SeenAs? as}) async => null;

  /// Their link was opened here.
  void meet(Invite invite, {SeenAs? as}) {}

  /// What this phone is called in a chat, when not by its profile. [chat] is
  /// the ID of a friend, a group, or an invite nobody has opened.
  SeenAs? seenAs(String chat) => null;

  /// Local choices on invitations that have not been accepted yet.
  Iterable<SeenAs> get pendingIdentities => const [];

  /// Local display data only. Never send this reference to another phone.
  Future<bool> updateAlias(SeenAs current, SeenAs updated) async => false;

  /// Retain encrypted pictures for saved identities, even on unused links.
  Iterable<String> get savedFaces => pendingIdentities.map((p) => p.face);

  /// Another choice for an invite nobody has opened.
  Future<void> inviteAs(String invite, SeenAs? as) async {}

  /// After blocking somebody, or not any more: their key stops or works again.
  void locksChanged(String peer) {}

  /// After accepting somebody, so that they know.
  void greet(String peer) {}

  /// The chat is over, and its mailbox goes. They cannot write here again.
  void endChat(String peer) {}

  /// The same for everything outside of groups that goes by this identity:
  /// friends, blocked people and invites nobody has opened. Whoever is in
  /// [keep] stays. Answers who could write until now.
  Set<String> endIdentity(String localId, Set<String> keep) => const {};

  // Groups, see groups.dart. A group is known by the ID of its chat, which
  // never leaves this phone.

  /// Somebody opened a link to [chat]. The answer is a list that they are on,
  /// or why not.
  late Future<Map<String, dynamic>> Function(
    String chat,
    String from,
    Map<String, dynamic> words,
  )
  onKnock;

  /// Words between members that are no message. [to] is this phone's ID there.
  late Future<void> Function(String to, String from, Map<String, dynamic> words)
  onGroup;

  late void Function(String me, Note note) onLive;
  void sendLive(String me, String peer, Note note) {}

  /// The messages from [from] that have this [Message.doubt] were from them.
  late Future<void> Function(String to, String from, String doubt) onCertain;

  /// [peer] has all they need to know that [me] is who they say. Now it is known
  /// what became of all that was sent before: they have it, or it has to go out
  /// [again], as they went on from another start.
  late void Function(String me, String peer, {required bool again}) onAnswered;

  /// Whether that is still open: this phone wrote first, and nothing came back.
  bool unanswered(String me, String peer) => false;

  /// Membership credentials never receive mail.
  Future<GroupSelf?> enterGroup(String chat, {SeenAs? as}) async => null;
  Future<void> requestEntry(String chat, Invite invite) async {}
  String? applicant(String chat, String link) => null;
  Future<Map<String, dynamic>?> offerPair(
    String chat,
    String slot, {
    String? link,
  }) async => null;
  Future<bool> attachPair(
    String chat,
    String slot,
    Map<String, dynamic> offer, {
    String? link,
    String? applicant,
  }) async => false;
  Account? pairIdentity(String chat, String slot) => null;
  IdCard? pairCard(String chat, String slot) => null;
  bool paired(String chat, String slot) => false;
  Future<Map<String, Set<String>>> renewKeys() async => const {};

  /// Ends the mailboxes of all other groups. Nothing is left of those here.
  void onlyGroups(Set<String> chats) {}

  /// Null without a connection.
  Future<Invite?> groupLink(String chat, {required bool once}) async => null;
  void answerRequest(String link, String peer, Map<String, dynamic> words) {}
  Future<void> dropLinks(String chat, {String? only}) async {}

  /// Who this phone hears from in the group.
  Future<void> setMembers(String chat, Set<String> members) async {}
  Future<void> leaveGroup(String chat) async {}

  /// To [peer], who knows this phone as [as]. [tag] comes back in [onStored].
  void sendRaw(
    String as,
    String peer,
    String tag,
    Uint8List Function() plain, {
    Message? message,
  }) {}

  final online = ValueNotifier(false);
  void start();

  /// [before] is the message that they should have by then.
  void send(
    String friendId,
    Message message,
    String myName,
    String myFace, {
    String? before,
  });
  void sendPart(String friendId, Part part);

  /// Waits for a friend who is offline, unless it is a live one.
  void sendNote(String friendId, Note note);

  /// The app came back to the front: connect now rather than after the delay.
  void wake();

  /// Nobody is looking, so the connection is checked less often.
  void rest() {}

  Effort get effort => (open: 0, all: 0, breaks: 0, sent: 0, got: 0);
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
