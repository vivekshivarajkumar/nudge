part of 'store.dart';

/// Groups: who is in, and getting every word to each of them. The rules are in
/// groups.dart.
extension GroupStore on Store {
  Iterable<Chat> get _groups => _chats.where((c) => c.group != null);

  /// The group where this phone goes by the ID [me].
  Chat? _groupAs(String me) =>
      _groups.where((c) => c.group!.me == me).firstOrNull;

  /// Everybody a group hears from. They are no friends outside of it.
  Set<String> get _fellows => {
    for (final c in _groups) ...[
      ?c.group!.joining,
      if (c.group!.isIn)
        for (final m in c.group!.others) m.id,
      for (final o in c.group!.outbox) ...o.to,
    ],
  };

  /// A photo stays between friends: a drawn picture travels, or none.
  String? _drawn(Chat c) => _drawnOnly(_me(c).face);
  static String? _drawnOnly(String face) => face.contains('|') ? null : face;

  // Making, joining and leaving ----------------------------------------------

  /// Null when the server cannot do groups.
  Future<Chat?> createGroup(
    String title,
    Iterable<Chat> friends, {
    SeenAs? as,
  }) async {
    final name = Group.cleanTitle(title);
    if (name.isEmpty) return null;
    final id = 'g${newId()}';
    final key = account.fresh(16);
    final me = await transport?.enterGroup(id, key: key, as: as);
    if (me == null) return null;
    final c = Chat(
      id,
      name,
      friendFace(id),
      group: Group(
        me: me.card.id,
        name: name,
        life: profile.defaultHours,
        key: key,
        members: {
          me.card.id: Member(
            me.card.id,
            card: me.card,
            name: as?.name ?? profile.name,
            role: Role.owner,
            at: DateTime.now().millisecondsSinceEpoch,
            print: me.print,
            face: _drawnOnly(as?.face ?? profile.face),
          ),
        },
      ),
    );
    _chats.add(c);
    _line(c, 'You made this group');
    await _commit();
    for (final f in friends) {
      await inviteToGroup(c, f);
    }
    return c;
  }

  /// A direct invitation always identifies the sender of the private chat.
  /// A custom identity stays separate even if its name matches Profile.
  bool canInviteDirectly(Chat friend, {Chat? group, SeenAs? creatingAs}) {
    if (!friend.direct ||
        friend.request ||
        chatById(friend.id) != friend ||
        transport?.reaches(friend.id) != true) {
      return false;
    }
    if (group == null) return seenAs(friend) == creatingAs;
    final g = group.group;
    if (g == null ||
        !g.isOwner ||
        g.full ||
        chatById(group.id) != group ||
        transport?.groupIdentity(group.id)?.id != g.me) {
      return false;
    }
    final me = _me(group);
    return seenAs(friend) == seenAs(group) &&
        g.myself?.name == me.name &&
        g.myself?.face == _drawnOnly(me.face);
  }

  /// Only matching identities may use the existing private conversation.
  Future<bool> inviteToGroup(Chat c, Chat friend) async {
    if (!canInviteDirectly(friend, group: c)) return false;
    final line = transport!;
    final identity = _me(c);
    final made = await line.groupLink(c.id, once: true);
    if (made == null) return false;
    if (line != transport ||
        identity != _me(c) ||
        !canInviteDirectly(friend, group: c)) {
      await line.dropLinks(c.id, only: made.id);
      return false;
    }
    final link = made.on(server?.host).link;
    _send(friend, Message(MsgKind.invited, '$link|${c.name}', mine: true));
    return true;
  }

  /// The link anybody can come in with. Null without a connection.
  Future<String?> groupLink(Chat c, {bool review = true}) async {
    final g = c.group;
    if (g == null || !g.isOwner || g.full) return null;
    if (g.link != null) return g.link;
    final made = await transport?.groupLink(c.id, once: false);
    if (made == null || !g.isOwner) return null;
    g.review = review;
    g.link = made.on(server?.host).link;
    await _commit();
    return g.link;
  }

  /// The old link stops working at once.
  Future<void> resetGroupLink(Chat c) async {
    if (c.group?.isOwner != true) return;
    final old = Invite.parse(c.group?.link ?? '');
    c.group?.clearLink();
    if (old != null) await transport?.dropLinks(c.id, only: old.id);
    await _commit();
  }

  /// Whether [joinGroup] only goes back to a group you know.
  bool inBy(Invite invite) => _groups.any(
    (c) =>
        c.group!.cameBy == invite.id &&
        (c.group!.isIn || c.group!.joining != null),
  );

