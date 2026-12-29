import 'protocol.dart' show newId;
export 'protocol.dart' show newId;
import 'ageing.dart';
import 'files.dart';

import 'dart:math';

import '../faces/face.dart' show firstFace;
import '../stickers/added.dart';
import '../voice/voice.dart';
import 'groups.dart';
import 'identity.dart' show newFriend;
import 'theme.dart';
import 'tor.dart';

/// Each phone writes nickname and theme announcements locally.
enum MsgKind {
  text,
  sticker,
  nudge,
  hello,
  words,
  nick,
  voice,
  document,
  added,
  named,

  /// Into a group: `link|name`.
  invited,

  /// What happened in a group.
  event,
  theme;

  bool get localOnly => this == nick || this == theme || this == event;
}

/// Whether a message came too late to be noticed, see [Message.late].
enum Late { no, shown, news }

/// A full replacement for one author's text. The version determines order,
/// even when different connections deliver the updates in reverse.
class MessageEdit {
  final int version, elapsed;
  final String text;
  final Set<String> pending;
  MessageEdit(this.version, this.elapsed, this.text, [Set<String>? pending])
    : pending = pending ?? {};

  Map<String, dynamic> toJson() => {
    'v': version,
    't': elapsed,
    'b': text,
    if (pending.isNotEmpty) 'p': pending.toList(),
  };
  factory MessageEdit.fromJson(Map<String, dynamic> j) =>
      MessageEdit(j['v'], j['t'], j['b'], Set<String>.from(j['p'] ?? []));
}

class Message {
  final MsgKind kind;
  final String original;
  String get body => edits.lastOrNull?.text ?? original;
  static const editWindow = Duration(hours: 24);
  static const maxEdits = 10;
  List<MessageEdit> edits = const [];
  // Only the group members who were sent the original may receive its edits.
  Set<String> audience = const {};
  void addEdit(MessageEdit edit) {
    edits = [...edits, edit]..sort((a, b) => a.version.compareTo(b.version));
    saved = false;
  }

  final bool mine;

  /// When it was from, as shown: yours from when it left this phone.
  DateTime get at => _at;
  DateTime _at;
  final String id;

  /// When it was written. Yours may leave much later, see [leave].
  late final DateTime wrote;

  /// Where it belongs in the chat, in milliseconds since 1970: the moment it
  /// left the phone it was written on. Null for one that does not say so.
  /// See [Chat.put].
  int? get place => _place;
  int? _place;
  set place(int? v) => _change(_place != v, _place = v);

  /// The server has it for somebody, so its place is known to others.
  bool get out => _out;
  bool _out;
  set out(bool v) => _change(_out != v, _out = v);

  /// Whether it went through Tor, all copies of it. Null until it is out, for
  /// messages from others, and for those from before.
  bool? get tor => _tor;
  bool? _tor;
  set tor(bool? v) => _change(_tor != v, _tor = v);

  /// It came above messages that were already read, so somebody has to point
  /// at it. [Late.news] until the chat was opened.
  Late get late => _late;
  Late _late;
  set late(Late v) => _change(_late != v, _late = v);

  /// When it was last packed for the way.
  DateTime? _packed;

  /// How far a phone's clock may be off before it is not believed.
  static const slack = Duration(minutes: 10);

  /// How long a packed message keeps its time. After that it was stuck.
  static var fresh = const Duration(seconds: 20);

  /// It left while its chat was locked.
  void leftAt(int? at, int? place) {
    if (at != null) _at = DateTime.fromMillisecondsSinceEpoch(at);
    this.place = place ?? this.place;
  }

  // All recipients must get one ordering value. Once any POST is in flight,
  // another lane may not move the message, even if its own copy is stale.
  int _posting = 0;
  bool _accepted = false;

  void beginPost() {
    leave();
    _posting++;
  }

  void endPost({required bool accepted}) {
    _posting--;
    if (accepted) _accepted = true;
  }

  /// Finds [place] when this leaves the phone.
  int Function()? toPlace;

  /// Packed for the way, now. What is already out keeps its place, and so do
  /// the copies for others in a group that leave together.
  void leave() {
    final now = DateTime.now();
    if (out || _posting > 0 || _accepted || isLine || toPlace == null) return;
    if (_packed case final t? when now.difference(t).abs() < fresh) return;
    place = toPlace!();
    _packed = now;
    _at = now;
  }

  /// The id of the message this one answers.
  final String? reply;

  /// Who wrote it, in a group.
  String? from;

