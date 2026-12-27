import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import 'crypto.dart';
import 'models.dart';

/// Everything the app remembers, as an encrypted list of changes. Saving adds
/// only what is different to the end of one file, so it costs the same with ten
/// messages as with a hundred thousand. Now and then the file is written anew
/// without what is outdated or deleted.
///
/// A record is its length (4 bytes) and one sealed batch. A batch is kept whole
/// or not at all, also when the phone dies halfway. Hidden chats are sealed
/// with their own key inside it.
class ChatLog {
  final Directory dir;
  final Account account;

  /// For hidden chats, see vault.dart. Null means the phone's own key.
  final Uint8List? key;
  ChatLog._(this.dir, this.account, this.key);

  static const _magic = [0x4e, 0x44, 0x47, 0x31]; // NDG1
  static const _biggest = 1 << 28;

  File get _file => File('${dir.path}/log');
  int _size = 0, _wasted = 0;
  RandomAccessFile? _open;
  var _closed = false;

  /// What was saved, in the shape of [snapshot]. Null when nothing was.
  Map<String, dynamic>? saved;

  /// Reads what is there. Something this phone cannot read is put aside, never
  /// deleted.
  static Future<ChatLog> open(
    Directory dir,
    Account account, {
    Uint8List? key,
  }) async {
    final log = ChatLog._(dir, account, key);
    await dir.create(recursive: true);
    if (await log._file.exists()) {
      final data = await log._file.readAsBytes();
      final (state, good) = log._replay(data);
      if (good < data.length) {
        // Half a record at the end is a save that never finished. More than
        // that is damage, so keep a copy.
        if (!_isTorn(data, good))
          await log._file.copy('${dir.path}/unreadable');
        if (good > 0) {
          final f = await log._file.open(mode: FileMode.append);
          await f.truncate(good);
          await f.close();
        } else {
          await log._file.delete();
        }
      }
      log
        ..saved = state
        .._size = good;
    }
    return log;
  }

  static bool _isTorn(Uint8List d, int at) {
    if (at == 0) return d.length < 8;
    if (d.length - at < 4) return true;
    return ByteData.sublistView(d).getUint32(at) > d.length - at - 4;
  }

  (Map<String, dynamic>?, int) _replay(Uint8List data) {
    if (data.length < 4 || !listEquals(data.sublist(0, 4), _magic)) {
      return (null, 0);
    }
    final view = ByteData.sublistView(data);
    final state = <String, dynamic>{};
    final chats = <String, _Kept>{};
    var at = 4, first = true;
    while (data.length - at >= 4) {
      final n = view.getUint32(at);
      if (n > _biggest || at + 4 + n > data.length) break;
      try {
        final batch = _unseal(
          Uint8List.sublistView(data, at + 4, at + 4 + n),
          false,
        );
        final hidden = batch['h'] == null
            ? null
            : _unseal(base64Decode(batch['h']), true);
        state.addAll(batch['set'] ?? const {});
        for (final (part, secret) in [(batch, false), (hidden, true)]) {
          if (part != null) _apply(chats, part, secret);
        }
      } catch (_) {
        break;
      }
      at += 4 + n;
      first = false;
    }
    if (first) return (null, 0);
    state['chats'] = [for (final c in chats.values) c.toJson()];
    return (state, at);
  }

  void _apply(Map<String, _Kept> chats, Map<String, dynamic> part, bool h) {
    for (final id in part['x'] ?? const []) {
      chats.remove(id);
    }
    for (final MapEntry(:key, :value) in _map(part['c']).entries) {
      (chats[key] ??= _Kept())
        ..json = value
        ..json['h'] = h;
    }
    for (final MapEntry(:key, :value) in _map(part['d']).entries) {
      for (final m in value) {
        chats[key]!.messages.remove(m);
      }
    }
    for (final MapEntry(:key, :value) in _map(part['m']).entries) {
      for (final m in value) {
        chats[key]!.messages[_keyOf(m['m'], m['id'])] = m;
      }
    }
    for (final MapEntry(:key, :value) in _map(part['s']).entries) {
      chats[key]!.seen.addAll((value as List).cast<String>());
    }
  }

  static Map<String, dynamic> _map(Object? j) =>
      j == null ? const {} : j as Map<String, dynamic>;
  static String _keyOf(bool mine, String id) => mine ? '>$id' : '<$id';