  /// The group this link was opened for before, or a new one that waits to be
  /// let in. Null when the server cannot do groups.
  Future<Chat?> joinGroup(Invite invite, [String? title, SeenAs? as]) async {
    if (!invite.group || !Invite.isValidId(invite.id) || isMine(invite.id)) {
      return null;
    }
    for (final c in _groups) {
      if (c.group!.cameBy != invite.id) continue;
      if (!c.group!.isIn && c.group!.joining == null) break; // left since then
      _relist(c);
      await _commit();
      return c;
    }
    final id = 'g${newId()}';
    final me = await transport?.enterGroup(id, as: as);
    if (me == null) return null;
    final name = Group.cleanTitle(title);
    final c = Chat(
      id,
      name.isEmpty ? newGroup : name,
      friendFace(id),
      group: Group(me: me.card.id, joining: invite.id, cameBy: invite.id),
    );
    _chats.add(c);
    await _commit();
    // Whoever made the link lets this phone in as soon as they are there.
    await transport?.setMembers(id, {invite.id: invite.contact});
    return c;
  }

  void leaveGroup(Chat c) {
    final g = c.group;
    if (g == null) return;
    if (g.isIn) {
      final others = {for (final m in g.others) m.id};
      g.leave(g.me);
      // What you wrote before is still on its way to them.
      final signer = transport?.groupIdentity(c.id);
      _post(c, {
        'o': 'bye',
        if (signer?.id == g.me) 'proof': signer!.groupDecision(0, ''),
      }, others);
      _line(c, 'You left');
    }
    g
      ..joining = null
      ..clearLink();
    transport?.dropLinks(c.id);
    _settleGroup(c);
    _commit();
  }

  Account? memberIdentity(Chat c, Member m) {
    final g = c.group;
    if (g == null ||
        !g.isIn ||
        !m.isIn ||
        !identical(g.members[m.id], m) ||
        m.id == g.me) {
      return null;
    }
    final own = transport?.groupIdentity(c.id);
    return own?.id == g.me ? own : null;
  }

  void showMemberCode(Chat c, Member m) {
    final me = memberIdentity(c, m);
    if (me == null ||
        c.group!.outbox.any(
          (o) => o.words?['o'] == 'proof' && o.to.contains(m.id),
        )) {
      return;
    }
    _post(c, {'o': 'proof', 'b': base64Encode(me.contactProof(m.id))}, {m.id});
    _commit(notify: false);
  }

  Future<Seen> verifyMember(Chat c, Member m, String code) async {
    final me = memberIdentity(c, m);
    if (me == null || m.card == null) return Seen.wrong;
    final got = me.matchesContact(
      m.card!,
      code,
      m.proof == null ? null : base64Decode(m.proof!),
    );
    if (got != Seen.right) return got;
    final before = (m.verified, m.verifiedAt);
    m
      ..verified = true
      ..verifiedAt = DateTime.now();
    try {
      await _commit();
    } catch (_) {
      m
        ..verified = before.$1
        ..verifiedAt = before.$2;
      rethrow;
    }
    if (memberIdentity(c, m) != null) {
      _post(c, {'o': 'verified'}, {m.id});
      await _commit(notify: false);
    }
    return got;
  }

  /// With the code on the phone of another member. Null when it is none.
  ({bool same, List<Member> here, int there})? compareGroup(
    Chat c,
    String scanned,
  ) {
    final g = c.group;
    if (g == null || !g.isIn) return null;
    final got = g.compare(scanned);
    if (got != null) {
      g.compared = got.same ? g.everybody : null;
      _commit();
    }
    return got;
  }

  // For the owner ---------------------------------------------------------------

  void renameGroup(Chat c, String title) {
    final g = c.group, name = Group.cleanTitle(title);
    if (g == null || !g.isOwner || name.isEmpty || name == g.name) return;
    g
      ..name = name
      ..nameRev += 1;
    c.name = name;
    _line(c, 'You named the group “$name”');
    _sendList(c);
  }

  /// The old owner authorises exactly one successor. Save the transfer and
  /// its pending copies together before releasing any of them to the relay.
  Future<void> transferOwnership(Chat c, Member m) => _alone(() async {
    final g = c.group, signer = transport?.groupIdentity(c.id);
    if (g == null || !g.mayChange(m) || signer == null || signer.id != g.me) {
      return;
    }
    final before = _rolesOf(c);
    final transfer = {
      'from': g.me,
      'next': m.id,
      'rev': g.revision + 1,
      'proof': signer.groupDecision(g.revision + 1, m.id),
    };
    g
      ..change(g.myself!, Role.member)
      ..change(m, Role.owner);
    g.revision++;
    g.transfers.add(transfer);
    final out = Outgoing(
      newId(),
      {...g.list(), 'transfer': transfer},
      {for (final p in g.others) p.id},
    );
    g.handoff = out.words;
    g.outbox.add(out);
    g.clearLink();
    await _commit();
    _changed(c, before, by: g.me);
    for (final peer in out.to) {
      _sendPosted(c, out, peer);
    }
    await _commit();
  });

