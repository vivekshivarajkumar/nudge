import 'dart:math';

import '../stickers/added.dart';
import '../voice/voice.dart';
import 'theme.dart';

/// Each phone writes nickname and theme announcements locally.
enum MsgKind {
  text,
  sticker,
  nudge,
  hello,
  words,
  nick,
  voice,
  added,
  named,
  theme;

  bool get localOnly => this == nick || this == theme;
}

final _random = Random.secure();
String newId() => List.generate(
  16,
  (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();

class Message {
  final MsgKind kind;
  final String body; // text, a sticker id, or `style|text` for lettering
  final bool mine;
  final DateTime at;
  final String id;

  /// The id of the message this one answers.
  final String? reply;

  /// Emojis put on it, by you and by them.
  String? myReaction, theirReaction;

  /// The note that tells them yours, until the server has it.
  String? reactNote;

  /// The server has it. Always true for messages from others.
  bool sent;

  /// It is on your friend's phone.
  bool delivered;

  /// Your friend has seen it.
  bool read;
  Message(
    this.kind,
    this.body, {
    required this.mine,
    DateTime? at,
    String? id,
    this.reply,
    this.myReaction,
    this.theirReaction,
    this.reactNote,
    this.sent = false,
    this.delivered = false,
    this.read = false,
  }) : at = at ?? DateTime.now(),
       id = id ?? newId();

  /// The file it needs and how many pieces that has.
  (String, int)? get file => switch (kind) {
    MsgKind.voice => (id, Voice.parse(body)?.parts ?? 0),
    MsgKind.added => switch (AddedRef.parse(body)) {
      final r? => (r.file, r.parts),
      null => null,
    },
    _ => null,
  };

  /// Older clients can still send the legacy hand payload.
  static const hand = 'hand';

  /// A line about the chat rather than something said.
  bool get isLine => kind == MsgKind.hello || kind.localOnly;

  Map<String, dynamic> toJson() => {
    'k': kind.name,
    'b': body,
    'm': mine,
    't': at.millisecondsSinceEpoch,
    'id': id,
    if (reply != null) 'q': reply,
    'e': ?myReaction,
    'f': ?theirReaction,
    'en': ?reactNote,
    's': sent,
    if (delivered) 'd': true,
    if (read) 'r': true,
  };
  factory Message.fromJson(Map<String, dynamic> j) => Message(
    MsgKind.values.byName(j['k']),
    j['b'],
    mine: j['m'],
    at: DateTime.fromMillisecondsSinceEpoch(j['t']),
    id: j['id'],
    reply: j['q'],
    myReaction: j['e'],
    theirReaction: j['f'],
    reactNote: j['en'],
    sent: j['s'] ?? false,
    delivered: j['d'] ?? j['r'] ?? false,
    read: j['r'] ?? false,
  );
}

/// The sample contacts.
const sampleNames = {
  'demo-meera': 'Shalini',
  'demo-arjun': 'Lini',
  'demo-divya': 'Shals',
};

const _sampleFaces = {
  'demo-meera': 'tamil_0',
  'demo-arjun': 'mochi_8',
  'demo-divya': 'pals_1',
};

String themeLine(Message m, Chat c) =>
    "${m.mine ? 'You' : c.title} changed the theme to ${m.body}";

/// What a nickname line says.
String nickLine(Message m, Chat c) => switch ((m.mine, m.body.isEmpty)) {
  (true, false) => 'You call ${c.name} ${m.body}',
  (false, false) => '${c.name} calls you ${m.body}',
  (true, true) => 'You removed the nickname',
  (false, true) => '${c.name} removed your nickname',
};

class Chat {
  /// The friend's public ID, or `demo-...` for the sample contacts.
  final String id;
  String name;
  String face; // their profile picture
  final List<Message> messages;
  bool hidden, pinned;

  /// You scanned their code, and when.
  bool verified;
  DateTime? verifiedAt;

  /// They say they scanned yours. Only ever shown, never trusted.
  bool verifiedMe;

  /// Whether they were told that you verified them, and the note on its way.
  bool toldVerified;
  String? verifyNote;

  /// Someone new wrote first. They wait here until you accept.
  bool request;

  /// Ids already received, so a repeated message is never shown twice.
  final List<String> seen;

  /// Sent message IDs awaiting deletion acknowledgement from this contact.
  final Set<String> pendingDeletes;
  int unread;
  int theme;
  // Order concurrent edits by (revision, change ID) on both phones.
  int themeRevision;
  String? themeChange;
  bool themePending;

  /// The newest of their messages they were told you saw.
  String? told;

  /// The note that says so, until the server has it.
  String? telling;

  /// The same two, for the newest of their messages this phone has.
  String? got, gotNote;

  /// What you call them, and what they call you.
  String? nick, myNick;

  /// The note that tells them their nickname, until the server has it.
  String? nickNote;

  /// A nudge fight ended here while you were away: hearts are waiting.
  bool burst;

  /// Deleted: out of the list until one of you writes, but still a friend.
  bool gone;

  /// The profile picture of yours that they were sent.
  String? toldFace;

  /// Deleted while hidden: comes back as a normal chat.
  bool unhide;

  /// Who wrote last in a deleted chat, and when. Not what.
  bool? lastMine;
  DateTime? lastAt;

  /// Nudges in a row are shown as one, with how many there were.
  bool mergeNudges;

  /// When this friend was last in the app, if they share it.
  DateTime? lastSeen;
  Chat(
    this.id,
    this.name,
    this.face, {
    List<Message>? messages,
    this.hidden = false,
    this.verified = false,
    this.verifiedAt,
    this.verifiedMe = false,
    this.toldVerified = false,
    this.verifyNote,
    this.pinned = false,
    this.request = false,
    List<String>? seen,
    Set<String>? pendingDeletes,
    this.unread = 0,
    this.theme = 0,
    this.themeRevision = 0,
    this.themeChange,
    this.themePending = false,
    this.told,
    this.telling,
    this.got,
    this.gotNote,
    this.nick,
    this.myNick,
    this.nickNote,
    this.burst = false,
    this.gone = false,
    this.unhide = false,
    this.toldFace,
    this.lastMine,
    this.lastAt,
    this.mergeNudges = false,
    this.lastSeen,
  }) : messages = messages ?? [],
       pendingDeletes = pendingDeletes ?? {},
       seen = seen ?? [];

  Message? message(String id) => messages.where((m) => m.id == id).firstOrNull;

  String get title => nick ?? name;

  /// The nickname that would be used in [m]: yours for them, or theirs for you.
  String? nickIn(Message m) => m.mine ? nick : myNick;

  bool get listed => !gone || messages.isNotEmpty;

  bool get isDemo => id.startsWith('demo-');
  Message? get last => messages.isEmpty ? null : messages.last;

  /// Your newest message they have seen.
  Message? get lastRead => messages.where((m) => m.mine && m.read).lastOrNull;

  /// Your newest message on their phone.
  Message? get lastDelivered =>
      messages.where((m) => m.mine && m.delivered).lastOrNull;

  Map<String, dynamic> toJson() => {
    'id': id,
    'n': name,
    'f': face,
    'h': hidden,
    'verified': verified,
    'va': ?verifiedAt?.millisecondsSinceEpoch,
    if (verifiedMe) 'vm': true,
    if (toldVerified) 'vt': true,
    'vn': ?verifyNote,
    'pin': pinned,
    'rq': request,
    'seen': seen,
    if (pendingDeletes.isNotEmpty) 'pendingDeletes': pendingDeletes.toList(),
    'u': unread,
    'th': theme,
    if (themeRevision > 0) 'themeRevision': themeRevision,
    'themeChange': ?themeChange,
    if (themePending) 'themePending': true,
    'to': told,
    'tg': telling,
    'go': got,
    'gn': gotNote,
    'nk': ?nick,
    'mk': ?myNick,
    'nn': ?nickNote,
    if (burst) 'mu': true,
    if (gone) 'go2': true,
    if (unhide) 'uh': true,
    'tf': ?toldFace,
    'lm': ?lastMine,
    'la': ?lastAt?.millisecondsSinceEpoch,
    if (mergeNudges) 'mn': true,
    'ls': ?lastSeen?.millisecondsSinceEpoch,
    'ms': messages.map((m) => m.toJson()).toList(),
  };
  factory Chat.fromJson(Map<String, dynamic> j) => Chat(
    j['id'],
    sampleNames[j['id']] ?? j['n'],
    _sampleFaces[j['id']] ?? j['f'],
    hidden: j['h'],
    verified: j['verified'] == true,
    verifiedAt: j['va'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(j['va']),
    verifiedMe: j['vm'] == true,
    toldVerified: j['vt'] == true,
    verifyNote: j['vn'],
    pinned: j['pin'] ?? false,
    request: j['rq'] ?? false,
    pendingDeletes: Set<String>.from(j['pendingDeletes'] ?? []),
    seen: [...?(j['seen'] as List?)?.cast<String>()],
    unread: j['u'],
    theme: j['th'],
    themeRevision: j['themeRevision'] ?? 0,
    themeChange: j['themeChange'],
    themePending: j['themePending'] ?? false,
    told: j['to'],
    telling: j['tg'],
    got: j['go'],
    gotNote: j['gn'],
    nick: j['nk'],
    myNick: j['mk'],
    nickNote: j['nn'],
    burst: j['mu'] ?? false,
    gone: j['go2'] ?? false,
    unhide: j['uh'] ?? false,
    toldFace: j['tf'],
    lastMine: j['lm'],
    lastAt: j['la'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(j['la']),
    mergeNudges: j['mn'] ?? false,
    lastSeen: j['ls'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(j['ls']),
    messages: [for (final m in j['ms']) Message.fromJson(m)],
  );
}

class Profile {
  String name, bio, face;
  bool sounds, vibration, ringForHidden, dark;

  /// Seen ticks and "typing", both ways.
  bool shareSeen;

  /// A fingerprint opens hidden chats, besides the pattern.
  bool fingerprint;

  /// Dark from 8 pm to 6 am, whatever [dark] says.
  bool autoNight;
  int look;

  /// Last used first.
  List<String> emojis;

  Profile({
    this.name = '',
    this.bio = '',
    this.face = Brand.avatar,
    this.sounds = true,
    this.vibration = true,
    this.ringForHidden = true,
    this.shareSeen = false,
    this.fingerprint = false,
    this.autoNight = false,
    this.dark = false,
    int? look,
    this.emojis = const [],
  }) : look = look ?? looks.indexOf(dusk);

  Map<String, dynamic> toJson() => {
    'n': name,
    'b': bio,
    'f': face,
    's': sounds,
    'v': vibration,
    'rh': ringForHidden, // 'r' was the old setting, off by default
    'ss': shareSeen,
    'fp': fingerprint,
    'an': autoNight,
    'd': dark,
    'l': look,
    'e': emojis,
  };
  factory Profile.fromJson(Map<String, dynamic> j) => Profile(
    name: j['n'],
    bio: j['b'],
    face: j['f'],
    sounds: j['s'],
    vibration: j['v'] ?? true,
    ringForHidden: j['rh'] ?? true,
    shareSeen: j['ss'] ?? false,
    fingerprint: j['fp'] ?? false,
    autoNight: j['an'] ?? false,
    dark: j['d'] ?? false,
    look: j['l'],
    emojis: [...?(j['e'] as List?)?.cast<String>()],
  );
}

/// Nudges, one after the other from the same person, belong
/// together. Every run is oldest first; without [merge] each is alone. One
/// with a reaction keeps its place, so nothing said about it is lost.
List<List<Message>> messageRuns(List<Message> messages, {required bool merge}) {
  final runs = <List<Message>>[];
  for (final m in messages) {
    final before = runs.lastOrNull?.last;
    final joins =
        merge &&
        before != null &&
        m.kind == MsgKind.nudge &&
        before.kind == MsgKind.nudge &&
        m.mine == before.mine &&
        before.myReaction == null &&
        before.theirReaction == null;
    joins ? runs.last.add(m) : runs.add([m]);
  }
  return runs;
}

/// "Last seen 20 mins ago".
String lastSeenText(DateTime at, DateTime now) =>
    'Last seen ${agoText(at, now)}';

/// "20 mins ago".
String agoText(DateTime at, DateTime now) {
  final min = now.difference(at).inMinutes;
  if (min < 1) return 'just now';
  if (min < 60) return '$min ${min == 1 ? 'min' : 'mins'} ago';
  final hours = min ~/ 60;
  if (hours < 24) return '$hours ${hours == 1 ? 'hr' : 'hrs'} ago';
  final days = hours ~/ 24;
  if (days < 7) return '$days ${days == 1 ? 'day' : 'days'} ago';
  if (days < 30) {
    return '${days ~/ 7} ${days < 14 ? 'week' : 'weeks'} ago';
  }
  return 'a while ago';
}
