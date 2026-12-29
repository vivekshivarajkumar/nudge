import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'crypto.dart';
import 'identity.dart';
import 'ratchet.dart';

/// Keys that open a mailbox: 16 bytes, as text in links and in headers.
final keyShape = RegExp(r'^[A-Za-z0-9_-]{22}$');
String keyText(List<int> key) => base64UrlEncode(key).substring(0, 22);
Uint8List keyBytes(String key) => base64Url.decode('$key==');

/// Initial access to one endpoint, from its own random invitation secret.
String groupDoor(Uint8List secret, String id) => keyText(
  Hmac(
    sha256,
    secret,
  ).convert(utf8.encode('nudge-group-door-v2:$id')).bytes.sublist(0, 16),
);

/// What this phone needs to write to somebody.
class Contact {
  /// The key to their mailbox. They say it again in every packet.
  String? door;

  /// One that came with a start in their name, which may not be from them.
  String? hinted;

  /// What their ID stands for. Null until it was fetched, after a link.
  IdCard? card;

  /// From a link or the owner, for starting a ratchet with them: which public
  /// key has to be waiting in their mailbox, and a secret that goes with it.
  Uint8List? print, secret;

  /// What only counts once it is certain that it was them, and with which
  /// start it came.
  final List<(String, Uint8List)> held;
  Contact({
    this.door,
    this.card,
    this.print,
    this.secret,
    List<(String, Uint8List)>? held,
  }) : held = held ?? [];
  static const mostHeld = 20;

  Map<String, dynamic> toJson() => {
    'd': ?door,
    if (card case final c?) 'c': '$c',
    if (print case final p?) 'p': base64Encode(p),
    if (secret case final s?) 's': base64Encode(s),
    if (held.isNotEmpty)
      'h': [
        for (final (start, words) in held) [start, base64Encode(words)],
      ],
  };
  factory Contact.fromJson(Map<String, dynamic> j) => Contact(
    door: j['d'],
    card: IdCard.read(j['c']),
    print: j['p'] == null ? null : base64Decode(j['p']),
    secret: j['s'] == null ? null : base64Decode(j['s']),
    held: [
      for (final [start, words] in j['h'] as List? ?? const [])
        (start as String, base64Decode(words as String)),
    ],
  );
}

/// This phone towards one friend or one group peer: a key pair, an ID and a mailbox
/// on the server that have nothing to do with the others. The server is never
/// told that two of them belong together, and neither is anybody else.
///
/// Every invite link is a new one. The first person who uses it keeps it.
class Mailbox {
  final Account account;
  final Uint8List _seed;

  /// Who writes to it, by ID.
  final Map<String, Contact> people;

  /// The chat of the group it is for.
  final String? group;

  /// Only for coming into [group]: for one person ([once]) or for anybody.
  final bool link, once;

  /// What an invitation is about: a public key that waits in the mailbox, and
  /// the secret in the link. A group pair keeps its own offer for renewal.
  ({Uint8List public, Uint8List secret})? offer;
  Uint8List? secret;

  /// Each pair renews its own waiting key. There is
  /// another one every week. When this one was made, if not with the mailbox,
  /// and those from before, with when they went.
  int? offerAt;
  final List<({Uint8List public, Uint8List secret, int until})> past;
  static const keyLife = Duration(days: 7);

  /// Longer than the server keeps mail. Then nobody needs them.
  static const pastLife = Duration(days: 4);

  /// The newest first.
  List<({Uint8List public, Uint8List secret})> get offers => [
    ?offer,
    for (final p in past) (public: p.public, secret: p.secret),
  ];

  /// Whether anything changed. Only for a group.
  bool renew(int now) {
    final had = past.length;
    past.removeWhere((p) => p.until < now);
    final old = offer;
    if (old == null || now - (offerAt ?? made) < keyLife.inMilliseconds) {
      return past.length != had;
    }
    past.insert(0, (
      public: old.public,
      secret: old.secret,
      until: now + pastLife.inMilliseconds,
    ));
    offer = Ratchet.invitation(account);
    offerAt = now;
    return true;
  }

  // A null member on a non-link group record means local governance only.
  String? member;
  final bool request;
  String? applicant;
  int remoteEpoch;
  bool get local => group != null && member == null && !link;

  /// Another name and picture for whoever writes to it. Null for the profile.
  SeenAs? as;