  void removeMember(Chat c, Member m) {
    final g = c.group;
    if (g == null || !g.mayChange(m)) return;
    // They know the group's secret, so the others get another one. This one
    // only hears that they are out.
    final before = _rolesOf(c), known = g.key;
    g
      ..change(m, Role.gone)
      ..rekey(account.fresh(16));
    _changed(c, before, by: g.me);
    _post(
      c,
      {'o': 'out', if (g.transfers.isNotEmpty) 'transfer': g.transfers.last},
      {m.id},
      key: known,
    );
    _sendList(c);
  }

  Future<void> _sendList(Chat c) async {
    final g = c.group!;
    if (!g.isOwner) return;
    g.revision++;
    // Only the newest one is worth sending, to whoever still misses one.
    final old = g.outbox
        .where((o) => o.words?['o'] == 'list' && o.words?['transfer'] == null)
        .toList();
    g.outbox.removeWhere(old.contains);
    _post(c, g.list(), {for (final m in g.others) m.id});
    _settleGroup(c);
    await _commit();
  }

  // What members say to each other -------------------------------------------

  void _line(Chat c, String text) =>
      _put(c, Message(MsgKind.event, text, mine: true, sent: true));

  String _called(Group g, String id) =>
      id == g.me ? 'you' : g.members[id]?.name ?? 'Someone';

  Map<String, Role> _rolesOf(Chat c) => {
    for (final m in c.group!.members.values) m.id: m.role,
  };

  /// Says what is different, and changes the locks when somebody is out.
  void _changed(Chat c, Map<String, Role> before, {required String by}) {
    final g = c.group!;
    final who = by == g.me ? 'You' : _called(g, by);
    var someoneLeft = false;
    for (final m in g.members.values) {
      final was = before[m.id];
      if (was == m.role || was == null && !m.isIn) continue;
      final name = _called(g, m.id);
      if (was == null || was == Role.gone) {
        if (before.isNotEmpty && m.id != g.me) _line(c, '$name joined');
        g.shared.clear(); // they do not have it
      } else if (!m.isIn) {
        someoneLeft = true;
        _here.remove(m.id)?.cancel();
        _answered.remove(m.id);
        _stopTyping(m.id);
        _line(c, m.id == by ? '$who left' : '$who removed $name');
      } else if (m.role == Role.owner) {
        _line(
          c,
          m.id == g.me ? 'You own this group now' : '$name owns this group now',
        );
      } else {
        _line(
          c,
          m.id == g.me
              ? 'You transferred ownership'
              : '$name transferred ownership',
        );
      }
    }
    if (g.handoff?['transfer']['next'] != g.owner?.id || !g.isIn) {
      g.handoff = null;
    }
    if (g.name.isNotEmpty) c.name = g.name;
    if (someoneLeft) {
      // Links they may still have stop working, and so does their key.
      g.clearLink();
      transport?.dropLinks(c.id);
      for (final o in g.outbox) {
        // Whoever is out still has to hear that they are.
        if (o.key != null) continue;
        o.to.removeWhere((id) => g.members[id]?.isIn == false);
      }
      _swept(c);
    }
    if (!g.isOwner) {
      if (g.link != null || before[g.me] == Role.owner) {
        transport?.dropLinks(c.id);
      }
      g.clearLink();
    }
  }

  /// Every week another key waits for whoever starts with this phone. The
  /// others hear of it from here, and new people from the owner.
  Future<void> _renewKeys() async {
    final now = await transport?.renewKeys() ?? const {};
    if (_over || now.isEmpty) return;
    return _alone(() async {
      var any = false;
      for (final c in _groups) {
        final g = c.group!, me = g.myself, print = now[c.id];
        if (!g.isIn || me == null || print == null) continue;
        if (me.print == null || listEquals(me.print, print)) continue;
        any = true;
        me
          ..print = print
          ..printRev += 1;
        // One that did not go out yet is of no use to anybody now.
        g.outbox.removeWhere((o) => o.words?['o'] == 'key');
        _post(
          c,
          {'o': 'key', 'p': base64Encode(print), 'r': me.printRev},
          {for (final o in g.others) o.id},
        );
      }
      if (any) await _commit(notify: false);
    });
  }

