import 'protocol.dart';

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import 'ageing.dart';
import 'crypto.dart' show IdCard;
import 'identity.dart';

/// What a group is called until its first list is here.
const newGroup = 'New group';

/// In order of what they may do. Somebody who is [gone] stays on the list, so
/// that an old list cannot bring them back, and their words keep a name.
enum Role { gone, member, owner }

/// Somebody in a group, by the ID they have in this group only.
class Member {
  final String id;

  /// The keys behind [id]. Not there for somebody who was out before this phone
  /// came in.
  IdCard? card;
  String name;
  // Only this member's authenticated updates advance the local counter.
  int nameVersion = 0;
  bool faceUpdated = false;
  Role role;

  /// Goes up with every change of [role]. The higher one counts.
  int rev;

  /// Join time, for display order only.
  final int at;

  Map<String, dynamic>? admission;

  /// A drawn picture. Photos stay between friends.
  String? face;
  // Local only. Never serialised into a membership list.
  String? told, proof, entryTicket;
  bool verified = false, verifiedMe = false;
  DateTime? verifiedAt;
  DateTime? lastSeen;

  Member(
    this.id, {
    this.card,
    this.name = newFriend,
    this.role = Role.member,
    this.rev = 1,
    required this.at,
    this.face,
  });

  bool get isIn => role != Role.gone;

  /// [all] is for this phone. Of somebody who is out, others only need to know
  /// that. Those who met them have the name, and nobody new has to hear it.
  Map<String, dynamic> toJson({bool all = false}) => {
    // The ID follows from the card.
    if (card case final c? when isIn || all) 'c': '$c' else 'id': id,
    if (isIn || all) 'n': name,
    if (all) ...{
      if (nameVersion > 0) 'nv': nameVersion,
      if (faceUpdated) 'fu': true,
      'admission': ?admission,
      'entryTicket': ?entryTicket,
      'proof': ?proof,
      if (verified) 'verified': true,
      if (verifiedMe) 'vm': true,
      'va': ?verifiedAt?.millisecondsSinceEpoch,
    },
    if (all) 'told': ?told,
    if (all) 'ls': ?lastSeen?.millisecondsSinceEpoch,
    'r': role.index,
    'v': rev,
    'at': at,
    if (isIn || all) ...{'f': ?face},
  };

