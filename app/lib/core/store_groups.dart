part of 'store.dart';

/// A snapshot of the specific private chat the owner selected for sharing.
typedef GroupLinkTarget = ({
  Chat friend,
  String contact,
  String title,
  SeenAs sender,
  SeenAs member,
});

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
  static String? _drawnOnly(String face) =>
      face.isEmpty || face.contains('|') ? null : face;

  // Making, joining and leaving ----------------------------------------------

  /// Creating a group never contacts anyone. Invitations are a separate step.
  Future<Chat?> createGroup(String title, {SeenAs? as}) async {
    final name = Group.cleanTitle(title);
    if (name.isEmpty) return null;
    final id = 'g${newId()}';
    final me = await transport?.enterGroup(id, as: as);
    if (me == null) return null;
    final initial = as ?? _profileIdentity;
    final c = Chat(
      id,
      name,
      friendFace(id),
      group: Group(
        me: me.id,
        name: name,
        life: profile.defaultHours,

        members: {
          me.id: Member(
            me.id,
            card: me,
            name: initial.name,
            role: Role.owner,
            at: DateTime.now().millisecondsSinceEpoch,

            face: _drawnOnly(initial.face),
          ),
        },
      ),
    );
    _chats.add(c);
    _line(c, 'You made this group');
    await _commit();
    return c;
  }

  // Use the same eligibility check before and after the group exists.
  SeenAs? groupInviteSender(SeenAs? identity, Chat friend) {
    if (!friend.direct ||
        !friend.listed ||
        _blocked.contains(friend.id) ||
        chatById(friend.id) != friend) {
      return null;
    }
    final sender = displayedIdentity(friend)?.person;
    return sender?.localId == (identity?.localId ?? '') ? sender : null;
  }

  GroupLinkTarget? groupLinkTarget(Chat group, Chat friend) {
    final g = group.group;
    if (g == null ||
        !g.isOwner ||
        g.full ||
        chatById(group.id) != group ||
        transport?.groupIdentity(group.id)?.id != g.me) {
      return null;
    }
    // Match the saved identity even after a rename. Names and pictures can
    // be identical across unrelated chats. Manual link copies stay separate.
    final member = displayedIdentity(group)?.person;
    if (member == null) return null;
    final sender = groupInviteSender(member, friend);
    if (sender == null) return null;
    return (
      friend: friend,
      contact: friend.title,
      title: group.title,
      sender: sender,
      member: member,
    );
  }

  /// Direct invitations use a different mailbox from any copyable link.
  /// The owner keeps the ticket-to-chat mapping, never the server or group.
  Future<bool> sendGroupLink(
    Chat group,
    List<GroupLinkTarget> selection, {
    required bool Function() stillOpen,
  }) async {
    final targets = selection.toList();
    bool valid() =>
        stillOpen() &&
        targets.every(
          (target) => groupLinkTarget(group, target.friend) == target,
        );
    if (targets.isEmpty ||
        targets.map((t) => t.friend).toSet().length != targets.length ||
        !valid()) {
      return false;
    }
    final g = group.group!, line = transport;
    if (line == null) return false;
    if (g.directLink == null) {
      final made = await line.groupLink(group.id, once: false);
      if (made == null) return false;
      if (line != transport || !valid() || g.directLink != null) {
        await line.dropLinks(group.id, only: made.id);
        return false;
      }
      g.directLink = made.on(server?.host).link;
    }
    final address = g.directLink!;
    final link = Invite.parse(address);
    if (link == null ||
        !link.group ||
        link.id == Invite.parse(g.link ?? '')?.id) {
      return false;
    }
    // Re-sending to the same chat reuses its outstanding invitation.
    final tickets = {for (final e in g.invitees.entries) e.value: e.key};
    for (final t in targets) {
      final peer = t.friend.id;
      g.invitees[tickets[peer] ??= newId()] = peer;
    }
    await _commit(notify: false);
    if (line != transport ||
        !valid() ||
        g.directLink != address ||
        targets.any((t) => g.invitees[tickets[t.friend.id]] != t.friend.id)) {
      return false;
    }
    for (final target in targets) {
      final direct = link.forChat(tickets[target.friend.id]!);
      _send(
        target.friend,
        Message(MsgKind.invited, '${direct.link}|${group.name}', mine: true),
      );
    }
    return true;
  }

  /// Every one-use link is independent of the reusable, reviewed link.
  Future<String?> privateGroupLink(Chat c) => _makeGroupLink(c, once: true);

  Future<String?> groupLink(Chat c, {bool review = true}) =>
      _makeGroupLink(c, once: false, review: review);

  Future<String?> _makeGroupLink(
    Chat c, {
    required bool once,
    bool review = true,
  }) async {
    final g = c.group, line = transport;
    if (g == null || line == null) return null;
    bool allowed() =>
        transport == line &&
        c.group == g &&
        g.isOwner &&
        !g.full &&
        !c.sealed &&
        chatById(c.id) == c;
    if (!allowed()) return null;
    if (!once && g.link != null) return g.link;
    final made = await line.groupLink(c.id, once: once);
    if (made == null) return null;
    if (!allowed() || !once && g.link != null) {
      await line.dropLinks(c.id, only: made.id);
      return allowed() && !once ? g.link : null;
    }
    final link = made.on(server?.host).link;
    if (once) return link;
    g.review = review;
    g.link = link;
    await _commit();
    return allowed() && g.link == link ? link : null;
  }

  /// The old link stops working at once.
  Future<void> resetGroupLink(Chat c) async {
    if (c.group?.isOwner != true) return;
    final old = Invite.parse(c.group?.link ?? '');
    c.group?.clearPublicLink();
    if (old != null) await transport?.dropLinks(c.id, only: old.id);
    await _commit();
  }

  bool _cameBy(Chat c, Invite invite) => switch (c.group) {
    final g? =>
      g.cameBy == invite.id &&
          g.ticket == invite.ticket &&
          (g.isIn || g.joining != null),
    null => false,
  };

  /// The group you are in through this link already, or wait to be let into.
  /// Null for one that is hidden right now.
  Chat? joinedBy(Invite invite) => _groups
      .where((c) => _cameBy(c, invite) && (hiddenOpen || !c.hidden || c.unhide))
      .firstOrNull;

  /// Whether [joinGroup] only goes back to a group you know.
  bool inBy(Invite invite) => joinedBy(invite) != null;

  /// The group this link was opened for before, or a new one that waits to be
  /// let in. Null when the server cannot do groups.
  Future<Chat?> joinGroup(
    Invite invite, [
    String? title,
    SeenAs? as,
    Chat? source,
  ]) async {
    if (!invite.group || !Invite.isValidId(invite.id) || isMine(invite.id)) {
      return null;
    }
    for (final c in _groups) {
      if (c.group!.cameBy != invite.id || c.group!.ticket != invite.ticket) {
        continue;
      }
      if (!c.group!.isIn && c.group!.joining == null) {
        continue; // left since then
      }
      _relist(c);
      await _commit();
      return c;
    }
    if (invite.ticket != null) {
      if (source == null ||
          !source.direct ||
          chatById(source.id) != source ||
          _blocked.contains(source.id) ||
          transport?.mine(source.id) == null) {
        return null;
      }
      final bound = displayedIdentity(source)?.person;
      if (bound == null || as != null && as != bound) return null;
      as = bound.localId.isEmpty ? null : bound;
    }
    final id = 'g${newId()}';
    final me = await transport?.enterGroup(id, as: as);
    if (me == null) return null;
    final name = Group.cleanTitle(title);
    final c = Chat(
      id,
      name.isEmpty ? newGroup : name,
      friendFace(id),
      group: Group(me: me.id, joining: invite.id, cameBy: invite.id)
        ..ticket = invite.ticket
        ..invitedBy = invite.ticket == null ? null : source!.id,
    );
    _chats.add(c);
    await _commit();
    // Whoever made the link lets this phone in as soon as they are there.
    await transport?.requestEntry(id, invite);
    return c;
  }

  void leaveGroup(Chat c) {
    final g = c.group;
    if (g == null) return;
    if (g.isIn) {
      final others = {
        for (final m in g.others)
          if (transport?.paired(c.id, m.id) == true) m.id,
      };
      g.outbox.removeWhere(
        (o) => o.words?['o'] == 'intro' && o.words?['by'] == g.me,
      );
      for (final o in g.outbox) {
        o.to.removeWhere((id) => !others.contains(id));
      }
      g.leave(g.me);
      // What you wrote before is still on its way to them.
      final signer = transport?.groupIdentity(c.id);
      _post(c, {
        'o': 'bye',
        if (g.transfers.lastOrNull?['from'] == g.me)
          'transfer': g.transfers.last,
        if (signer?.id == g.me) 'proof': signer!.groupDecision(0, ''),
      }, others);
      _line(c, 'You left');
    }
    g
      ..joining = null
      ..invitedBy = null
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
    return memberCard(c, m) == null
        ? null
        : transport?.pairIdentity(c.id, m.id);
  }

  IdCard? memberCard(Chat c, Member m) => transport?.pairCard(c.id, m.id);

  void showMemberCode(Chat c, Member m) {
    final me = memberIdentity(c, m);
    if (me == null ||
        c.group!.outbox.any(
          (o) => o.words?['o'] == 'proof' && o.to.contains(m.id),
        )) {
      return;
    }
    _post(
      c,
      {'o': 'proof', 'b': base64Encode(me.contactProof(memberCard(c, m)!.id))},
      {m.id},
    );
    _commit(notify: false);
  }

  Future<Seen> verifyMember(Chat c, Member m, String code) async {
    final me = memberIdentity(c, m);
    final card = memberCard(c, m);
    if (me == null || card == null) return Seen.wrong;
    final got = me.matchesContact(
      card,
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
    final previous = g.term;
    g
      ..change(g.myself!, Role.member)
      ..change(m, Role.owner);
    g.term = ++g.revision;
    final state = g.list();
    final transfer = {
      'from': g.me,
      'next': m.id,
      'rev': g.term,
      'prev': previous,
      'state': state,
      'proof': signer.groupDecision(g.term, _decision(previous, m.id, state)),
    };
    g.remember(transfer);
    final out = Outgoing(
      newId(),
      {'o': 'transfer', 'rev': g.term, 'transfer': transfer},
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
    final before = _rolesOf(c);
    g.change(m, Role.gone);
    g.removals++;
    _changed(c, before, by: g.me);
    if (transport?.paired(c.id, m.id) == true) {
      _post(
        c,
        {'o': 'out', if (g.transfers.isNotEmpty) 'transfer': g.transfers.last},
        {m.id},
      );
    }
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
    if (g.isIn && c.myNameVersion > 0) {
      g.myself!.name = _me(c).name;
      g.myself!.face = _drawn(c);
      for (final m in g.others) {
        if (before[m.id] == null) c.namePending.add(m.id);
      }
      c.namePending.removeWhere((id) => g.members[id]?.isIn != true);
    } else if (!g.isIn) {
      c.namePending.clear();
    }
    if (someoneLeft) {
      // Links they may still have stop working, and so does their key.
      g.clearLink();
      transport?.dropLinks(c.id);
      for (final o in g.outbox) {
        // Whoever is out still has to hear that they are.
        if (o.words?['o'] == 'out') continue;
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

  // Bind an endpoint to this membership incarnation and its intended
  // recipient. A knock also binds both temporary ends of the invitation.
  String _binding(
    String target,
    String requester,
    Map<String, dynamic> offer,
  ) => jsonEncode(['pair', target, requester, offer['code'], offer['epoch']]);

  Future<Map<String, dynamic>?> _offer(
    Chat c,
    String target, {
    String requester = '',
  }) async {
    final line = transport, me = line?.groupIdentity(c.id);
    if (me == null || me.id != c.group!.me) return null;
    final offer = await line!.offerPair(
      c.id,
      target,
      link: requester.isEmpty ? null : target,
    );
    if (offer == null) return null;
    return {
      ...offer,
      'proof': me.groupDecision(0, _binding(target, requester, offer)),
    };
  }

  bool _authentic(
    IdCard who,
    String target,
    String requester,
    Map<String, dynamic> data,
  ) {
    try {
      return data['proof'] is String &&
          data['code'] is String &&
          data['epoch'] is int &&
          account.validDecision(
            who,
            0,
            _binding(target, requester, data),
            data['proof'],
          );
    } on FormatException {
      return false;
    }
  }

  Future<void> _introduce(Chat c, Member other, {bool reply = false}) async {
    final g = c.group!, me = transport?.groupIdentity(c.id);
    if (!g.isIn ||
        g.paused ||
        other.id == g.me ||
        !other.isIn ||
        me == null ||
        me.id != g.me ||
        other.card == null ||
        !me.reaches(other.card!)) {
      return;
    }
    // A handoff may cross introductions. Either the owner or another
    // established member can carry the sealed, recipient-bound record.
    final via = [?g.owner, ...g.others]
        .where(
          (m) =>
              m != other &&
              m.id != g.me &&
              transport?.paired(c.id, m.id) == true,
        )
        .firstOrNull;
    if (via == null) return;
    final offer = await _offer(c, other.id);
    if (offer == null || !g.isIn || !other.isIn || !via.isIn) return;
    // The intermediary sees the membership slots but cannot read the doors.
    final sealed = me.sealFor(other.card!, utf8.encode(jsonEncode(offer)));
    _post(
      c,
      {
        'o': 'intro',
        'by': g.me,
        'to': other.id,
        'sealed': base64Encode(sealed),
        'reply': reply,
      },
      {via.id},
    );
  }

  Future<void> _missingPairs(Chat c) async {
    final g = c.group!;
    if (!g.isIn) return;
    for (final m in g.others.toList()) {
      if (transport?.paired(c.id, m.id) != false) continue;
      await _introduce(c, m);
    }
  }

  Future<void> _intro(Chat c, String from, Map<String, dynamic> words) async {
    final g = c.group!,
        by = g.members[words['by']],
        to = g.members[words['to']];
    if (by == null ||
        to == null ||
        !by.isIn ||
        !to.isIn ||
        by == to ||
        words['sealed'] is! String ||
        (words['sealed'] as String).length > 15000) {
      return;
    }
    if (to.id != g.me) {
      if (by.id != from || transport?.paired(c.id, to.id) != true) return;
      _post(
        c,
        {
          'o': 'intro',
          'by': from,
          'to': to.id,
          'sealed': words['sealed'],
          'reply': words['reply'] == true,
        },
        {to.id},
      );
    } else {
      if (from == by.id || by.card == null) return;
      final clear = transport
          ?.groupIdentity(c.id)
          ?.unseal(base64Decode(words['sealed']));
      if (clear == null) return;
      final offer = jsonDecode(utf8.decode(clear)) as Map<String, dynamic>;
      if (!_authentic(by.card!, g.me, '', offer)) return;
      if (await transport?.attachPair(c.id, by.id, offer) != true) return;
      if (words['reply'] != true) await _introduce(c, by, reply: true);
      _sendNames(c, by.id);
    }
    await _commit(notify: false);
  }

  Future<void> _renewKeys() async {
    final changes =
        await transport?.renewKeys() ?? const <String, Set<String>>{};
    if (_over || changes.isEmpty) return;
    await _alone(() async {
      for (final c in _groups) {
        final g = c.group!;
        if (!g.isIn) continue;
        for (final peer in changes[c.id] ?? const <String>{}) {
          if (g.members[peer]?.isIn != true) continue;
          final offer = await _offer(c, peer);
          if (offer != null) _post(c, {'o': 'key', 'pair': offer}, {peer});
        }
      }
      await _commit(notify: false);
    });
  }

  void _askKey(String to, String peer) {
    final c = _groupAs(to), now = DateTime.now(), k = '$to/$peer';
    final m = c?.group?.members[peer];
    if (c == null ||
        m == null ||
        now.difference(_askedKey[k] ?? DateTime(2000)) <
            const Duration(minutes: 1)) {
      return;
    }
    _askedKey[k] = now;
    _alone(() async {
      await _introduce(c, m);
      await _commit(notify: false);
    });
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
    transport?.setMembers(c.id, {
      ?g.admitting,
      if (g.isIn)
        for (final m in g.others) m.id,
      for (final o in g.outbox) ...o.to,
    });
  }

  // A separate signature by the direct conversation key authorizes exactly
  // this fresh group identity and pair offer. Never include it in the roster.
  String _directEntry(
    String owner,
    String link,
    String ticket,
    String requester,
    String member,
    String name,
    String? face,
    Map<String, dynamic> pair,
  ) => jsonEncode([
    'direct-group-entry-v1',
    owner,
    link,
    ticket,
    requester,
    member,
    name,
    face,
    pair['code'],
    pair['epoch'],
  ]);

  Chat? _invitedChat(Chat group, String ticket) {
    final peer = group.group!.invitees[ticket];
    final friend = peer == null ? null : chatById(peer);
    return friend != null && groupLinkTarget(group, friend) != null
        ? friend
        : null;
  }

  bool _directProof(
    Chat group,
    String ticket,
    String link,
    String from,
    Member incoming,
    Map<String, dynamic> data,
    Object? proof,
  ) {
    final friend = _invitedChat(group, ticket);
    if (friend == null || proof is! String || incoming.name != friend.name) {
      return false;
    }
    final peer = transport?.card(friend.id), owner = transport?.mine(friend.id);
    if (peer == null || peer.id != friend.id || owner == null) return false;
    try {
      return account.validDecision(
        peer,
        0,
        _directEntry(
          owner.id,
          link,
          ticket,
          from,
          incoming.id,
          incoming.name,
          incoming.face,
          data,
        ),
        proof,
      );
    } on FormatException {
      return false;
    }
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
    // link and once come from the receiving mailbox, overriding the packet.
    final direct =
        g.directLink != null &&
        Invite.parse(g.directLink!)?.id == words['link'];
    final token = words['ticket'];
    if (direct) {
      if (token is! String || token.length != 32) return no;
    } else if (token != null ||
        words['directProof'] != null ||
        words['once'] != true &&
            (words['once'] != false ||
                Invite.parse(g.link ?? '')?.id != words['link'])) {
      return no;
    }
    final card = IdCard.read(words['c']),
        data = words['pair'],
        link = words['link'];
    if (card == null ||
        data is! Map<String, dynamic> ||
        link is! String ||
        card.id == from ||
        card.id == link ||
        card.id == g.me ||
        !_authentic(card, link, from, data)) {
      return no;
    }
    final known = g.members[card.id];
    if (known != null) {
      if (direct && known.entryTicket != token) return no;
      return known.isIn ? await _welcome(c, known) : no;
    }
    if (g.full) return {'o': 'full'};
    final incoming = Member(
      card.id,
      name: cleanName(words['n'] is String ? words['n'] as String : null),
      at: DateTime.now().millisecondsSinceEpoch,
      card: card,

      face: _facePart(words['f'] is String ? words['f'] as String : null),
    );
    if (direct) {
      if (!_directProof(
            c,
            token,
            link,
            from,
            incoming,
            data,
            words['directProof'],
          ) ||
          g.requests.values.any(
            (m) => m.id != card.id && m.admission?['ticket'] == token,
          )) {
        return no;
      }
      // Only the avatar from this relationship may appear in the group.
      incoming.face = _facePart(_invitedChat(c, token)!.face);
    }
    incoming.admission = {
      'from': from,
      'pair': data,
      if (direct) 'ticket': token,
    };
    if (direct || words['once'] == false && g.review) {
      final prior = g.requests[card.id];
      if (g.declined.contains(card.id) ||
          prior != null && prior.admission?['ticket'] != token ||
          g.requests.length >= Group.most && prior == null) {
        return no;
      }
      g.requests[card.id] = incoming;
      await _commit();
      return {'o': 'wait'};
    }
    return await _admit(c, incoming) ? await _welcome(c, incoming) : no;
  });

  Future<Map<String, dynamic>> _welcome(Chat c, Member m) async {
    final pair = await _offer(c, m.id);
    if (pair == null || !c.group!.isOwner || !m.isIn) return {'o': 'no'};
    return {...c.group!.list(), 'pair': pair};
  }

  Future<bool> _admit(Chat c, Member m) async {
    final request = m.admission!;
    c.group!.admitting = m.id;
    try {
      if (await transport?.attachPair(
                c.id,
                m.id,
                request['pair'],
                applicant: request['from'],
              ) !=
              true ||
          !c.group!.isOwner) {
        return false;
      }
    } finally {
      c.group!.admitting = null;
    }
    if (request['ticket'] case final String ticket) {
      final friend = _invitedChat(c, ticket);
      if (friend == null || friend.name != m.name) return false;
      c.group!.invitees.remove(ticket);
      m.entryTicket = ticket;
    }
    m.admission = null;
    final before = _rolesOf(c), g = c.group!;
    g.members[m.id] = m;
    _changed(c, before, by: g.me);
    await _sendList(c);
    return true;
  }

  Future<void> reviewRequest(Chat c, Member m, {required bool allow}) => _alone(
    () async {
      final g = c.group;
      if (g == null || !g.isOwner || !identical(g.requests[m.id], m)) return;
      final ticket = m.admission?['ticket'] as String?;
      if (ticket == null && !g.review) return;
      final address = ticket == null ? g.link : g.directLink;
      final link = Invite.parse(address ?? '');
      if (link == null || allow && g.full) return;
      if (ticket != null && allow && _invitedChat(c, ticket)?.name != m.name) {
        allow = false;
      }
      final peer = m.admission!['from'] as String;
      g.requests.remove(m.id);
      if (allow) {
        if (g.members.containsKey(m.id)) return;
        if (!await _admit(c, m)) return;
      } else {
        if (ticket != null) g.invitees.remove(ticket);
        g.declined.add(m.id);
        await _commit();
      }
      if (g.isOwner && (ticket == null ? g.link : g.directLink) == address) {
        transport?.answerRequest(
          link.id,
          peer,
          allow ? await _welcome(c, m) : {'o': 'no'},
        );
      }
    },
  );

  /// Asks to be let in. Again with every connection, until there is an answer.
  Future<void> _knock(Chat c) async {
    final g = c.group!, link = g.joining;
    final me = await transport?.enterGroup(c.id);
    if (me == null || link == null || g.joining != link) return;
    final requester = transport?.applicant(c.id, link);
    if (requester == null) return;
    final offer = await _offer(c, link, requester: requester);
    if (offer == null || g.joining != link) return;
    final ticket = g.ticket;
    String? proof;
    if (ticket != null) {
      final id = g.invitedBy;
      final source = id == null ? null : chatById(id);
      if (source == null ||
          _blocked.contains(source.id) ||
          !source.direct ||
          displayedIdentity(source)?.person != _me(c)) {
        return;
      }
      final signer = transport?.mine(source.id);
      if (signer == null) return;
      proof = signer.groupDecision(
        0,
        _directEntry(
          source.id,
          link,
          ticket,
          requester,
          me.id,
          _me(c).name,
          _drawn(c),
          offer,
        ),
      );
    }
    final words = {
      'o': 'knock',
      'ticket': ?ticket,
      'directProof': ?proof,
      'pair': offer,
      'n': _me(c).name,
      'f': ?_drawn(c),
      'c': '$me',
    };
    transport?.sendRaw(g.me, link, 'knock', () => _wordsOf(newId(), words));
  }

  /// The link that was opened does not work.
  void _noWay(Chat c, String why) {
    c.group!
      ..joining = null
      ..invitedBy = null;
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
    if (g.conflict) return;
    if (what == 'transfer' || what == 'out' || what == 'bye') {
      final record = words['transfer'];
      if (record is Map<String, dynamic> &&
          g.isIn &&
          g.members[from]?.isIn == true) {
        await _handoff(c, g, record, from);
      }
      if (what == 'transfer' || g.conflict) return;
    }
    if (g.paused && what != 'lost' && what != 'bye') return;
    if (what == 'list') {
      final first = g.myself == null, title = g.name, life = g.life;
      final before = first ? <String, Role>{} : _rolesOf(c);
      final removals = g.removals;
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
      if (words.containsKey('transfer')) return;
      if (first) {
        final preview = Group(me: g.me, joining: from), offer = words['pair'];
        if (offer is! Map<String, dynamic> || !preview.take(from, words)) {
          return;
        }
        final owner = preview.owner!;
        if (!_authentic(owner.card!, g.me, '', offer) ||
            await transport?.attachPair(c.id, owner.id, offer, link: from) !=
                true) {
          return;
        }
      }
      if (!g.take(from, words)) return;
      if (first) {
        g
          ..joining = null
          ..invitedBy = null;
      }

      if (removals != g.removals) {
        _differ.clear();
        _told.clear();
      }
      _changed(c, before, by: from);
      if (first) {
        _line(c, 'You joined');
        _sync(c, g.owner!.id);
      } else if (title != g.name) {
        _line(c, '${_called(g, from)} named the group “${g.name}”');
      }
      if (!first && life != g.life) {
        _line(c, Store._lifeLine(_called(g, from), g.life));
      }
      await _commit();
      _settleGroup(c);
      await _missingPairs(c);
      _sendNames(c);
      return _commit(notify: false);
    }
    final m = g.members[from];
    if (!g.isIn || m == null || !m.isIn) return;
    if (what == 'name' || what == 'nameApplied') {
      final version = words['version'];
      if (version is! int ||
          version < 1 ||
          version > 9999999999 ||
          from == g.me) {
        return;
      }
      if (what == 'nameApplied') return _nameApplied(c, from, version);
      final name = words['name'];
      if (name is! String || name != cleanName(name)) return;
      final face = words['face'];
      if (face != null &&
          (face is! String || face != '' && _facePart(face) == null)) {
        return;
      }
      if (version > m.nameVersion) {
        final nextFace = face == null
            ? m.face
            : face == ''
            ? null
            : face as String;
        _identityNotice(c, m.name, name, picture: nextFace != m.face);
        m.nameVersion = version;
        m.name = name;
        if (face != null) {
          m.face = nextFace;
          m.faceUpdated = true;
        }
        await _commit();
      }
      _groupNameNote(c, from, version, null);
      return;
    }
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
      final proof = me.checkProof(memberCard(c, m)!, base64Decode(words['b']));
      if (proof == null) return;
      m.proof = base64Encode(proof);
      return _commit();
    }
    if (what == 'verified') {
      m.verifiedMe = true;
      return _commit();
    }
    if (what == 'bye') {
      final id = words['who'] as String? ?? from;
      final leaver = g.members[id];
      if (leaver == null || !leaver.isIn || id == g.me) return;
      final proof = words['proof'] as String?;
      if (proof == null ||
          leaver.card == null ||
          !account.validDecision(leaver.card!, 0, '', proof)) {
        return;
      }
      g.departures[id] = proof;
      final before = _rolesOf(c);
      if (!g.leave(id)) return;
      _changed(c, before, by: id);
      if (g.isOwner) {
        g.removals++;
        return _sendList(c);
      }
      _settleGroup(c);
      return _commit();
    }
    if (what == 'out') {
      if (m.role != Role.owner) return;
      final before = _rolesOf(c);
      g.change(g.myself!, Role.gone);
      _changed(c, before, by: from);
      g.outbox.clear();
      _settleGroup(c);
      return _commit();
    }
    if (what == 'intro') return _intro(c, from, words);
    if (what == 'key') {
      final offer = words['pair'];
      if (offer is Map<String, dynamic> &&
          m.card != null &&
          _authentic(m.card!, g.me, '', offer)) {
        await transport?.attachPair(c.id, from, offer);
      }
      return;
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
        if (record['rev'] > rev && _includes(record['state'], from)) {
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

  // The signature covers the old term, chosen successor and the complete
  // roster, including each recipient's fresh, group-specific membership key.
  String _decision(int previous, String next, Map<String, dynamic> state) =>
      jsonEncode([
        'handoff',
        previous,
        next,
        '${sha256.convert(utf8.encode(jsonEncode(state)))}',
      ]);

  bool _includes(Map<String, dynamic> state, String slot) =>
      (state['m'] as List).any((raw) => IdCard.read(raw['c'])?.id == slot);

  Future<void> _handoff(
    Chat c,
    Group g,
    Map<String, dynamic> record,
    String via,
  ) async {
    final signer = g.members[record['from']]?.card,
        next = record['next'],
        rev = record['rev'],
        prev = record['prev'],
        state = record['state'];
    if (signer == null ||
        next is! String ||
        next == signer.id ||
        !Invite.isValidId(next) ||
        rev is! int ||
        rev < 2 ||
        rev > 1 << 40 ||
        prev is! int ||
        prev < 0 ||
        prev >= rev ||
        state is! Map<String, dynamic> ||
        state['rev'] != rev ||
        state['term'] != rev ||
        record['proof'] is! String ||
        !_includes(state, g.me)) {
      return;
    }
    final binding = _decision(prev, next, state);
    if (!account.validDecision(signer, rev, binding, record['proof'])) return;
    for (final prior in g.transfers) {
      if (prior['prev'] != prev || prior['from'] != signer.id) continue;
      if (_decision(prev, prior['next'], prior['state']) != binding) {
        g.conflict = true;
        _line(c, 'Conflicting ownership records. This group is paused.');
        await _commit();
      }
      return;
    }
    if (rev <= g.revision || prev < g.term || signer.id != g.owner?.id) return;
    if (prev > g.term) {
      // Only a signature by the currently trusted owner can pause the group.
      g.gap ??= record;
      _sync(c, via);
      return _commit();
    }
    final before = _rolesOf(c);
    if (!g.take(signer.id, state, successor: next)) return;
    g.remember(record);
    _changed(c, before, by: signer.id);
    final pending = g.gap;
    if (pending != null && pending['prev'] <= g.term) g.gap = null;
    await _commit();
    _settleGroup(c);
    if (pending != null && g.gap == null && pending['rev'] > g.revision) {
      await _handoff(c, g, pending, via);
    }
    if (g.paused) return;
    await _missingPairs(c);
    if (!g.isOwner && g.owner != null && via != signer.id) {
      _sync(c, g.owner!.id);
    }
    await _commit(notify: false);
  }

  static String? _facePart(String? face) =>
      face != null && isFace(face) && !face.contains('|') ? face : null;

  // Messages -----------------------------------------------------------------

  // The authenticated pair identifies the only member a rename can affect.
  void _groupNameNote(Chat c, String peer, int version, String? name) {
    final g = c.group!;
    if (!c.open || g.members[peer]?.isIn != true) return;
    final id = name == null ? newId() : c.nameChange;
    if (id == null) return;
    transport?.sendRaw(
      g.me,
      peer,
      _tag(id, peer),
      () => _wordsOf(id, {
        'o': name == null ? 'nameApplied' : 'name',
        'version': version,
        'name': ?name,
        // An absent field is a legacy rename. An empty one clears the avatar.
        if (name != null) 'face': _drawn(c) ?? '',
      }),
    );
  }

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
    final to = transport, file = m.file;
    if (to == null || c.group!.paused) return;
    if (file == null) return _sendWords(c, m, peer);
    final me = c.group!.me, i = to.nextPart(me, peer, m.id);
    if (!_canSendPart(me, peer, m.id)) return;
    if (i == file.$2) return _sendWords(c, m, peer);
    if (i > file.$2) return;
    final bytes = await files?.part(file.$1, i);
    if (bytes == null || to != transport || !_canSendPart(me, peer, m.id)) {
      return;
    }
    final part = Part(m.id, file.$1, i, bytes);
    to.sendRaw(me, peer, _tag(part.id, peer), part.encode);
  }

  void _sendWords(Chat c, Message m, String peer) {
    if (c.group!.paused) return;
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

  void _post(Chat c, Map<String, dynamic> words, Set<String> to) {
    if (to.isEmpty ||
        c.group!.paused &&
            !const {'lost', 'bye', 'transfer'}.contains(words['o'])) {
      return;
    }
    final out = Outgoing(newId(), words, {...to});
    c.group!.outbox.add(out);
    for (final peer in out.to) {
      _sendPosted(c, out, peer);
    }
  }

  static Uint8List _wordsOf(String id, Map<String, dynamic> words) => utf8
      .encode(jsonEncode({'v': wireVersion, 'k': 'pairs', 'id': id, ...words}));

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
      if (g.paused) {
        if (!g.conflict && peer == null) {
          for (final m in g.others) {
            _sync(c, m.id);
          }
        }
        continue;
      }
      if (g.joining != null) {
        if (peer == null || peer == g.joining) _knock(c);
        continue;
      }
      if (peer == null) {
        _settleGroup(c);
        _alone(() async {
          await _missingPairs(c);
        });
      }
      _sendNames(c, peer);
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
        if (transport?.nextPart(g.me, peer, message) == i + 1) {
          _sendTo(c, m, peer);
        }
        return;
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
    if (!g.isIn ||
        g.paused ||
        who == null ||
        !who.isIn ||
        !wroteIt(who.id, m.id)) {
      return;
    }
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
    if (who.nameVersion == 0 && who.name == newFriend) who.name = e.name;
    if (!who.faceUpdated) who.face = _facePart(e.face) ?? who.face;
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
      final record = g.transfers
          .where((r) => r['from'] == e.key && _includes(r['state'], from))
          .lastOrNull;
      _post(
        c,
        {'o': 'bye', 'who': e.key, 'proof': e.value, 'transfer': ?record},
        {from},
      );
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