  /// In a group, as long as it is not certain that it was [from]: which start
  /// it came with. See [Ratchet.doubt].
  String? get doubt => _doubt;
  String? _doubt;
  set doubt(String? v) => _change(_doubt != v, _doubt = v);

  /// Display choice for this copy only. Never included in a sent message.
  bool get blurred => _blurred;
  bool _blurred;
  set blurred(bool value) => _change(_blurred != value, _blurred = value);

  /// Emojis of the others in a group, by who put them there.
  Map<String, String> get reactions => _reactions;
  Map<String, String> _reactions;
  set reactions(Map<String, String> v) => _change(true, _reactions = v);

  /// Emojis put on it, by you and by them.
  String? get myReaction => _myReaction;
  String? get theirReaction => _theirReaction;
  String? _myReaction, _theirReaction;
  set myReaction(String? v) => _change(_myReaction != v, _myReaction = v);
  set theirReaction(String? v) =>
      _change(_theirReaction != v, _theirReaction = v);

  /// The note that tells them yours, until the server has it.
  String? get reactNote => _reactNote;
  String? _reactNote;
  set reactNote(String? v) => _change(_reactNote != v, _reactNote = v);

  /// The server has it. Always true for messages from others.
  bool get sent => _sent;
  bool _sent;
  set sent(bool v) => _change(_sent != v, _sent = v);

  /// It is on your friend's phone.
  bool get delivered => _delivered;
  bool _delivered;
  set delivered(bool v) => _change(_delivered != v, _delivered = v);

  /// Your friend has seen it.
  bool get read => _read;
  bool _read;
  set read(bool v) => _change(_read != v, _read = v);

  /// How many hours it stays: theirs from when it came, yours from when the
  /// server had it. Null for ever.
  int? life;

  /// When it goes, by the clock in ageing.dart.
  int? get ends => _ends;
  int? _ends;
  set ends(int? v) => _change(_ends != v, _ends = v);

  /// Its time runs from [now]. Never longer than before.
  void lives(int now) {
    if (life case final hours?) {
      final end = now + hours * 3600000;
      if (end < (_ends ?? end + 1)) ends = end;
    }
  }

  /// Nothing changed since the chat log took it.
  bool saved = false;
  void _change(bool differs, Object? _) {
    if (differs) saved = false;
  }

  Message(
    this.kind,
    this.original, {
    required this.mine,
    DateTime? at,
    String? id,
    this.reply,
    this.from,
    this._blurred = false,
    this._reactions = const {},
    this._myReaction,
    this._theirReaction,
    this._reactNote,
    this._sent = false,
    this._delivered = false,
    this._read = false,
    this.life,
    this._ends,
    this._doubt,
    this._place,
    DateTime? wrote,
    bool? out,
    this._late = Late.no,
    this._tor,
  }) : _at = at ?? DateTime.now(),
       _out = out ?? (!mine || _sent),
       id = id ?? newId() {
    this.wrote = wrote ?? _at;
  }

  /// Local only. A view never produces a read receipt or a network message.
  int _opened = 0;
  int get opened => _opened;
  void countOpening() {
    _opened++;
    saved = false;
  }

  DocumentRef? get document =>
      kind == MsgKind.document ? DocumentRef.parse(body) : null;
  bool get exhausted {
    final limit = document?.views ?? 0;
    return limit > 0 && opened >= limit;
  }

