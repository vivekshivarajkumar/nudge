part of 'store.dart';

/// Local disclosure policy. Neither relay confirmations nor ratchet traffic
/// pass through this extension.
extension ActivityStore on Store {
  void setPreference(Chat c, Activity feature, Preference value) {
    if (!_chats.contains(c) || c.isDemo || c.sealed) return;
    final last = c.shares(Activity.lastSeen, profile);
    c.choose(feature, value);
    _respectChoices(c, last);
    _commit();
  }

  Iterable<String> _peers(Chat c) sync* {
    if (!c.open || c.isDemo) return;
    if (c.group case final g?) {
      for (final m in g.others) {
        yield m.id;
      }
    } else {
      yield c.id;
    }
  }

  void _respectChoices(Chat c, bool sharedLast) {
    if (!c.shares(Activity.delivery, profile)) {
      _telling.remove(c.id)?.cancel();
      c.got = c.gotNote = null;
    }
    if (!c.shares(Activity.read, profile)) c.telling = null;
    c.group?.outbox.removeWhere(
      (o) =>
          o.words?['o'] == 'seen' && !c.shares(Activity.read, profile) ||
          o.words?['o'] == 'delivered' && !c.shares(Activity.delivery, profile),
    );
    for (final peer in _peers(c)) {
      if (!c.shares(Activity.typing, profile)) _stopTyping(peer);
      if (!c.shares(Activity.lastSeen, profile)) {
        c.lastActive = c.lastSeen = null;
        c.group?.members[peer]?.lastSeen = null;
      }
      final hide = !c.shares(Activity.online, profile);
      if (hide) _here.remove(peer)?.cancel();
      if ((hide && _answered.remove(peer) != null) ||
          (sharedLast && !c.shares(Activity.lastSeen, profile))) {
        _live(c, peer, NoteKind.gone, 'hide');
      }
    }
  }

  void _live(Chat c, String peer, NoteKind kind, [String body = '']) {
    final note = Note(kind, newId(), body);
    if (c.group case final g?) {
      if (!g.paused) transport?.sendLive(g.me, peer, note);
    } else {
      transport?.sendNote(peer, note);
    }
  }

  bool isHere(Chat c) => online && _peers(c).any(_here.containsKey);
  bool isTyping(Chat c) =>
      _typing.containsKey(c.id) || _peers(c).any(_typing.containsKey);
  String? lastSeen(Chat c) =>
      c.lastSeen == null || !c.shares(Activity.lastSeen, profile)
      ? null
      : lastSeenText(c.lastSeen!, DateTime.now());

  String? memberActivity(Chat c, Member m) {
    if (m.id == c.group?.me || !m.isIn) return null;
    if (_typing.containsKey(m.id)) return 'typing…';
    if (online && _here.containsKey(m.id)) return 'Online';
    if (m.lastSeen case final at? when c.shares(Activity.lastSeen, profile)) {
      return lastSeenText(at, DateTime.now());
    }
    return null;
  }

  void _ask(Chat c) {
    _asking?.cancel();
    if (!c.open || c.isDemo || transport == null) return;
    void ask() {
      if (_away || !c.shares(Activity.online, profile)) return;
      for (final peer in _peers(c)) {
        _answered[peer] = DateTime.now();
        _live(c, peer, NoteKind.here, 'ask');
      }
    }

    ask();
    _asking = Timer.periodic(Store._askEvery, (_) {
      ask();
      _activityChanged();
    });
  }

