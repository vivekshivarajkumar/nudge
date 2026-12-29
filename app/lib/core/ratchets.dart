import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:shared_preferences/shared_preferences.dart';

import 'crypto.dart';
import 'mailbox.dart';
import 'ratchet.dart';

/// What there is between a mailbox of this phone and one other person: the
/// ratchet they use, and everything that may still turn into one.
///
/// In a group both may start at once, and somebody else may start in the name
/// of a member. No packet says which start is real. So all of them stay side by
/// side, each gets its own check, and only the owner of the ID can answer that.
class Talk {
  final String me, peer;

  /// Is certain on this side. All words go here.
  Ratchet? now;

  /// Starts that are not certain, and what was given up for [now]. The oldest
  /// first, with when they came and until when they are kept.
  final List<_Kept> _others;
  Talk(this.me, this.peer, [this.now, List<_Kept>? others])
    : _others = others ?? [];

  /// Longer than the server keeps mail.
  static const _keepFor = Ratchet.keepFor;

  /// More of them only come from somebody who wants to be a nuisance.
  static const mostInDoubt = 4;

  Iterable<Ratchet> get all => [?now, for (final o in _others) o.ratchet];

  /// What this phone started, as long as they have not answered.
  Ratchet? get mine => all.where((r) => r.startedHere && r.opening).firstOrNull;

  /// What they started, as long as it may have been somebody else.
  Iterable<Ratchet> get inDoubt => all.where((r) => r.doubt);

  /// What to write with.
  Ratchet? get out => now ?? mine;

  Ratchet? startedWith(Uint8List start) =>
      all.where((r) => listEquals(r.start, start)).firstOrNull;

  /// Since when somebody waits for a check to be answered.
  int? get checkingSince => _others
      .where((o) => o.ratchet.doubt)
      .map((o) => o.at)
      .fold(null, (a, b) => a == null || b < a ? b : a);

  void add(Ratchet r, int at) {
    _others.add(_Kept(r, at));
    final doubted = _others.where((o) => o.ratchet.doubt).toList();
    for (final o in doubted.take(max(0, doubted.length - mostInDoubt))) {
      _others.remove(o);
    }
  }

  /// Puts [r] in its place after it has opened something. If two starts were
  /// real, both phones take the one that the smaller ID made.
  void settle(Ratchet r, int at) {
    if (!r.certain || r == now) return;
    final i = _others.indexWhere((o) => o.ratchet == r);
    if (now case final had?) {
      if (i >= 0) _others[i].until ??= at + _keepFor.inMilliseconds;
      if (!_goesFirst(r, had)) return;
      _others.add(_Kept(had, at)..until = at + _keepFor.inMilliseconds);
    }
    _others.removeWhere((o) => o.ratchet == r);
    now = r;
    for (final o in _others) {
      o.until ??= at + _keepFor.inMilliseconds;
    }
  }

  String _starter(Ratchet r) => r.startedHere ? me : peer;
  bool _goesFirst(Ratchet r, Ratchet had) =>
      _starter(r).compareTo(_starter(had)) < 0;

  void _tidy(int at) =>
      _others.removeWhere((o) => o.until != null && o.until! < at);
}

class _Kept {
  final Ratchet ratchet;
  final int at;
  int? until;
  _Kept(this.ratchet, this.at);
}

/// Every [Talk], kept encrypted on this phone. It belongs to a pair of IDs,
/// ours and theirs, and is worth nothing for any other pair. Only call inside
/// the transport's serial executor.
///
/// Every use starts from what was saved last. If something fails halfway, the
/// message can come again and still be opened.
class Ratchets {
  final Account account;
  final SharedPreferences prefs;
  final _saved = <String, Map<String, dynamic>>{};
  static const _prefix = 'ratchet.';

  Ratchets(this.account, this.prefs) {
    for (final key in prefs.getKeys().where((k) => k.startsWith(_prefix))) {
      final Map<String, dynamic> record = jsonDecode(
        account.openLocal(prefs.getString(key)!),
      );
      if (_slot(record['me'], record['peer']) != key) {
        throw StateError('Incorrect ratchet');
      }
      _saved[key] = record;
    }
  }

  String _slot(String me, String peer) =>
      '$_prefix${Hmac(sha256, account.sessionKey).convert(ascii.encode('$me$peer'))}';

  /// [opened] is the packet that it has just opened.
  Future<void> save(Mailbox box, Talk talk, {Uint8List? opened}) async {
    final slot = _slot(box.id, talk.peer);
    final done = [...?(_saved[slot]?['done'] as List?)];
    // In a group nobody can tell whose a strange packet would be.
    if (opened != null && box.group == null) done.add(_short(opened));
    if (done.length > _mostDone) done.removeRange(0, done.length - _mostDone);
    talk._tidy(DateTime.now().millisecondsSinceEpoch);
    final record = {
      'me': box.id,
      'peer': talk.peer,
      if (talk.now case final now?) 'now': now.toJson(),
      if (talk._others.isNotEmpty)
        'others': [
          for (final o in talk._others) [o.ratchet.toJson(), o.at, o.until],
        ],
      if (done.isNotEmpty) 'done': done,
    };
    final value = account.sealLocal(jsonEncode(record));
    if (!await prefs.setString(slot, value)) {
      throw StateError('Could not save a ratchet');
    }
    _saved[slot] = record;
  }

  /// The server gives a packet again when it did not hear that it came.
  static const _mostDone = 40;
  static String _short(Uint8List packet) =>
      base64Encode(sha256.convert(packet).bytes.sublist(0, 9));

  /// Whether it was opened here before.
  bool had(Mailbox box, String peer, Uint8List packet) =>
      (_saved[_slot(box.id, peer)]?['done'] as List?)?.contains(
        _short(packet),
      ) ??
      false;

  /// Empty until one of the two has started.
  Talk of(Mailbox box, String peer) {
    final record = _saved[_slot(box.id, peer)];
    Ratchet load(Object? state) =>
        Ratchet.load(box.account, peer, state as Map<String, dynamic>);
    return Talk(
      box.id,
      peer,
      record?['now'] == null ? null : load(record!['now']),
      [
        for (final [state, at, until] in record?['others'] as List? ?? const [])
          _Kept(load(state), at as int)..until = until as int?,
      ],
    );
  }

  /// Whose packet this is. It does not say so itself, only which mailbox it
  /// was for.
  (Talk, Ratchet)? find(Mailbox box, Uint8List packet) {
    final start = Ratchet.startIn(packet);
    for (final peer in box.people.keys) {
      final talk = of(box, peer);
      for (final r in talk.all) {
        if (start == null
            ? r.fits(packet)
            : !r.startedHere && listEquals(r.start, start)) {
          return (talk, r);
        }
      }
    }
    return null;
  }

  Future<void> forget(Mailbox box, [String? peer]) async {
    for (final MapEntry(:key, :value) in _saved.entries.toList()) {
      if (value['me'] != box.id || peer != null && value['peer'] != peer) {
        continue;
      }
      _saved.remove(key);
      await prefs.remove(key);
    }
  }
}