  /// The file it needs and how many pieces that has.
  (String, int)? get file => switch (kind) {
    MsgKind.document => exhausted ? null : (id, document?.parts ?? 0),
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
    'b': original,
    if (opened > 0) 'opened': opened,
    if (edits.isNotEmpty) 'edits': [for (final e in edits) e.toJson()],
    if (audience.isNotEmpty) 'audience': audience.toList(),
    'm': mine,
    't': at.millisecondsSinceEpoch,
    'id': id,
    if (reply != null) 'q': reply,
    'fr': ?from,
    if (blurred) 'blur': true,
    if (reactions.isNotEmpty) 'es': reactions,
    'e': ?myReaction,
    'f': ?theirReaction,
    'en': ?reactNote,
    's': sent,
    if (delivered) 'd': true,
    if (read) 'r': true,
    'lf': ?life,
    'x': ?ends,
    'du': ?doubt,
    'p': ?place,
    if (wrote != at) 'w': wrote.millisecondsSinceEpoch,
    if (out && mine && !sent) 'o': true,
    if (late != Late.no) 'lt': late.index,
    'tr': ?tor,
  };
  factory Message.fromJson(Map<String, dynamic> j) =>
      Message(
          MsgKind.values.byName(j['k']),
          j['b'],
          mine: j['m'],
          at: DateTime.fromMillisecondsSinceEpoch(j['t']),
          id: j['id'],
          reply: j['q'],
          from: j['fr'],
          blurred: j['blur'] == true,
          reactions: Map<String, String>.from(j['es'] ?? const {}),
          myReaction: j['e'],
          theirReaction: j['f'],
          reactNote: j['en'],
          sent: j['s'] ?? false,
          delivered: j['d'] ?? j['r'] ?? false,
          read: j['r'] ?? false,
          life: j['lf'],
          ends: j['x'],
          doubt: j['du'],
          place: j['p'],
          wrote: j['w'] == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(j['w']),
          out: j['o'],
          late: Late.values[j['lt'] ?? 0],
          tor: j['tr'],
        )
        .._opened = j['opened'] ?? 0
        ..edits = [
          for (final e in j['edits'] ?? const []) MessageEdit.fromJson(e),
        ]
        ..audience = Set<String>.from(j['audience'] ?? const []);
}

/// The sample contacts.
const sampleNames = {
  'demo-meera': 'Shalini',
  'demo-arjun': 'Lini',
  'demo-divya': 'Shals',
};

const _sampleFaces = {
  'demo-meera': 'mochi_0',
  'demo-arjun': 'mochi_8',
  'demo-divya': 'pals_1',
};

String themeLine(Message m, Chat c, {String? name}) =>
    "${m.mine ? 'You' : c.title} changed the theme to ${name ?? m.body}";

/// What a nickname line says.
String nickLine(Message m, Chat c) => switch ((m.mine, m.body.isEmpty)) {
  (true, false) => 'You call ${c.name} ${m.body}',
  (false, false) => '${c.name} calls you ${m.body}',
  (true, true) => 'You removed the nickname',
  (false, true) => '${c.name} removed your nickname',
};

/// The only activity that people can choose to disclose. Security and
/// transport acknowledgements have no representation in this enum.
enum Activity {
  online('Online status'),
  lastSeen('Last seen'),
  typing('Typing indicators'),
  read('Read receipts'),
  delivery('Delivery receipts');

  final String label;
  const Activity(this.label);
}

enum Preference { inherit, enabled, disabled }

class Chat {
  final Map<Activity, bool> _choices = {};

  Preference choice(Activity feature) => switch (_choices[feature]) {
    true => Preference.enabled,
    false => Preference.disabled,
    null => Preference.inherit,
  };

  void choose(Activity feature, Preference value) {
    if (value == Preference.inherit) {
      _choices.remove(feature);
    } else {
      _choices[feature] = value == Preference.enabled;
    }
  }

  bool shares(Activity feature, Profile profile) =>
      _choices[feature] ?? profile.activity.contains(feature);

  Map<String, bool> get _privacy => {
    for (final e in _choices.entries) e.key.name: e.value,
  };

  void _readPrivacy(Object? values) {
    if (values is! Map) return;
    for (final f in Activity.values) {
      if (values.containsKey(f.name)) _choices[f] = values[f.name] == true;
    }
  }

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

  /// The long half of their code, once it is here and good: what it is known
  /// by. And whether they have this phone's half, or the note that brings it.
  String? proof, proofNote;
  bool toldProof;

  /// Someone new wrote first. They wait here until you accept.
  bool request;

  /// The newest message of yours that the server has. The next one names it, so
  /// that they notice when it never came.
  String? sentLast;

  /// Messages that should be here, by ID: when to say so (0 when it was said),
  /// and which message told of them.
  final Map<String, (int, String)> missing = {};
  static const mostMissing = 50;

  /// How many times something came that this chat cannot open.
  int unfit = 0;

  /// Perhaps somebody has a copy of one of the two phones. One alone may just
  /// be a fault on the way.
  bool get broken => unfit > 1;

  Map<String, dynamic> _doubts() => {
    'sl': ?sentLast,
    if (unfit > 0) 'uf': unfit,
    if (missing.isNotEmpty)
      'ms2': {
        for (final MapEntry(:key, value: (at, by)) in missing.entries)
          key: [at, by],
      },
  };
  void _doubtsFrom(Map<String, dynamic> j) {
    sentLast = j['sl'];
    unfit = j['uf'] ?? 0;
    missing.addAll({
      for (final MapEntry(:key, :value) in (j['ms2'] as Map? ?? {}).entries)
        key as String: (value[0] as int, value[1] as String),
    });
  }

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

