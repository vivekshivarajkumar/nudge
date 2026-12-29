// Starts the app's store the way the app does, on a disk that is only memory.
// Real files would never finish in a widget test, where time stands still.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:nudge/core/chat_log.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/mailbox.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/looks/look_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

final class _Disk extends IOOverrides {
  final files = <String, List<int>>{};
  static bool _ours(String path) => path.startsWith('/memory/');
  @override
  File createFile(String path) =>
      _ours(path) ? _File(files, path) : super.createFile(path);
  @override
  Directory createDirectory(String path) =>
      _ours(path) ? _Folder(files, path) : super.createDirectory(path);
}

/// Only what the chat log and the vault use.
class _File implements File {
  final Map<String, List<int>> _all;
  @override
  final String path;
  _File(this._all, this.path);
  @override
  Uri get uri => Uri.file(path);
  List<int> get _data =>
      _all[path] ?? (throw FileSystemException('No such file', path));

  @override
  Future<bool> exists() async => _all.containsKey(path);
  @override
  Future<int> length() async => _data.length;
  @override
  Future<Uint8List> readAsBytes() async => Uint8List.fromList(_data);
  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async {
    _all[path] = [...bytes];
    return this;
  }

  @override
  Future<File> copy(String to) async => _File(_all, to).writeAsBytes(_data);
  @override
  Future<File> rename(String to) async {
    _all[to] = _data;
    _all.remove(path);
    return _File(_all, to);
  }

  @override
  Future<File> delete({bool recursive = false}) async {
    _all.remove(path);
    return this;
  }

  @override
  Future<RandomAccessFile> open({FileMode mode = FileMode.read}) async =>
      _Open(_all[path] ??= []);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Open implements RandomAccessFile {
  final List<int> _data;
  int _at;
  _Open(this._data) : _at = _data.length;

  @override
  Future<int> length() async => _data.length;
  @override
  Future<RandomAccessFile> setPosition(int to) async => this.._at = to;
  @override
  Future<RandomAccessFile> truncate(int length) async =>
      this.._data.length = length;
  @override
  Future<RandomAccessFile> writeFrom(
    List<int> from, [
    int start = 0,
    int? end,
  ]) async {
    final part = from.sublist(start, end);
    _data.replaceRange(_at, min(_at + part.length, _data.length), part);
    _at += part.length;
    return this;
  }

  @override
  Future<RandomAccessFile> flush() async => this;
  @override
  Future<void> close() async {}
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Folder implements Directory {
  final Map<String, List<int>> _all;
  @override
  final String path;
  _Folder(this._all, this.path);
  @override
  Stream<FileSystemEntity> list({
    bool recursive = false,
    bool followLinks = true,
  }) => Stream.fromIterable(_in.toList().map((p) => _File(_all, p)));
  Iterable<String> get _in => _all.keys.where((k) => k.startsWith('$path/'));

  @override
  bool existsSync() => _in.isNotEmpty;
  @override
  Future<bool> exists() async => existsSync();
  @override
  Future<Directory> create({bool recursive = false}) async => this;
  @override
  Future<Directory> delete({bool recursive = false}) async {
    _in.toList().forEach(_all.remove);
    return this;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Somebody who has the Ed25519 key of [real], and says they have another key
/// for the check. Its answers are opened with what [opens] has, and [says] is
/// whose card it sends.
class Thief implements Account {
  final Account real;
  final Account? opens;
  @override
  final Uint8List checkKey;
  @override
  final IdCard card;
  Thief(this.real, this.checkKey, {this.opens, IdCard? says})
    : card = says ?? real.card;
  @override
  String get id => card.id;
  @override
  ({Uint8List public, Uint8List secret}) kemPair() => real.kemPair();
  @override
  ({Uint8List answer, Uint8List shared}) kemAnswer(Uint8List public) =>
      real.kemAnswer(public);
  @override
  Uint8List kemOpen(Uint8List answer, Uint8List secret) =>
      real.kemOpen(answer, secret);
  @override
  Uint8List openCheck(Uint8List answer) => (opens ?? real).openCheck(answer);
  @override
  Uint8List between(IdCard peer) => real.between(peer);
  @override
  Uint8List lock(Uint8List plain, Uint8List key) => real.lock(plain, key);
  @override
  Uint8List unlock(Uint8List locked, Uint8List key) => real.unlock(locked, key);
  @override
  Uint8List lockOnce(Uint8List plain, Uint8List key, Uint8List about) =>
      real.lockOnce(plain, key, about);
  @override
  Uint8List unlockOnce(Uint8List locked, Uint8List key, Uint8List about) =>
      real.unlockOnce(locked, key, about);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// A made-up card, the same every time.
IdCard cardNo(int n) =>
    IdCard.of(List.generate(IdCard.length, (b) => (b + 1) * n % 251))!;

/// A link to [id], with made-up keys.
Invite inviteOf(String id, {String? host, bool group = false}) => Invite(
  id,
  keyText(List.filled(16, 1)),
  Uint8List(32)..fillRange(0, 32, 2),
  Uint8List(16)..fillRange(0, 16, 3),
  host: host,
  group: group,
);

final _phones = <String, ChatLog>{};
var _made = 0;

/// The app starts on the phone of [account]. [fresh] is a new phone, otherwise
/// it finds what was saved there, and only that: a save that has not begun is
/// lost, as when the app is killed. A store from before saves nothing more.
/// [line] makes its connection.
Future<Store> startStore(
  Account account, {
  bool fresh = true,
  ChatTransport Function(SharedPreferences prefs)? line,
  bool samples = false,
}) async {
  if (IOOverrides.current is! _Disk) IOOverrides.global = _Disk();
  final before = _phones[account.id];
  if (fresh) {
    SharedPreferences.setMockInitialValues({});
  } else {
    await before!.close();
  }
  final log = _phones[account.id] = await ChatLog.open(
    fresh ? Directory('/memory/${_made++}/chats') : before!.dir,
    account,
  );
  final prefs = await SharedPreferences.getInstance();
  return Store(
      prefs,
      account,
      log: log,
      transport: line?.call(prefs),
      samples: samples,
    )
    ..dial = (line == null ? null : (_) => line(prefs))
    ..sounds.enabled = false;
}

/// This look exactly: dark or light as it is, whatever the phone is.
extension WearLook on Profile {
  void wear(LookKit kit) {
    style = kit.family;
    darkMode = !kit.skin(dusk).isLight;
  }
}