  factory Member.local(Map<String, dynamic> j) => Member.fromJson(j)
    ..nameVersion = j['nv'] ?? 0
    ..faceUpdated = j['fu'] == true
    ..told = j['told']
    ..lastSeen = j['ls'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(j['ls'])
    ..verified = j['verified'] == true
    ..verifiedMe = j['vm'] == true
    ..verifiedAt = j['va'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(j['va'])
    ..entryTicket = j['entryTicket']
    ..admission = j['admission']
    ..proof = j['proof'];

  /// Throws when it is not one.
  factory Member.fromJson(Map<String, dynamic> j) {
    final rev = j['v'] as int, at = j['at'] as int;
    final card = j['c'] == null ? null : IdCard.read(j['c']);
    final id = card?.id ?? j['id'] as String;
    if (j['c'] != null && card == null ||
        !Invite.isValidId(id) ||
        rev < 1 ||
        rev > 1 << 40 ||
        at < 0 ||
        (j['f'] != null && (j['f'] as String).length > 64)) {
      throw const FormatException('Not a member');
    }
    return Member(
      id,
      card: card,
      name: cleanName(j['n'] as String?),
      role: Role.values[j['r'] as int],
      rev: rev,
      at: at,
      face: j['f'] as String?,
    );
  }
}

/// Something every member has to get, and who did not yet.
class Outgoing {
  final String id;

  /// Null for a message, which is in the chat itself.
  final Map<String, dynamic>? words;
  final Set<String> to;

  /// Who has it waiting on the server, and since when, and may not be able to
  /// use it. If they started as well, they may go on from there, and then it
  /// goes out once more. See [Talk].
  final Map<String, int> unsure;
  Outgoing(this.id, this.words, this.to, [Map<String, int>? unsure])
    : unsure = unsure ?? {};

  /// Longer than the server keeps mail.
  static const patience = Duration(days: 4);

  /// Somebody is out. This phone has no other reason to stay reachable.
  bool get isFarewell => words?['o'] == 'bye' || words?['o'] == 'out';
}

/// Who is in a group and what it is called. There is no server list: every
/// phone keeps this one, and writes to each member through the ratchet it has
/// with them.
///
/// Only the owner advances the snapshot revision. A departure is final
/// for that group identity, even before the owner has seen it.
class Group {
  int revision;
  // A transport callback can run while an admission is being persisted.
  String? admitting;
  // Start of the current ownership term. Its signed handoff names the
  // preceding term, so a returning member can verify each change in order.
  int term = 0;
  bool conflict = false;
  Map<String, dynamic>? gap;
  bool get paused => conflict || gap != null;
  void remember(Map<String, dynamic> record) {
    transfers.add(record);
    if (transfers.length > most) transfers.removeAt(0);
  }

  final Map<String, String> departures = {};
  final List<Map<String, dynamic>> transfers = [];

  // The original, authenticated handoff may expire in the relay before the
  // successor reconnects. Keep one copy until the next owner snapshot.
  Map<String, dynamic>? handoff;

  static const most = 32;

  /// The ID of this phone in this group. Empty while waiting to be let in.
  String me;
  String name;
  int nameRev;
  final Map<String, Member> members;

  int removals;

  /// How many hours messages stay here. Zero keeps them.
  int life, lifeRev;

  /// The mailbox of the link this phone wants to join with.
  String? joining;

  /// The link this phone came in with, so that opening it again finds the chat.
  final String? cameBy;

  /// The link that lets anybody in, for as long as this phone is the owner.
  String? link;
  bool review = false;

  // Only persisted locally. No direct contact IDs or tickets go into list().
  // This mailbox is separate from every copyable group link.
  String? directLink;
  final Map<String, String> invitees = {};
  String? ticket, invitedBy;

  void clearPublicLink() {
    link = null;
    review = false;
    requests.removeWhere((_, m) => m.admission?['ticket'] == null);
    declined.clear();
  }

  final Map<String, Member> requests = {};
  final Set<String> declined = {};

  void clearLink() {
    directLink = null;
    invitees.clear();
    clearPublicLink();
    requests.clear();
  }

  final List<Outgoing> outbox;

  /// The newest message of yours that the server has for each of them.
  final Map<String, String> sentLast = {};

  /// What others wrote here, by message: the message digest. Members compare it,
  /// so that nobody can write different things to different people.
  final Map<String, String> prints = {};
  static const _mostPrints = 64;

  /// The newest of [prints] that everybody who is here should have as well.
  final List<String> shared = [];

  void heard(String id, String print, {required bool byAll}) {
    prints[id] = print;
    if (prints.length > _mostPrints) prints.remove(prints.keys.first);
    if (!byAll) return;
    shared.add(id);
    if (shared.length > maxHeard) shared.removeAt(0);
  }

  /// The [everybody] that was the same on somebody else's phone.
  String? compared;

  /// Who is in, without their keys: those change every week, and everybody says
  /// so themself.
  String get everybody =>
      '${sha256.convert(utf8.encode([for (final m in _byId) '${m.id}${m.role.index}'].join()))}'
          .substring(0, 16);

  Group({
    this.me = '',
    this.revision = 1,
    this.name = '',
    this.nameRev = 1,
    this.removals = 1,
    this.life = 24,
    this.lifeRev = 1,
    Map<String, Member>? members,
    this.joining,
    this.cameBy,
    this.link,
    this.compared,
    List<Outgoing>? outbox,
  }) : members = members ?? {},
       outbox = outbox ?? [];

  static const longestName = 40;
  static String cleanTitle(String? raw) {
    final name = (raw ?? '')
        .replaceAll(
          RegExp(r'[\s\u0000-\u001f\u200e\u200f\u202a-\u202e\u2066-\u2069]+'),
          ' ',
        )
        .trim();
    return String.fromCharCodes(name.runes.take(longestName));
  }

  Member? get myself => members[me];
  bool get isIn => joining == null && (myself?.isIn ?? false);
  bool get isOwner => !paused && isIn && owner?.id == me;
  Member? get owner =>
      members.values.where((m) => m.role == Role.owner).singleOrNull;

  List<Member> get people => members.values.where((m) => m.isIn).toList()
    ..sort(
      (a, b) => a.role != b.role
          ? b.role.index - a.role.index
          : a.at != b.at
          ? a.at.compareTo(b.at)
          : a.id.compareTo(b.id),
    );

  Iterable<Member> get others => people.where((m) => m.id != me);
  bool get full => people.length >= most;

  bool mayChange(Member m) =>
      isOwner &&
      identical(members[m.id], m) &&
      m.role == Role.member &&
      m.id != me;

  /// The same on two phones that agree on everything.
  String get stamp {
    final all = people..sort((a, b) => a.id.compareTo(b.id));
    final text = jsonEncode([
      revision,
      name,
      nameRev,
      removals,
      life,
      lifeRev,
      for (final m in all) [m.id, m.role.index, m.rev],
    ]);
    return '${sha256.convert(utf8.encode(text))}'.substring(0, 16);
  }

  static List<int> _known(Member m) =>
      sha256.convert(utf8.encode('${m.id}\n${m.at}\n${m.role.index}\n')).bytes;

  List<Member> get _byId => people..sort((a, b) => a.id.compareTo(b.id));

  /// About the IDs and the lasting keys of everybody who is in. The owner with
  /// a changed app can give two members different lists, and sit between them.
  /// Then this is not the same on their phones.
  Uint8List get _proof => Uint8List.fromList(
    sha256.convert([
      ...utf8.encode('nudge-group-code-v15\n'),
      for (final m in _byId) ..._known(m),
    ]).bytes,
  );

  /// To read out: twelve times five digits. Long enough that the owner cannot
  /// try keys until two different lists have the same one.
  String get code {
    final p = sha512.convert(_proof).bytes;
    return [
      for (var i = 0; i < 48; i += 4)
        '${(p[i] << 24 | p[i + 1] << 16 | p[i + 2] << 8 | p[i + 3]) % 100000}'
            .padLeft(5, '0'),
    ].join(' ');
  }

  static const _codeTag = 'nudge-group-v15:';

  /// To scan. After the proof comes a bit of everybody, which only helps to
  /// say who is not the same.
  String get scanCode =>
      '$_codeTag${base64Url.encode([..._proof, for (final m in _byId) ..._known(m).take(4)])}';

  /// Compares with what [scanCode] was on another phone. Null when it is no
  /// such code. Otherwise the members that the other phone does not have like
  /// this, and how many it has that are not here.
  ({bool same, List<Member> here, int there})? compare(String scanned) {
    if (!scanned.startsWith(_codeTag)) return null;
    final List<int> all;
    try {
      all = base64Url.decode(scanned.substring(_codeTag.length));
    } on FormatException {
      return null;
    }
    if (all.length < 36 || all.length % 4 != 0) return null;
    String bit(Iterable<int> b) => b.join(',');
    final theirs = {
      for (var i = 32; i < all.length; i += 4) bit(all.sublist(i, i + 4)),
    };
    final mine = {for (final m in _byId) bit(_known(m).take(4)): m};
    return (
      same: bit(all.take(32)) == bit(_proof),
      here: [
        for (final MapEntry(:key, :value) in mine.entries)
          if (!theirs.contains(key)) value,
      ],
      there: theirs.where((t) => !mine.containsKey(t)).length,
    );
  }

  /// How many who are out a list still names, so that it fits in one message.
  static const _mostGone = 80;

  /// A complete snapshot. A late recipient may skip intermediate revisions.
  Map<String, dynamic> list() => {
    'rev': revision,
    'o': 'list',
    'n': name,
    'nr': nameRev,
    'pairs': 1,
    'term': term,
    'sr': removals,
    'lh': life,
    'lv': lifeRev,
    'm': [
      for (final m in people) m.toJson(),
      for (final m
          in members.values
              .where((m) => !m.isIn)
              .toList()
              .reversed
              .take(_mostGone))
        m.toJson(),
    ],
  };

  void change(Member m, Role role) {
    m
      ..role = role
      ..rev += 1;
  }

  /// Only the link may bootstrap a group. After that the authenticated
  /// pairwise sender must be the current owner. Validate before mutation.
  bool take(String from, Map<String, dynamic> list, {String? successor}) {
    final first = myself == null;
    if (first ? from != joining : !isIn || owner?.id != from) return false;
    final next = list['rev'];
    if (next is! int ||
        next < 1 ||
        next > 1 << 40 ||
        !first && next <= revision) {
      return false;
    }
    final epoch = list['term'];
    if (list['pairs'] != 1 ||
        epoch is! int ||
        epoch < 0 ||
        epoch > next ||
        conflict ||
        (!first && epoch != (successor == null ? term : next))) {
      return false;
    }
    final sr = list['sr'] as int;
    final hours = list['lh'] as int, lr = list['lv'] as int;
    final title = cleanTitle(list['n'] as String), nr = list['nr'] as int;
    if (title.isEmpty ||
        !lifetimes.contains(hours) ||
        [sr, lr, nr].any((n) => n < 1 || n > 1 << 40)) {
      return false;
    }
    if (!first &&
        (sr < removals ||
            nr < nameRev ||
            lr < lifeRev ||
            nr == nameRev && title != name ||
            lr == lifeRev && hours != life)) {
      return false;
    }
    final raw = list['m'] as List;
    if (raw.length > most + _mostGone) return false;
    final all = [for (final j in raw) Member.fromJson(j)];
    final current = all.where((m) => m.isIn).toList();
    final authority = current.where((m) => m.role == Role.owner).singleOrNull;
    final ids = {for (final m in current) m.id};
    if (authority == null ||
        !ids.contains(me) ||
        current.length > most ||
        {for (final m in all) m.id}.length != all.length ||
        current.any(
          (m) =>
              m.card == null ||
              !first &&
                  members[m.id]?.isIn == false &&
                  !departures.containsKey(m.id),
        ) ||
        (first ? authority.id == me : authority.id != (successor ?? from)) ||
        (successor != null && !ids.contains(from))) {
      return false;
    }
    if (!first && people.any((m) => !ids.contains(m.id)) && sr <= removals) {
      return false;
    }
    for (final mine in people) {
      if (!ids.contains(mine.id)) change(mine, Role.gone);
    }
    for (final m in all) {
      final mine = members[m.id];
      if (mine == null) {
        if (!m.isIn) {
          m.name = newFriend;
          m.face = null;
          m.card = null;
        }
        members[m.id] = m;
      } else {
        // A signed departure can arrive before the owner's next snapshot.
        if (mine.isIn || !m.isIn) {
          mine
            ..role = m.role
            ..rev = m.rev;
        }
        if (mine.nameVersion == 0 && mine.name == newFriend) mine.name = m.name;
        mine.card ??= m.card;
        if (!mine.faceUpdated) mine.face ??= m.face;
      }
    }
    name = title;
    nameRev = nr;
    life = hours;
    lifeRev = lr;

    term = epoch;
    removals = sr;
    handoff = null;
    revision = next;
    return true;
  }

  bool leave(String id) {
    final m = members[id];
    if (m == null || !m.isIn) return false;
    change(m, Role.gone);
    return true;
  }

  Map<String, dynamic> toJson() => {
    'me': me,
    'rev': revision,
    if (conflict) 'conflict': true,
    'gap': ?gap,
    'handoff': ?handoff,
    if (transfers.isNotEmpty) 'transfers': transfers,
    if (departures.isNotEmpty) 'departures': departures,
    'n': name,
    'nr': nameRev,
    'pairs': 1,
    'term': term,
    'sr': removals,
    'lh': life,
    'lv': lifeRev,
    'm': [for (final m in members.values) m.toJson(all: true)],
    'j': ?joining,
    'cb': ?cameBy,
    'l': ?link,
    'directLink': ?directLink,
    if (invitees.isNotEmpty) 'invitees': Map.of(invitees),
    'ticket': ?ticket,
    'invitedBy': ?invitedBy,
    if (review) 'review': true,
    if (requests.isNotEmpty)
      'requests': [for (final m in requests.values) m.toJson(all: true)],
    if (declined.isNotEmpty) 'declined': declined.toList(),
    'cc': ?compared,
    if (sentLast.keys.any((id) => members[id]?.isIn ?? false))
      'sl': {
        for (final MapEntry(:key, :value) in sentLast.entries)
          if (members[key]?.isIn ?? false) key: value,
      },
    if (prints.isNotEmpty) 'pr': prints,
    if (shared.isNotEmpty) 'sh': shared,
    if (outbox.isNotEmpty)
      'o': [
        for (final o in outbox)
          {
            'id': o.id,
            'w': ?o.words,
            'to': [...o.to],
            if (o.unsure.isNotEmpty) 'u': o.unsure,
          },
      ],
  };
  factory Group.fromJson(Map<String, dynamic> j) =>
      Group(
          me: j['me'],
          revision: j['rev'] ?? 1,
          name: j['n'],
          nameRev: j['nr'],
          members: {
            for (final m in (j['m'] as List).map((m) => Member.local(m)))
              m.id: m,
          },
          joining: j['j'],
          removals: j['sr'] ?? 1,
          life: j['lh'] ?? 0,
          lifeRev: j['lv'] ?? 1,
          cameBy: j['cb'],
          link: j['l'],
          compared: j['cc'],
          outbox: [
            for (final o in j['o'] as List? ?? const [])
              Outgoing(
                o['id'],
                o['w'],
                Set<String>.from(o['to']),
                o['u'] == null ? null : Map<String, int>.from(o['u']),
              ),
          ],
        )
        ..term = j['term'] ?? 0
        ..conflict = j['conflict'] == true || j['pairs'] != 1
        ..gap = j['gap']
        ..handoff = j['handoff']
        ..directLink = j['directLink']
        ..invitees.addAll(Map<String, String>.from(j['invitees'] ?? const {}))
        ..ticket = j['ticket']
        ..invitedBy = j['invitedBy']
        ..review = j['review'] == true
        ..requests.addEntries(
          (j['requests'] as List? ?? const []).map((raw) {
            final m = Member.local(raw);
            return MapEntry(m.id, m);
          }),
        )
        ..declined.addAll(List<String>.from(j['declined'] ?? const []))
        ..sentLast.addAll(Map.from(j['sl'] ?? const {}))
        ..transfers.addAll(
          List<Map<String, dynamic>>.from(j['transfers'] ?? const []),
        )
        ..departures.addAll(
          Map<String, String>.from(j['departures'] ?? const {}),
        )
        ..prints.addAll(Map.from(j['pr'] ?? const {}))
        ..shared.addAll(List.from(j['sh'] ?? const []));
}

/// IDs of messages in a group say who wrote them. Otherwise a member could
/// send something under the ID of a message that is not here yet.
String groupMessageId(String from, [String? random]) {
  final r = random ?? newId().substring(0, 16);
  return '$r${sha256.convert(utf8.encode('nudge-group-v1\n$from\n$r'))}'
      .substring(0, 32);
}

bool wroteIt(String from, String id) =>
    id.length == 32 && groupMessageId(from, id.substring(0, 16)) == id;

/// Words between members that are no message. Null when it is something else.
Map<String, dynamic>? groupWords(List<int> plain) {
  try {
    final j = jsonDecode(utf8.decode(plain));
    return j is Map<String, dynamic> &&
            j['k'] == 'pairs' &&
            j['v'] == wireVersion
        ? j
        : null;
  } on FormatException {
    return null;
  }
}