  /// The key that waits for [peer] is not the one on the list. They may have
  /// made another one while this phone was away, so the owner is asked.
  void _askKey(String to, String peer) {
    final c = _groupAs(to);
    if (c == null) return;
    final g = c.group!, now = DateTime.now(), key = '${c.id}$peer';
    if (!g.isIn || g.members[peer]?.isIn != true) return;
    if (now.difference(_askedKey[key] ?? DateTime(2000)) <
        Store.agreeWithin * 60) {
      return;
    }
    _askedKey[key] = now;
    _post(
      c,
      {'o': 'lost', 'h': '', 'rev': g.revision},
      {
        for (final m in g.others)
          if (m.role == Role.owner && m.id != peer) m.id,
      },
    );
    _commit(notify: false);
  }

  /// Tells the transport who may write here.
  void _settleGroup(Chat c) {
    final g = c.group!;
    if (g.joining != null) return; // knows who to ask already
    final old = DateTime.now().subtract(Outgoing.patience);
    for (final o in g.outbox) {
      o.to.removeWhere(
        (id) =>
            (o.unsure[id] ?? old.millisecondsSinceEpoch) <
            old.millisecondsSinceEpoch,
      );
    }
    _swept(c);
    if (!g.isIn && g.outbox.isEmpty) {
      transport?.leaveGroup(c.id);
      if (c.gone) _remove(c);
      return;
    }
    transport?.setMembers(c.id, key: g.key, {
      if (g.isIn)
        for (final m in g.others) m.id: g.contact(m),
      // They still have to hear that they are out, or that you are.
      for (final o in g.outbox)
        for (final id in o.to)
          if (g.members[id] case final m?)
            id: o.key == null ? g.contact(m) : g.farewell(m, o.key!),
    });
  }

  /// Somebody opened a link into the group. The answer goes back the same way.
  Future<Map<String, dynamic>> _knocks(
    String chat,
    String from,
    Map<String, dynamic> words,
  ) => _alone(() async {
    const no = {'o': 'no'};
    final c = _chats.where((c) => c.id == chat).firstOrNull, g = c?.group;
    if (c == null || g == null || !g.isOwner || words['o'] != 'knock') {
      return no;
    }
    if (words['once'] == false &&
        Invite.parse(g.link ?? '')?.id != words['link']) {
      return no;
    }
    final known = g.members[from];
    if (known != null) return known.isIn ? g.list() : no;
    if (g.full) return {'o': 'full'};
    final Uint8List print;
    try {
      print = base64Decode(words['p'] as String);
    } catch (_) {
      return no;
    }
    // The start they came with has proved that this card is theirs.
    final card = IdCard.read(words['c']);
    if (print.length != 32 || card?.id != from) return no;
    final incoming = Member(
      from,
      name: cleanName(words['n'] is String ? words['n'] as String : null),
      at: DateTime.now().millisecondsSinceEpoch,
      card: card,
      print: print,
      face: _facePart(words['f'] is String ? words['f'] as String : null),
    );
    if (words['once'] == false) {
      if (g.review) {
        if (g.declined.contains(from) ||
            g.requests.length >= Group.most && !g.requests.containsKey(from)) {
          return no;
        }
        g.requests[from] = incoming;
        await _commit();
        return {'o': 'wait'};
      }
    }
    await _admit(c, incoming);
    return g.list();
  });

  Future<void> _admit(Chat c, Member m) async {
    final before = _rolesOf(c), g = c.group!;
    g.members[m.id] = m;
    _changed(c, before, by: g.me);
    await _sendList(c);
  }

  Future<void> reviewRequest(Chat c, Member m, {required bool allow}) => _alone(
    () async {
      final g = c.group;
      if (g == null ||
          !g.isOwner ||
          !g.review ||
          !identical(g.requests[m.id], m)) {
        return;
      }
      final link = Invite.parse(g.link ?? '');
      if (link == null || allow && g.full) return;
      g.requests.remove(m.id);
      if (allow) {
        if (g.members.containsKey(m.id)) return;
        await _admit(c, m);
      } else {
        g.declined.add(m.id);
        await _commit();
      }
      if (g.isOwner && g.link != null) {
        transport?.answerRequest(link.id, m.id, allow ? g.list() : {'o': 'no'});
      }
    },
  );

  /// Asks to be let in. Again with every connection, until there is an answer.
  Future<void> _knock(Chat c) async {
    final g = c.group!, link = g.joining;
    final me = await transport?.enterGroup(c.id);
    if (me == null || link == null || g.joining != link) return;
    final words = {
      'o': 'knock',
      'n': _me(c).name,
      'f': ?_drawn(c),
      'c': '${me.card}',
      'p': base64Encode(me.print),
    };
    transport?.sendRaw(g.me, link, 'knock', () => _wordsOf(newId(), words));
  }

  /// The link that was opened does not work.
  void _noWay(Chat c, String why) {
    c.group!.joining = null;
    _line(c, why);
    transport?.leaveGroup(c.id);
    _commit();
  }