  // Each conversation counts its own renames. Only pending recipient IDs
  // and the counter are needed to retry after reconnecting.
  int myNameVersion = 0, theirNameVersion = 0;
  String? nameChange;
  final namePending = <String>{};

  /// The profile picture of yours that they were sent.
  String? toldFace;

  /// Deleted while hidden: comes back as a normal chat.
  bool unhide;

  /// Only what the app needs to receive for a hidden chat. The rest is locked,
  /// see vault.dart. [messages] has nothing but your own on their way out.
  bool sealed = false;

  /// Who wrote last in a deleted chat, and when. Not what.
  bool? lastMine;
  DateTime? lastAt;

  /// Nudges in a row are shown as one, with how many there were.
  bool mergeNudges;

  /// When this friend was last in the app, if they share it.
  DateTime? lastSeen, lastActive;

  /// How long messages stay here, as the two of you agreed.
  final Lifetime lifetime;

  /// The same in hours, in groups as well. Zero keeps them.
  int get life => isDemo ? 0 : group?.life ?? lifetime.hours;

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
    this.proof,
    this.proofNote,
    this.toldProof = false,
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
    this.lastActive,
    this.group,
    Lifetime? lifetime,
  }) : lifetime = lifetime ?? Lifetime(lifetimes.first),
       messages = messages ?? [],
       pendingDeletes = pendingDeletes ?? {},
       seen = seen ?? [];

  /// Who a message is from, for people to read.
  String author(Message m) =>
      m.mine ? 'You' : group?.members[m.from]?.name ?? title;

  /// Whether you can write here.
  bool get open => !request && (group?.isIn ?? true) && group?.paused != true;

  Message? message(String id) =>
      messages.reversed.where((m) => m.id == id).firstOrNull;

  String get title => nick ?? name;

  /// The nickname that would be used in [m]: yours for them, or theirs for you.
  String? nickIn(Message m) => m.mine ? nick : myNick;

  bool get listed => !gone || messages.isNotEmpty;

  /// Null for a chat with one friend.
  Group? group;

  bool get isDemo => id.startsWith('demo-');

  /// One friend on another phone.
  bool get direct => !isDemo && group == null;
  Message? get last => messages.isEmpty ? null : messages.last;

  // Order --------------------------------------------------------------------
  // [messages] is in the order of [Message.place], the same on every phone.
  // Yours that nobody has yet are at the end, as they were written.

  // Lines stay where they happened.
  bool _waits(Message m) => m.mine && !m.out && !m.isLine && !isDemo;
  static int _placeOf(Message m) => m.place ?? m.at.millisecondsSinceEpoch;

  /// Whether [a] comes after [b].
  bool _after(Message a, Message b) {
    final wait = _waits(a);
    if (wait != _waits(b)) return wait;
    if (wait) return false;
    final by = _placeOf(a) - _placeOf(b);
    if (by != 0) return by > 0;
    // Without a place there is nothing the phones could agree on.
    if (a.place == null || b.place == null) return false;
    return a.id.compareTo(b.id) > 0;
  }

  /// The place of something that happens at [now]: below everything this phone
  /// has, also when a clock is wrong.
  int nextPlace(DateTime now, [Message? of]) {
    var next = now.millisecondsSinceEpoch;
    for (final m in messages.reversed) {
      if (m == of || _waits(m) && m._packed == null) continue;
      next = max(next, _placeOf(m) + 1);
      if (!_waits(m)) break;
    }
    return next;
  }

  /// Puts [m] where it belongs.
  void put(Message m) {
    var i = messages.length;
    while (i > 0 && _after(messages[i - 1], m)) {
      i--;
    }
    messages.insert(i, m);
  }

  /// The server has [m] of yours for somebody. From now on it stays there.
  void isOut(Message m, DateTime now) {
    if (m.out) return;
    // This phone's clock was wrong. The others did not believe it either.
    final most = now.add(Message.slack).millisecondsSinceEpoch;
    if (!m.isLine && (m.place == null || m.place! > most)) {
      m.place = nextPlace(now, m);
    }
    m.out = true;
    if (messages.remove(m)) put(m);
  }

  /// The newest that has its place, which may be above some that wait.
  Message? get lastPlaced =>
      messages.reversed.where((m) => !_waits(m)).firstOrNull;

  /// How much may be below a late message before it needs pointing at.
  static const _inSight = 4;

  /// [m] of theirs was just put in. Whether it is above so much that was read
  /// that nobody would see it.
  bool cameLate(Message m) {
    var theirs = 0, all = 0;
    for (final o in messages.reversed) {
      if (o == m) break;
      if (_waits(o) || o.isLine) continue;
      all++;
      if (!o.mine) theirs++;
    }
    return all - min(theirs, unread) >= _inSight;
  }

  /// Theirs that were not read yet: [unread] of them, newest first.
  Iterable<Message> get news {
    final theirs = messages.reversed.where((m) => !m.mine && !m.kind.localOnly);
    return theirs
        .where((m) => m.late == Late.news)
        .followedBy(theirs.where((m) => m.late != Late.news))
        .take(unread);
  }

  /// Your newest message they have seen.
  Message? get lastRead =>
      messages.reversed.where((m) => m.mine && m.read).firstOrNull;

  /// Your newest message on their phone.
  Message? get lastDelivered =>
      messages.reversed.where((m) => m.mine && m.delivered).firstOrNull;

  Map<String, dynamic> toJson() => {
    ...about(),
    'seen': seen,
    'ms': messages.map((m) => m.toJson()).toList(),
  };

  /// What stays readable of a hidden chat: no name, no words, no times.
  Map<String, dynamic> outside() => {
    if (_choices.isNotEmpty) 'privacy': _privacy,
    'id': id,
    if (request) 'rq': true,
    if (unread > 0) 'u': unread,
    if (pendingDeletes.isNotEmpty) 'pendingDeletes': pendingDeletes.toList(),
    'to': ?told,
    'tg': ?telling,
    'go': ?got,
    'gn': ?gotNote,
    if (myNameVersion > 0) 'mnv': myNameVersion,
    'nameChange': ?nameChange,
    if (namePending.isNotEmpty) 'np': namePending.toList(),
    'tf': ?toldFace,
    'sl': ?sentLast,
    if (unfit > 0) 'uf': unfit,
  };
  factory Chat.outside(Map<String, dynamic> j) =>
      Chat(
          j['id'],
          newFriend,
          firstFace,
          hidden: true,
          request: j['rq'] ?? false,
          unread: j['u'] ?? 0,
          pendingDeletes: Set<String>.from(j['pendingDeletes'] ?? []),
          told: j['to'],
          telling: j['tg'],
          got: j['go'],
          gotNote: j['gn'],
          toldFace: j['tf'],
        )
        ..sealed = true
        ..myNameVersion = j['mnv'] ?? 0
        ..nameChange = j['nameChange']
        ..theirNameVersion = j['tnv'] ?? 0
        ..namePending.addAll(List<String>.from(j['np'] ?? const []))
        .._readPrivacy(j['privacy'])
        .._doubtsFrom(j);

  /// The vault opened: this one goes on where [stub] was.
  void takeOver(Chat stub) {
    pendingDeletes
      ..clear()
      ..addAll(stub.pendingDeletes);
    told = stub.told;
    telling = stub.telling;
    got = stub.got;
    gotNote = stub.gotNote;
    myNameVersion = stub.myNameVersion;
    nameChange = stub.nameChange;
    namePending
      ..clear()
      ..addAll(stub.namePending);
    toldFace = stub.toldFace;
    sentLast = stub.sentLast;
    unfit = stub.unfit;
  }

  /// All but the messages.
  Map<String, dynamic> about() => {
    if (_choices.isNotEmpty) 'privacy': _privacy,
    'id': id,
    'n': name,
    if (theirNameVersion > 0) 'tnv': theirNameVersion,
    'f': face,
    'h': hidden,
    'verified': verified,
    'va': ?verifiedAt?.millisecondsSinceEpoch,
    if (verifiedMe) 'vm': true,
    if (toldVerified) 'vt': true,
    'vn': ?verifyNote,
    'pf': ?proof,
    'pn': ?proofNote,
    if (toldProof) 'pt': true,
    'pin': pinned,
    'rq': request,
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
    if (myNameVersion > 0) 'mnv': myNameVersion,
    'nameChange': ?nameChange,
    if (namePending.isNotEmpty) 'np': namePending.toList(),
    'tf': ?toldFace,
    'lm': ?lastMine,
    'la': ?lastAt?.millisecondsSinceEpoch,
    if (mergeNudges) 'mn': true,
    'ls': ?lastSeen?.millisecondsSinceEpoch,
    'active': ?lastActive?.millisecondsSinceEpoch,
    'gr': ?group?.toJson(),
    'lf': lifetime.toJson(),
    ..._doubts(),
  };
  factory Chat.fromJson(Map<String, dynamic> j) => Chat._read(j).._sort();

  void _sort() {
    // The file has them in the order they came.
    for (var i = 1; i < messages.length; i++) {
      if (!_after(messages[i - 1], messages[i])) continue;
      final all = [...messages];
      messages.clear();
      all.forEach(put);
      return;
    }
  }

  factory Chat._read(Map<String, dynamic> j) =>
      Chat(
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
          proof: j['pf'],
          proofNote: j['pn'],
          toldProof: j['pt'] == true,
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
          lastActive: j['active'] == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(j['active']),
          lastSeen: j['ls'] == null
              ? null
              : DateTime.fromMillisecondsSinceEpoch(j['ls']),
          group: j['gr'] == null ? null : Group.fromJson(j['gr']),
          lifetime: Lifetime.fromJson(j['lf']),
          messages: [for (final m in j['ms']) Message.fromJson(m)],
        )
        ..myNameVersion = j['mnv'] ?? 0
        ..nameChange = j['nameChange']
        ..theirNameVersion = j['tnv'] ?? 0
        ..namePending.addAll(List<String>.from(j['np'] ?? const []))
        .._readPrivacy(j['privacy'])
        .._doubtsFrom(j);
}