  void _activity(Chat c, Note n) {
    final peer = n.from;
    if (!c.open || !_peers(c).contains(peer)) return;
    if (n.kind == NoteKind.typing) {
      if (!c.shares(Activity.typing, profile)) return;
      _typed(peer);
    } else if (n.kind == NoteKind.gone) {
      _here.remove(peer)?.cancel();
      final age = n.body.isEmpty ? 0 : int.tryParse(n.body);
      final at =
          !c.shares(Activity.lastSeen, profile) ||
              age == null ||
              age < 0 ||
              age > 400000000
          ? null
          : DateTime.now().subtract(Duration(seconds: age));
      if (c.direct) c.lastSeen = at;
      c.group?.members[peer]?.lastSeen = at;
      _commit();
      return;
    } else if (n.kind == NoteKind.here) {
      if (c.shares(Activity.online, profile)) {
        _here.remove(peer)?.cancel();
        _here[peer] = Timer(Store._askEvery * 2.5, () {
          _here.remove(peer);
          _activityChanged();
        });
      }
      if (n.body == 'ask') {
        final now = DateTime.now(), before = _answered[peer];
        if (before == null || now.difference(before).inSeconds.abs() >= 3) {
          if (c.shares(Activity.online, profile) && !_away) {
            _answered[peer] = now;
            _live(c, peer, NoteKind.here);
          } else if (c.shares(Activity.lastSeen, profile) &&
              c.lastActive != null) {
            final ago = max(0, now.difference(c.lastActive!).inSeconds);
            _live(c, peer, NoteKind.gone, '$ago');
          }
        }
      }
    }
    _activityChanged();
  }

  void _awayActivity() {
    final now = DateTime.now();
    var changed = false;
    for (final c in _chats.where((c) => c.open && !c.isDemo && !c.sealed)) {
      final last = c.shares(Activity.lastSeen, profile);
      if (last) {
        c.lastActive = now;
        changed = true;
      }
      for (final peer in _peers(c)) {
        final at = _answered[peer];
        if (last || at != null && now.difference(at) <= Store._askEvery * 3) {
          _live(c, peer, NoteKind.gone, last ? '0' : 'hide');
        }
      }
    }
    _answered.clear();
    if (changed) _commit(notify: false);
  }

  void typing(Chat c) {
    if (!c.open || !c.shares(Activity.typing, profile)) return;
    final now = DateTime.now(), before = _typedAt[c.id];
    if (before != null && now.difference(before).inSeconds.abs() < 4) return;
    _typedAt[c.id] = now;
    for (final peer in _peers(c)) {
      _live(c, peer, NoteKind.typing);
    }
  }

  void _stopTyping(String? id) => _typing.remove(id)?.cancel();

  @visibleForTesting
  void typed(Chat c) => _typed(c.id);

  void _typed(String id) {
    _stopTyping(id);
    _typing[id] = Timer(const Duration(seconds: 6), () {
      _stopTyping(id);
      _activityChanged();
    });
  }

  void _tellSeen(Chat c) {
    if (!c.open || !c.shares(Activity.read, profile)) return;
    if (c.group case final g?) {
      for (final peer in g.others) {
        final m = c.messages.reversed
            .where(
              (m) =>
                  !m.mine && !m.isLine && m.doubt == null && m.from == peer.id,
            )
            .firstOrNull;
        if (m == null || peer.told == m.id) continue;
        peer.told = m.id;
        _post(c, {'o': 'seen', 'i': m.id}, {peer.id});
      }
      return;
    }
    if (!c.direct) return;
    final newest = c.messages.where((m) => !m.mine && !m.isLine).lastOrNull;
    if (newest == null || newest.id == c.told) return;
    c.told = newest.id;
    c.telling = newId();
    transport?.sendNote(c.id, Note(NoteKind.seen, c.telling!, c.told!));
  }

  void _tellDelivered(Chat c, [String? newest]) {
    if (!c.open || _emptying || !c.shares(Activity.delivery, profile)) return;
    if (c.group case final g?) {
      final m = newest == null ? null : c.message(newest);
      final peer = m?.from;
      if (peer != null && m?.doubt == null && g.members[peer]?.isIn == true) {
        _post(c, {'o': 'delivered', 'i': newest}, {peer});
      }
      return;
    }
    if (!c.direct) return;
    c.got =
        newest ??
        c.messages.where((m) => !m.mine && !m.kind.localOnly).lastOrNull?.id;
    if (c.got == null) return;
    c.gotNote = newId();
    _telling[c.id]?.cancel();
    _telling[c.id] = Timer(const Duration(milliseconds: 250), () {
      _telling.remove(c.id);
      _sendDelivered(c);
    });
  }

  void _sendDelivered(Chat c) {
    final id = c.gotNote, got = c.got;
    if (id == null || got == null || !_chats.contains(c)) return;
    if (!c.shares(Activity.delivery, profile)) return;
    transport?.sendNote(c.id, Note(NoteKind.delivered, id, got));
  }
}