  /// Whether it is shown as a code on this phone.
  bool shown;

  /// Whether the key in the link still opens it.
  bool open;

  /// The chat is over, and the server has to hear that.
  bool over;
  final int made;

  /// What the server knows about it already.
  String? told;

  Mailbox._(
    this.account,
    this._seed,
    this.people,
    this.made, {
    this.group,
    this.link = false,
    this.once = false,
    this.offer,
    this.secret,
    this.open = false,
    this.over = false,
    this.told,
    this.shown = false,
    this.as,
    this.offerAt,
    this.member,
    this.request = false,
    this.applicant,
    this.remoteEpoch = 0,
    List<({Uint8List public, Uint8List secret, int until})>? past,
  }) : past = past ?? [];

  String get id => account.id;

  /// An invite link nobody has used.
  bool get unused => group == null && people.isEmpty && !over;

  String _key(String kind) => keyText(
    Hmac(
      sha256,
      account.sessionKey,
    ).convert(utf8.encode('nudge-$kind-v2:$id')).bytes.sublist(0, 16),
  );

  /// The key in the link.
  String get openKey => group != null && !link && secret != null
      ? groupDoor(secret!, id)
      : _key('open');

  /// The key for one person. Nobody else has it, so it never has to change.
  String keyFor(String peer) => link ? openKey : _key('door:$peer');

  static String _hash(String key) => '${sha256.convert(keyBytes(key))}';

  /// What the server has to know: hashes of the keys, and the public key with
  /// the locked card of this phone.
  /// Whoever is [shut] out has no key any more.
  ({String open, List<String> keys, String offer}) doors(
    bool Function(String peer) shut,
  ) {
    final keys = [
      if (!link)
        for (final peer in people.keys)
          if (!shut(peer)) _hash(keyFor(peer)),
    ];
    return (
      open: open ? _hash(openKey) : '',
      keys: keys..sort(),
      offer: open && offer != null
          ? base64Encode(Ratchet.offered(account, offer!.public, secret!))
          : '',
    );
  }
}

/// All of them, kept encrypted on this phone.
class Mailboxes {
  final Account account;
  final SharedPreferences prefs;
  final _all = <String, Mailbox>{};
  static const _prefix = 'mailbox.';

  /// Links nobody used: the oldest stop working when there are many. Each one
  /// is a connection.
  static const mostUnused = 20;

  /// A link nobody used stops working after this, so that a link that leaked
  /// is of use to a stranger only for a while.
  static const linkLife = Duration(hours: 24);

  /// The time on this phone. Tests move it.
  static DateTime Function() clock = DateTime.now;

  Mailboxes(this.account, this.prefs) {
    for (final key in prefs.getKeys().where((k) => k.startsWith(_prefix))) {
      final Map<String, dynamic> j = jsonDecode(
        account.openLocal(prefs.getString(key)!),
      );
      final seed = base64Decode(j['seed']);
      Uint8List? get(String name) =>
          j[name] == null ? null : base64Decode(j[name]);
      final box = Mailbox._(
        account.another(seed),
        seed,
        {
          for (final MapEntry(:key, :value) in (j['people'] as Map).entries)
            key as String: Contact.fromJson(value),
        },
        j['made'],
        group: j['group'],
        link: j['link'] ?? false,
        once: j['once'] ?? false,
        offer: j['kemp'] == null
            ? null
            : (public: get('kemp')!, secret: get('kems')!),
        secret: get('secret'),
        open: j['open'] ?? false,
        over: j['over'] ?? false,
        told: j['told'],
        shown: j['shown'] ?? false,
        as: switch (j['as']) {
          [final String name, final String face, final String localId] => (
            localId: localId,
            name: name,
            face: face,
          ),
          // An existing alias belongs to this mailbox alone. Identical
          // spelling in another mailbox is never permission to merge them.
          [final String name, final String face] => (
            localId: key,
            name: name,
            face: face,
          ),
          _ => null,
        },
        member: j['member'],
        request: j['request'] == true,
        applicant: j['applicant'],
        remoteEpoch: j['ep'] ?? 0,
        offerAt: j['oa'],
        past: [
          for (final [p, s, until] in j['past'] as List? ?? const [])
            (
              public: base64Decode(p as String),
              secret: base64Decode(s as String),
              until: until as int,
            ),
        ],
      );
      if (_slot(box.id) != key) throw StateError('Incorrect mailbox');
      _all[box.id] = box;
    }
  }