class Profile {
  String name, face;
  bool sounds, vibration, ringForHidden;

  final Set<Activity> activity = {};
  int defaultHours = 24;

  bool get shareSeen => activity.contains(Activity.read);
  set shareSeen(bool value) => setDefault(Activity.read, value);

  void setDefault(Activity f, bool enabled) {
    enabled ? activity.add(f) : activity.remove(f);
  }

  /// Notifications say that something came, not what or from whom.
  bool hideNames;

  /// Everything goes through Tor, see road.dart. From the start, where the app
  /// has it.
  bool hideAddress;

  /// A fingerprint opens hidden chats, besides the pattern.
  bool fingerprint;

  /// The colour of Bubble, by its place in [looks].
  int look;

  /// The look in use, by its [LookKit.family].
  String style;

  bool darkMode;

  /// Last used first.
  List<String> emojis;

  /// Switches above the invite that you turned on or swiped away.
  Set<String> swiped;

  Profile({
    this.name = '',
    this.face = Brand.avatar,
    this.sounds = true,
    this.vibration = true,
    this.ringForHidden = true,
    this.hideNames = false,
    bool? hideAddress,
    this.fingerprint = false,
    int? look,
    this.style = 'bubble',
    this.darkMode = false,
    this.emojis = const [],
    Set<String>? swiped,
  }) : hideAddress = hideAddress ?? Tor.here,
       look = look ?? looks.indexOf(dusk),
       swiped = swiped ?? {};