  static const _dead = 'This link no longer works. Ask for a new one.';

  void _deadLink(String to, String peer) {
    if (_groupAs(to) case final c?) {
      if (c.group!.joining == peer) _noWay(c, _dead);
      return;
    }
    final c = _chats.where((c) => c.id == peer && c.direct).firstOrNull;
    if (c == null || c.request || c.messages.lastOrNull?.body == _dead) return;
    _line(c, _dead);
    _commit();
  }

  Future<void> _grouped(String to, String from, Map<String, dynamic> words) =>
      _alone(() async {
        final c = _groupAs(to), g = c?.group;
        if (c == null || g == null) return;
        try {
          await _heedGroup(c, g, from, words);
        } on FormatException {
          return;
        } on TypeError {
          return;
        } on RangeError {
          return;
        }
      });

  Future<void> _certain(String to, String from, String doubt) =>
      _alone(() async {
        var any = false;
        for (final m in _groupAs(to)?.messages ?? const <Message>[]) {
          if (m.from != from || m.doubt != doubt) continue;
          m.doubt = null;
          any = true;
        }
        if (any) await _commit();
      });

  Future<void> _heedGroup(
    Chat c,
    Group g,
    String from,
    Map<String, dynamic> words,
  ) async {
    final what = words['o'];
    if (from == g.joining) {
      if (what == 'no' || what == 'full') {
        return _noWay(c, what == 'full' ? 'This group is full' : _dead);
      }
      if (what != 'list') return;
    } else if (g.joining != null) {
      return;
    }
    if (what == 'list') {
      final first = g.myself == null, title = g.name, life = g.life;
      final before = first ? <String, Role>{} : _rolesOf(c);
      final key = g.key;
      if (!first && !g.isIn) return;
      if (!first && from != g.owner?.id) {
        // A new owner's snapshot can overtake the transfer. Ask for the
        // missing signed record, never grant authority to its sender.
        if (g.members[from]?.isIn == true &&
            words['rev'] is int &&
            words['rev'] > g.revision) {
          _sync(c, from);
        }
        return;
      }
      final transfer = words['transfer'];
      String? successor;
      if (transfer != null) {
        if (transfer is! Map<String, dynamic> ||
            first ||
            transfer['rev'] != words['rev'] ||
            !_validTransfer(g, transfer)) {
          return;
        }
        successor = transfer['next'];
      }
      if (!g.take(from, words, successor: successor)) return;
      if (first) g.joining = null;
      if (transfer != null) g.transfers.add(transfer);
      if (!identical(key, g.key)) {
        _differ.clear();
        _told.clear();
      }
      _changed(c, before, by: from);
      if (first) {
        _line(c, 'You joined');
      } else if (title != g.name) {
        _line(c, '${_called(g, from)} named the group “${g.name}”');
      }
      if (!first && life != g.life) {
        _line(c, Store._lifeLine(_called(g, from), g.life));
      }
      _settleGroup(c);
      return _commit();
    }
    final m = g.members[from];
    if (!g.isIn || m == null || !m.isIn) return;
    if (what == 'edit' || what == 'edited') {
      return _receiveEdit(
        c,
        from,
        what == 'edit' ? NoteKind.edit : NoteKind.edited,
        words['b'] as String,
      );
    }
    if (what == 'proof') {
      final me = memberIdentity(c, m);
      if (me == null || m.proof != null || m.card == null) return;
      final proof = me.checkProof(m.card!, base64Decode(words['b']));
      if (proof == null) return;
      m.proof = base64Encode(proof);
      return _commit();
    }
    if (what == 'verified') {
      m.verifiedMe = true;
      return _commit();
    }
    if (what == 'transfer') {
      final record = words['transfer'] as Map<String, dynamic>;
      if (!_validTransfer(g, record)) return;
      final next = g.members[record['next']];
      if (next == null || !next.isIn || next.id == g.me) return;
      final before = _rolesOf(c);
      g
        ..change(g.owner!, Role.member)
        ..change(next, Role.owner);
      // Still need the corresponding snapshot from the new owner.
      g.revision = (record['rev'] as int) - 1;
      g.transfers.add(record);
      _changed(c, before, by: record['from']);
      _sync(c, next.id);
      return _commit();
    }
    if (what == 'bye') {
      final id = words['who'] as String? ?? from;
      final leaver = g.members[id];
      if (leaver == null || !leaver.isIn || id == g.me) return;
      final proof = words['proof'] as String?;
      if (proof != null) {
        if (!account.validDecision(leaver.card!, 0, '', proof)) return;
        g.departures[id] = proof;
      } else if (from != id) {
        return;
      }
      final before = _rolesOf(c);
      if (!g.leave(id)) return;
      _changed(c, before, by: id);
      if (g.isOwner) {
        g.rekey(account.fresh(16)); // they know the one from before
        return _sendList(c);
      }
      _settleGroup(c);
      return _commit();
    }
    if (what == 'out') {
      if (m.role != Role.owner) {
        final record = words['transfer'];
        if (record is! Map<String, dynamic> ||
            record['next'] != from ||
            !_validTransfer(g, record)) {
          return;
        }
      }
      final before = _rolesOf(c);
      g.change(g.myself!, Role.gone);
      _changed(c, before, by: from);
      g.outbox.clear();
      _settleGroup(c);
      return _commit();
    }
    if (what == 'key') {
      final m = g.members[from], v = words['r'];
      if (m == null || v is! int || v <= m.printRev || v > 1 << 40) return;
      final print = base64Decode(words['p'] as String);
      if (print.length != 32) return;
      m
        ..print = print
        ..printRev = v;
      _settleGroup(c);
      return _commit(notify: false);
    }
    if (what == 'lost') {
      final rev = words['rev'];
      if (rev is! int || rev < 1 || words['h'] is! String) return;
      final handoff = g.handoff;
      if (handoff != null &&
          handoff['transfer']['next'] == from &&
          handoff['rev'] > rev &&
          g.owner?.id == from) {
        _post(c, handoff, {from});
        return _commit(notify: false);
      }
      for (final record in g.transfers) {
        if (record['rev'] > rev) {
          _post(c, {'o': 'transfer', 'transfer': record}, {from});
        }
      }
      if (g.isOwner && words['h'] != g.stamp) {
        // A lost waiting key may require a fresh snapshot even when the
        // roster is unchanged. Only the owner may advance that revision.
        if (words['h'] == '' && rev == g.revision) {
          return _sendList(c);
        } else {
          _post(c, g.list(), {from});
        }
      }
      return _commit(notify: false);
    }
    final id = words['i'];
    if (id is! String || !Files.isId(id)) return;
    if (what == 'seen' || what == 'delivered') {
      final target = c.message(id);
      if (target == null || !target.mine || !wroteIt(g.me, id)) return;
      target.delivered = true;
      if (what == 'seen') target.read = true;
      return _commit();
    }
    if (what == 'react') {
      final emoji = words['e'] as String, on = c.message(id);
      final one = isOnlyEmoji(emoji) && emoji.characters.length == 1;
      if (on == null || on.isLine || !(emoji.isEmpty || one)) return;
      on.reactions = {...on.reactions}..remove(from);
      if (one) on.reactions = {...on.reactions, from: emoji};
      if (one && openChatId == c.id && !_away) Haptics.play(Haptic.tick);
      return _commit();
    }
    if (what == 'drop' && wroteIt(from, id)) {
      final gone = c.message(id);
      if (!c.seen.contains(id)) c.seen.add(id); // it may still be coming
      _found(c, id);
      if (gone != null) {
        c.messages.remove(gone);
        _forgetFile(gone);
      }
      return _commit();
    }
  }

