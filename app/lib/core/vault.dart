import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import 'chat_log.dart';
import 'crypto.dart';
import 'phone.dart';

/// Hidden chats, locked with the pattern itself.
///
/// They have a random key of their own, and that key is locked with a slow hash
/// of the pattern and a secret from the phone's secure storage. Without the
/// pattern (or the finger, see Fingerprint.kt) the app cannot read them either.
///
/// Messages still arrive while it is locked. They go through a slot: anybody
/// can put something in with the public key, and only the open vault gets it out.
class Vault {
  static const _name = saved;
  static const saved = 'vault';

  /// Argon2id. Tests make it cheap.
  static var ops = 3, mem = 64 << 20;

  final Account _account;
  final SharedPreferences _prefs;

  final Directory dir;
  final Map<String, dynamic> _about;
  Vault._(this._account, this._prefs, this.dir, this._about);

  static Directory _in(Directory chats) => Directory('${chats.path}/hidden');

  /// Null when no pattern was set.
  static Vault? load(Account a, SharedPreferences prefs, Directory chats) {
    final saved = prefs.getString(_name);
    if (saved == null) return null;
    return Vault._(a, prefs, _in(chats), jsonDecode(saved));
  }

  /// A new one and its key. It counts once [remember] is done.
  static Future<(Vault, Uint8List)> make(
    Account a,
    SharedPreferences prefs,
    Directory chats,
    List<int> dots,
  ) async {
    final dir = _in(chats);
    // Left by an attempt that never finished: the chats are still elsewhere.
    if (await dir.exists()) await dir.delete(recursive: true);
    final key = _random(32), salt = _random(16);
    final slot = a.kemPair();
    final v = Vault._(a, prefs, dir, {
      'salt': base64Encode(salt),
      'ops': ops,
      'mem': mem,
      'slot': base64Encode(slot.public),
      'opens': base64Encode(a.lock(slot.secret, key)),
    });
    final by = await v._stretch(dots);
    v._about['key'] = base64Encode(a.lock(key, by));
    wipe(by);
    wipe(slot.secret);
    return (v, key);
  }

  static Uint8List _random(int n) {
    final r = Random.secure();
    return Uint8List.fromList(List.generate(n, (_) => r.nextInt(256)));
  }

  static void wipe(Uint8List secret) => secret.fillRange(0, secret.length, 0);

  Future<Uint8List> _stretch(List<int> dots) => _account.fromPattern(
    dots.join('-'),
    base64Decode(_about['salt']),
    ops: _about['ops'],
    mem: _about['mem'],
  );

  Future<void> remember() async {
    if (!await _prefs.setString(_name, jsonEncode(_about))) {
      throw StateError('the pattern could not be saved');
    }
  }

  /// The key, or null when it is another pattern. Slow on purpose.
  Future<Uint8List?> keyOf(List<int> dots) async {
    final by = await _stretch(dots);
    try {
      return _account.unlock(base64Decode(_about['key']), by);
    } catch (_) {
      return null;
    } finally {
      wipe(by);
    }
  }

  /// The key again, locked by Android until a known finger touches the reader.
  Uint8List? get finger =>
      _about['finger'] == null ? null : base64Decode(_about['finger']);
  Future<void> setFinger(Uint8List? locked) {
    locked == null
        ? _about.remove('finger')
        : _about['finger'] = base64Encode(locked);
    return remember();
  }

  // Open ---------------------------------------------------------------------

  Uint8List? _opens;

  Future<ChatLog> open(Uint8List key) async {
    final log = await ChatLog.open(dir, _account, key: Uint8List.fromList(key));
    _opens = _account.unlock(base64Decode(_about['opens']), key);
    return log;
  }

  void shut() {
    if (_opens case final secret?) wipe(secret);
    _opens = null;
  }

  // The slot -----------------------------------------------------------------

  Uint8List seal(Uint8List plain) {
    final a = _account.kemAnswer(base64Decode(_about['slot']));
    final locked = _account.lock(plain, a.shared);
    wipe(a.shared);
    // Under the phone's own key too, so only this app can put something in.
    return _account.sealRecord(Uint8List.fromList([...a.answer, ...locked]));
  }