  Map<String, dynamic> toJson() => {
    'n': name,
    'f': face,
    's': sounds,
    'v': vibration,
    'rh': ringForHidden, // 'r' was the old setting, off by default
    'activity': [for (final f in activity) f.name],
    'hours': defaultHours,
    'hn': hideNames,
    'ha': hideAddress,
    'fp': fingerprint,
    'l': look,
    'k': style,
    'sh': darkMode ? 'dark' : 'light',
    'e': emojis,
    'sw': swiped.toList(),
  };
  factory Profile.fromJson(Map<String, dynamic> j) =>
      Profile(
          name: j['n'],
          face: j['f'],
          sounds: j['s'],
          vibration: j['v'] ?? true,
          ringForHidden: j['rh'] ?? true,
          hideNames: j['hn'] ?? false,
          hideAddress: j['ha'],
          fingerprint: j['fp'] ?? false,
          look: j['l'],
          style: '${j['k'] ?? 'bubble'}'.split('-').first,
          darkMode: j['sh'] == 'dark',
          emojis: [...?(j['e'] as List?)?.cast<String>()],
          swiped: {...?(j['sw'] as List?)?.cast<String>()},
        )
        ..defaultHours = lifetimes.contains(j['hours']) ? j['hours'] : 24
        ..activity.addAll(
          Activity.values.where(
            (f) =>
                j['activity'] is List &&
                (j['activity'] as List).contains(f.name),
          ),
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
        m.from == before.from &&
        before.reactions.isEmpty &&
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