  bool _validTransfer(Group g, Map<String, dynamic> record) {
    final signer = g.owner?.card, rev = record['rev'], next = record['next'];
    return signer != null &&
        signer.id == record['from'] &&
        next is String &&
        next != signer.id &&
        Invite.isValidId(next) &&
        rev is int &&
        rev > g.revision &&
        rev <= 1 << 40 &&
        account.validDecision(signer, rev, next, record['proof']);
  }

  static String? _facePart(String? face) =>
      face != null && isFace(face) && !face.contains('|') ? face : null;

  // Messages -----------------------------------------------------------------

  void _sendGroup(Chat c, Message m) {
    final g = c.group!;
    final out = Outgoing(m.id, null, {for (final o in g.others) o.id});
    if (m.kind == MsgKind.text) m.audience = {...out.to};
    if (out.to.isEmpty) {
      m.place = c.nextPlace(_now, m);
      c.isOut(m, _now);
      m
        ..sent = true
        ..lives(_ageing.now);
      return;
    }
    g.outbox.add(out);
    for (final peer in out.to) {
      _sendTo(c, m, peer);
    }
  }

  static String _tag(String id, String peer) => '$id@${peer.substring(0, 24)}';

  Future<void> _sendTo(Chat c, Message m, String peer) async {
    final to = transport, file = m.file, tag = _tag(m.id, peer);
    if (to == null) return;
    if (file == null) return _sendWords(c, m, peer);
    _pieces[tag] = {};
    for (var i = 0; i < file.$2; i++) {
      final bytes = await files?.part(file.$1, i);
      if (bytes == null || !c.messages.contains(m)) return;
      final part = Part(m.id, file.$1, i, bytes);
      to.sendRaw(c.group!.me, peer, _tag(part.id, peer), part.encode);
    }
  }