  /// Throws while it is shut.
  Uint8List unseal(Uint8List sealed) {
    final all = _account.openRecord(sealed);
    const n = Account.kemAnswerBytes;
    final shared = _account.kemOpen(
      Uint8List.sublistView(all, 0, n),
      _opens ?? (throw StateError('shut')),
    );
    try {
      return _account.unlock(Uint8List.sublistView(all, n), shared);
    } finally {
      wipe(shared);
    }
  }

  File get _waiting => File('${dir.path}/waiting');
  Future<void> _puts = Future.value();

  /// Done with everything that was put in so far.
  Future<void> get settled => _puts;

  /// Completes when it is on disk.
  Future<void> put(Map<String, Object?> what) {
    final record = seal(utf8.encode(jsonEncode(what)));
    final done = _puts.then((_) => _append(record));
    _puts = done.catchError((_) {});
    return done;
  }

  int? _good;
  Future<void> _append(Uint8List record) async {
    await dir.create(recursive: true);
    final good = _good ??= await _waiting.exists()
        ? _frames(await _waiting.readAsBytes()).$2
        : 0;
    final f = await _waiting.open(mode: FileMode.append);
    try {
      // Half a record from a phone that died would hide what comes after it.
      if (await f.length() > good) await f.truncate(good);
      await f.setPosition(good);
      final size = ByteData(4)..setUint32(0, record.length);
      await f.writeFrom([...size.buffer.asUint8List(), ...record]);
      await f.flush();
      _good = good + 4 + record.length;
    } finally {
      await f.close();
    }
  }

  static (List<Uint8List>, int) _frames(Uint8List data) {
    final view = ByteData.sublistView(data), all = <Uint8List>[];
    var at = 0;
    while (data.length - at >= 4) {
      final end = at + 4 + view.getUint32(at);
      if (end > data.length) break;
      all.add(Uint8List.sublistView(data, at + 4, end));
      at = end;
    }
    return (all, at);
  }

  /// What came through the slot, oldest first.
  Future<List<Map<String, dynamic>>> waiting() async {
    if (!await _waiting.exists()) return [];
    final all = <Map<String, dynamic>>[];
    for (final record in _frames(await _waiting.readAsBytes()).$1) {
      try {
        all.add(jsonDecode(utf8.decode(unseal(record))));
      } catch (_) {
        // Damaged. The others are fine.
      }
    }
    return all;
  }

  Future<void> emptySlot() async {
    if (await _waiting.exists()) await _waiting.delete();
    _good = null;
  }

  /// Everything in here goes, and the pattern stays.
  Future<void> clear() async {
    shut();
    await _puts;
    _good = null;
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  /// The pattern is forgotten, and with it everything in here.
  Future<void> destroy() async {
    shut();
    await _prefs.remove(_name);
    await _puts;
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}

/// Wrong patterns cost time, also after a restart. It counts by the clock that
/// runs since the phone was switched on, which nobody can set.
class Tries {
  final SharedPreferences _prefs;
  Tries(this._prefs);

  static const free = 5;
  static const waits = [30, 60, 300, 900, 3600];
  static Future<int> Function() uptime = () => Phone.uptime;

  (int, int) get _saved {
    final all = _prefs.getString('tries')?.split('|') ?? const ['0', '0'];
    return (int.parse(all[0]), int.parse(all[1]));
  }

  /// Seconds until the next try.
  Future<int> left() async {
    final (n, at) = _saved;
    if (n < free) return 0;
    final now = await uptime();
    // Less than before means the phone restarted, so wait from there.
    final gone = now >= at ? now - at : now;
    final wait = waits[min(n - free, waits.length - 1)] * 1000;
    return max(0, ((wait - gone) / 1000).ceil());
  }

  /// Before looking whether it was right, so closing the app saves nobody.
  Future<void> add() async =>
      _prefs.setString('tries', '${_saved.$1 + 1}|${await uptime()}');
  Future<void> clear() async => _prefs.remove('tries');
}