  String _slot(String id) =>
      '$_prefix${Hmac(sha256, account.sessionKey).convert(ascii.encode(id))}';

  Iterable<Mailbox> get all => _all.values;
  Mailbox? operator [](String id) => _all[id];
  bool isMine(String id) => _all.containsKey(id);

  /// The one for a friend. In groups it is known by its own ID instead, as
  /// the same people can be in two of them.
  Mailbox? of(String peer) => _all.values
      .where((b) => b.group == null && !b.over && b.people.containsKey(peer))
      .firstOrNull;

  Future<void> save(Mailbox b) async {
    if (!_all.containsKey(b.id)) return; // it went meanwhile
    final value = account.sealLocal(
      jsonEncode({
        'seed': base64Encode(b._seed),
        'people': b.people.map((id, c) => MapEntry(id, c.toJson())),
        'made': b.made,
        'group': ?b.group,
        if (b.link) 'link': true,
        if (b.once) 'once': true,
        if (b.offer case final o?) ...{
          'kemp': base64Encode(o.public),
          'kems': base64Encode(o.secret),
        },
        if (b.secret case final s?) 'secret': base64Encode(s),
        if (b.open) 'open': true,
        if (b.over) 'over': true,
        'told': ?b.told,
        if (b.shown) 'shown': true,
        if (b.as case final me?) 'as': [me.name, me.face, me.localId],
        'member': ?b.member,
        if (b.request) 'request': true,
        'applicant': ?b.applicant,
        if (b.remoteEpoch > 0) 'ep': b.remoteEpoch,
        'oa': ?b.offerAt,
        if (b.past.isNotEmpty)
          'past': [
            for (final p in b.past)
              [base64Encode(p.public), base64Encode(p.secret), p.until],
          ],
      }),
    );
    if (!await prefs.setString(_slot(b.id), value)) {
      throw StateError('Could not save a mailbox');
    }
  }

  /// A new one: for an invite link, for [peer] whose link was opened, or for a
  /// [group] or a [link] into it.
  Future<Mailbox> make({
    String? peer,
    Contact? contact,
    String? group,
    String? member,
    bool request = false,
    bool link = false,
    bool once = false,
    SeenAs? as,
  }) async {
    final seed = account.fresh(32), me = account.another(seed);
    final open = peer == null && (group == null || link || member != null);
    final b = Mailbox._(
      me,
      seed,
      {if (peer != null) peer: contact ?? Contact()},
      clock().millisecondsSinceEpoch,
      group: group,
      member: member,
      request: request,
      link: link,
      once: once,
      offer: open ? Ratchet.invitation(me) : null,
      secret: open ? account.fresh(Ratchet.secretBytes) : null,
      open: open,
      as: as,
    );
    _all[b.id] = b;
    await save(b);
    return b;
  }

  /// The oldest links nobody used, when there are too many.
  List<Mailbox> get stale {
    final unused = _all.values.where((b) => b.unused && !b.shown).toList()
      ..sort((a, b) => a.made.compareTo(b.made));
    return unused.sublist(0, max(0, unused.length - mostUnused));
  }

  /// Links nobody used that are older than [linkLife]. A code shown on this
  /// phone is left alone.
  List<Mailbox> expiredAt(DateTime now) => [
    for (final b in _all.values)
      if (late(b, now.millisecondsSinceEpoch)) b,
  ];

  /// Whether something the server took at [time] came too late for link [b].
  static bool late(Mailbox b, int time) =>
      b.unused && !b.shown && time > b.made + linkLife.inMilliseconds;

  /// This phone in a group.
  Mailbox? inGroup(String chat) => _all.values
      .where((b) => b.group == chat && b.local && !b.over)
      .firstOrNull;
  Iterable<Mailbox> pairs(String chat) =>
      all.where((b) => b.group == chat && b.member != null && !b.over);
  Mailbox? pair(String chat, String member) =>
      pairs(chat).where((b) => b.member == member).singleOrNull;
  List<Mailbox> links(String chat) => [
    for (final b in _all.values)
      if (b.group == chat && b.link && !b.over) b,
  ];

  /// The server has forgotten it, so this phone can as well.
  Future<void> forget(Mailbox b) async {
    _all.remove(b.id);
    await prefs.remove(_slot(b.id));
  }
}