  Uint8List _seal(Object json, bool hidden) {
    final plain = utf8.encode(jsonEncode(json));
    return key == null
        ? account.sealRecord(plain, hidden: hidden)
        : account.lock(plain, key!);
  }

  Map<String, dynamic> _unseal(Uint8List sealed, bool hidden) => jsonDecode(
    utf8.decode(
      key == null
          ? account.openRecord(sealed, hidden: hidden)
          : account.unlock(sealed, key!),
    ),
  );

  // Saving -------------------------------------------------------------------

  /// What the file has of each chat, and of everything else as text.
  final _known = <String, _Known>{};
  final _set = <String, String>{};

  /// The next save writes everything anew.
  var _anew = true;

  /// A save failed, so only a complete rewrite can follow it.
  var _broken = false;

  /// Makes the next save fail halfway, as a full disk does.
  @visibleForTesting
  var failNext = false;

  /// Whether the file has this chat, or will after what is being saved.
  bool has(String id) => _known.containsKey(id);

  /// Something was deleted, and is still in the file.
  var _leftovers = false;

  final _waiting = <(Uint8List, bool, Completer<void>)>[];
  Future<void>? _working;

  /// Saves what changed since the last time. Completes when it is on disk.
  Future<void> save(Map<String, Object?> rest, List<Chat> chats) {
    if (_closed) return Future.value();
    final hiddenMoved = chats.any(
      (c) => (_known[c.id]?.hidden ?? c.hidden) != c.hidden,
    );
    // A chat that was hidden must not stay readable under the ordinary key.
    final anew = _anew || hiddenMoved;
    if (anew) {
      _known.clear();
      _set.clear();
      _anew = _leftovers = false;
    }
    final set = <String, Object?>{};
    for (final MapEntry(:key, :value) in rest.entries) {
      final text = jsonEncode(value);
      if (_set[key] == text) continue;
      _set[key] = text;
      set[key] = value;
    }
    final open = _Batch(), secret = _Batch();
    final here = {for (final c in chats) c.id};
    for (final id in _known.keys.toList()) {
      if (here.contains(id)) continue;
      (_known.remove(id)!.hidden ? secret : open).removed.add(id);
      _leftovers = true;
    }
    for (final c in chats) {
      _compare(c, c.hidden ? secret : open, anew);
    }
    if (set.isEmpty && open.isEmpty && secret.isEmpty && !anew) {
      return _working ?? Future.value();
    }
    final record = _seal({
      if (set.isNotEmpty) 'set': set,
      ...open.toJson(),
      if (!secret.isEmpty) 'h': base64Encode(_seal(secret.toJson(), true)),
    }, false);
    final done = Completer<void>();
    _waiting.add((record, anew, done));
    _working ??= _work();
    return done.future;
  }

  void _compare(Chat c, _Batch into, bool anew) {
    final known = _known[c.id] ??= _Known(c.hidden);
    final about = jsonEncode(c.about());
    if (known.about != about) {
      known.about = about;
      into.chats[c.id] = c.about();
    }
    final changed = <Map<String, dynamic>>[];
    for (final m in c.messages) {
      final isNew = known.messages.add(_keyOf(m.mine, m.id));
      if (m.saved && !isNew) continue;
      m.saved = true;
      changed.add(m.toJson());
    }
    if (changed.isNotEmpty) into.messages[c.id] = changed;
    if (known.messages.length != c.messages.length) {
      final now = {for (final m in c.messages) _keyOf(m.mine, m.id)};
      final gone = known.messages.difference(now);
      if (gone.isNotEmpty) {
        into.deleted[c.id] = gone.toList();
        known.messages.removeAll(gone);
        _leftovers = true;
      }
    }
    if (c.seen.isNotEmpty && c.seen.last != known.lastSeen) {
      final from = known.lastSeen == null
          ? 0
          : c.seen.lastIndexOf(known.lastSeen!) + 1;
      into.seen[c.id] = c.seen.sublist(from);
      known.lastSeen = c.seen.last;
    }
  }

  Future<void> _work() async {
    while (_waiting.isNotEmpty) {
      final batch = [..._waiting];
      _waiting.clear();
      try {
        // Everything before a complete rewrite is in that rewrite.
        final from = batch.lastIndexWhere((b) => b.$2);
        if (from < 0 && _broken) throw StateError('after a failed save');
        if (from >= 0) {
          await _rewrite([for (final b in batch.skip(from)) b.$1]);
          _broken = false;
        } else {
          await _append([for (final b in batch) b.$1]);
        }
        for (final (_, _, done) in batch) {
          done.complete();
        }
      } catch (e) {
        // What is in the file is uncertain now.
        _broken = true;
        if (!_waiting.any((b) => b.$2)) _anew = true;
        for (final (_, _, done) in batch) {
          done.completeError(StateError('chats could not be saved'));
        }
      }
    }
    _working = null;
  }