  void _sendWords(Chat c, Message m, String peer) {
    _placing(c, m);
    transport?.sendRaw(
      c.group!.me,
      peer,
      _tag(m.id, peer),
      () => Envelope.encode(
        m,
        _me(c).name,
        _drawn(c) ?? '',
        stamp: c.group!.stamp,
        before: _before(c, m, peer),
        heard: {
          for (final id in c.group!.shared)
            if (c.group!.prints[id] case final print? when !wroteIt(peer, id))
              id: print,
        },
        room: transport!.room(c.group!.me, peer),
      ),
      message: m,
    );
  }

  void _post(
    Chat c,
    Map<String, dynamic> words,
    Set<String> to, {
    Uint8List? key,
  }) {
    if (to.isEmpty) return;
    final out = Outgoing(newId(), words, {...to}, key);
    c.group!.outbox.add(out);
    for (final peer in out.to) {
      _sendPosted(c, out, peer);
    }
  }

  static Uint8List _wordsOf(String id, Map<String, dynamic> words) => utf8
      .encode(jsonEncode({'v': wireVersion, 'k': 'group', 'id': id, ...words}));

  void _sendPosted(Chat c, Outgoing out, String peer) => transport?.sendRaw(
    c.group!.me,
    peer,
    _tag(out.id, peer),
    () => _wordsOf(out.id, out.words!),
  );

  /// Again, after a new connection or once a member's ratchet turns.
  void _sendGroupWaiting([String? peer]) {
    for (final c in _groups.toList()) {
      final g = c.group!;
      if (g.joining != null) {
        if (peer == null || peer == g.joining) _knock(c);
        continue;
      }
      if (peer == null) _settleGroup(c);
      for (final o in g.outbox.toList()) {
        for (final id in o.to) {
          if (peer != null && peer != id) continue;
          if (o.unsure.containsKey(id)) continue; // the server has it
          if (o.words != null) {
            _sendPosted(c, o, id);
          } else if (c.message(o.id) case final m?) {
            _sendTo(c, m, id);
          }
        }
      }
    }
  }

  /// The server has something for one of the members.
  void _groupStored(String tag) {
    final cut = tag.indexOf('@');
    final id = tag.substring(0, cut), key = tag.substring(cut + 1);
    for (final c in _groups) {
      final g = c.group!;
      if (Part.readId(id) case (final message, final i)) {
        final out = g.outbox.where((o) => o.id == message).firstOrNull;
        final peer = out?.to.where((p) => p.startsWith(key)).firstOrNull;
        final m = out == null ? null : c.message(message);
        if (peer == null || m == null) continue;
        final got = _pieces[_tag(message, peer)]?..add(i);
        if (got == null || got.length < (m.file?.$2 ?? 0)) return;
        _pieces.remove(_tag(message, peer));
        return _sendWords(c, m, peer);
      }
      final out = g.outbox.where((o) => o.id == id).firstOrNull;
      if (out == null) continue;
      final peer = out.to.where((p) => p.startsWith(key)).firstOrNull;
      if (peer != null && (transport?.unanswered(g.me, peer) ?? false)) {
        // They may go on from a start of their own, and then this has to go
        // out again. Until that is known it is kept.
        out.unsure[peer] = DateTime.now().millisecondsSinceEpoch;
        if (out.words == null) g.sentLast[peer] = out.id;
        _swept(c);
        _commit();
        return;
      }
      out.unsure.remove(peer);
      out.to.remove(peer);
      if (peer != null && out.words == null) {
        g.sentLast[peer] = out.id;
        if (c.message(out.id) case final m? when !m.sent) c.isOut(m, _now);
      }
      _swept(c);
      _settleGroup(c);
      _commit();
      return;
    }
  }

  /// They are certain now, and this phone knows from which start they go on.
  void _groupAnswered(String me, String peer, {required bool again}) {
    final c = _groupAs(me);
    if (c == null) return;
    final g = c.group!;
    var any = false;
    for (final o in g.outbox) {
      if (o.unsure.remove(peer) == null) continue;
      any = true;
      if (again) continue;
      o.to.remove(peer);
    }
    if (!any) return;
    _swept(c);
    if (!again) _settleGroup(c);
    _commit();
    if (again) _sendGroupWaiting(peer);
  }

  /// Takes out what everybody has.
  void _swept(Chat c) {
    for (final o in c.group!.outbox) {
      // Its time runs once the server has it for everybody.
      if (o.words != null || !o.to.every(o.unsure.containsKey)) continue;
      if (c.message(o.id) case final m? when !m.sent) {
        c.isOut(m, _now);
        m
          ..sent = true
          ..lives(_ageing.now);
      }
    }
    c.group!.outbox.removeWhere((o) => o.to.isEmpty);
  }

  Future<void> _takeGroup(Chat c, Envelope e) async {
    final g = c.group!, m = e.message, who = g.members[e.from];
    if (!g.isIn || who == null || !who.isIn || !wroteIt(who.id, m.id)) return;
    if (m.kind == MsgKind.hello || m.kind == MsgKind.invited) return;
    if (c.seen.contains(m.id)) {
      final had = c.message(m.id);
      if (m.doubt != null || had?.doubt == null || had!.from != who.id) return;
      // Then it came with a start that may have been false. Now it is certain
      // what they wrote, so this one takes its place.
      c.messages.remove(had);
      if (had.body != m.body) _forgetFile(had);
      m
        ..from = who.id
        ..place = had.place
        ..reactions = had.reactions
        ..myReaction = had.myReaction;
      c.put(m);
      _believe(c, who, e);
      _compareTexts(c, who, e.heard);
      return _commit();
    }
    c.seen.add(m.id);
    if (c.seen.length > 2000) c.seen.removeAt(0);
    _found(c, m.id);
    if (e.before case final id? when wroteIt(who.id, id)) {
      _missing(c, id, by: m.id);
    }
    if (m.doubt == null) _believe(c, who, e);
    m.from = who.id;
    await _deliver(c.id, m);
    if (m.doubt == null) _compareTexts(c, who, e.heard);
    _compare(c, who.id, e.stamp);
  }

  void _believe(Chat c, Member who, Envelope e) {
    final g = c.group!;
    // Whoever sees the same group wrote it to the same people.
    if (e.print case final print?) {
      g.heard(e.message.id, print, byAll: e.stamp == g.stamp);
    }
    if (who.name == newFriend) who.name = e.name;
    who.face = _facePart(e.face) ?? who.face;
  }

  /// [who] says what they got from the others. Whoever is lying, the two phones
  /// do not have the same.
  void _compareTexts(Chat c, Member who, Map<String, String> heard) {
    final g = c.group!;
    for (final MapEntry(key: id, value: print) in heard.entries) {
      final from = g.others.where((m) => wroteIt(m.id, id)).firstOrNull;
      if (from == null || from.id == who.id) continue;
      if (g.prints[id] case final mine?) {
        final line = 'two.$id';
        if (mine == print || c.message(line) != null) continue;
        _note(
          c,
          line,
          '${from.name} wrote something else to you than to ${who.name}, or '
          '${who.name} says so. One of them may have a changed app.',
        );
      } else {
        // It may still be on its way, if their phone went offline halfway.
        _missing(c, id, after: const Duration(hours: 1));
      }
    }
  }

  void _sync(Chat c, String peer) {
    final g = c.group!;
    _post(c, {'o': 'lost', 'rev': g.revision, 'h': g.stamp}, {peer});
  }

  /// Repair from a snapshot or a signed departure. A member's assertion
  /// about another member is never enough to remove them.
  void _compare(Chat c, String from, String? stamp) {
    final g = c.group!, key = '${c.id}$from';
    if (stamp == null || stamp == g.stamp) {
      _differ.remove(key);
      _told.remove(key);
      return;
    }
    final now = DateTime.now(), since = _differ.putIfAbsent(key, () => now);
    if (now.difference(since) < Store.agreeWithin) return;
    final what = '$stamp${g.stamp}', told = _told[key];
    if (told?.$1 == what &&
        now.difference(told!.$2) < const Duration(minutes: 1)) {
      return;
    }
    _told[key] = (what, now);
    if (g.isOwner) {
      _post(c, g.list(), {from});
    } else {
      final handoff = g.handoff;
      if (handoff != null && handoff['transfer']['next'] == from) {
        _post(c, handoff, {from});
      } else {
        _sync(c, from);
      }
      final owner = g.owner?.id;
      if (owner != null && owner != from) _sync(c, owner);
    }
    for (final e in g.departures.entries) {
      _post(c, {'o': 'bye', 'who': e.key, 'proof': e.value}, {from});
    }
    _commit(notify: false);
  }

  void _reactGroup(Chat c, Message m) => _post(
    c,
    {'o': 'react', 'i': m.id, 'e': m.myReaction ?? ''},
    {for (final o in c.group!.others) o.id},
  );

  void _dropInGroup(Chat c, Set<String> ids) {
    final g = c.group!;
    g.outbox.removeWhere((o) => o.words == null && ids.contains(o.id));
    for (final id in ids) {
      _post(c, {'o': 'drop', 'i': id}, {for (final o in g.others) o.id});
    }
  }
}