  static Uint8List _framed(List<Uint8List> records, {bool head = false}) {
    final out = BytesBuilder(copy: false);
    if (head) out.add(_magic);
    for (final r in records) {
      out
        ..add((ByteData(4)..setUint32(0, r.length)).buffer.asUint8List())
        ..add(r);
    }
    return out.takeBytes();
  }

  Future<void> _append(List<Uint8List> records) async {
    final f = _open ??= await _file.open(mode: FileMode.append);
    final data = _framed(records);
    try {
      if (failNext) {
        failNext = false;
        await f.writeFrom(data, 0, data.length ~/ 2);
        throw const FileSystemException('No space left');
      }
      await f.writeFrom(data);
      await f.flush();
    } catch (_) {
      await _shut();
      rethrow;
    }
    _size += data.length;
    _wasted += data.length;
  }

  Future<void> _rewrite(List<Uint8List> records) async {
    await _shut();
    final data = _framed(records, head: true);
    final next = File('${dir.path}/log.new');
    await next.writeAsBytes(data, flush: true);
    await next.rename(_file.path);
    // The new name has to survive a power cut as well.
    final f = _open = await _file.open(mode: FileMode.append);
    await f.flush();
    _size = data.length;
    _wasted = 0;
  }

  Future<void> _shut() async {
    final f = _open;
    _open = null;
    try {
      await f?.close();
    } on FileSystemException {
      // It is opened again for the next save.
    }
  }

  /// Whether deleted or outdated things are worth throwing out. For a quiet
  /// moment, such as leaving the app.
  bool get untidy =>
      _leftovers ||
      _wasted > 1 << 20 ||
      _wasted > 1 << 16 && _wasted * 2 > _size;
  void tidyNext() => _anew = true;

  /// What was put aside because it could not be read.
  Future<void> dropUnreadable() async {
    final f = File('${dir.path}/unreadable');
    if (await f.exists()) await f.delete();
  }

  /// Whether the file can be read back and has all of [chats].
  Future<bool> holds(List<Chat> chats) async {
    try {
      final (state, good) = _replay(await _file.readAsBytes());
      if (state == null || good != await _file.length()) return false;
      final read = {for (final c in state['chats']) c['id']: Chat.fromJson(c)};
      String all(Chat c) => jsonEncode(Chat.fromJson(c.toJson()).toJson());
      return read.length == chats.length &&
          chats.every((c) => read[c.id] != null && all(read[c.id]!) == all(c));
    } catch (_) {
      return false;
    }
  }

  /// Logged out. Nothing is written after this.
  Future<void> destroy() async {
    _closed = true;
    await _working;
    await _shut();
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<void> close() async {
    _closed = true;
    key?.fillRange(0, key!.length, 0); // what is on its way is sealed already
    await _working;
    await _shut();
  }
}

class _Kept {
  Map<String, dynamic> json = {};
  final messages = <String, dynamic>{}; // in the order they came
  final seen = <String>[];
  Map<String, dynamic> toJson() => {
    ...json,
    'seen': seen.length > 2000 ? seen.sublist(seen.length - 2000) : seen,
    'ms': [...messages.values],
  };
}

class _Known {
  final bool hidden;
  String? about, lastSeen;
  final messages = <String>{};
  _Known(this.hidden);
}

class _Batch {
  final removed = <String>[];
  final chats = <String, Object>{}, messages = <String, Object>{};
  final deleted = <String, Object>{}, seen = <String, Object>{};
  bool get isEmpty =>
      removed.isEmpty &&
      chats.isEmpty &&
      messages.isEmpty &&
      deleted.isEmpty &&
      seen.isEmpty;
  Map<String, Object> toJson() => {
    if (removed.isNotEmpty) 'x': removed,
    if (chats.isNotEmpty) 'c': chats,
    if (deleted.isNotEmpty) 'd': deleted,
    if (messages.isNotEmpty) 'm': messages,
    if (seen.isNotEmpty) 's': seen,
  };
}
