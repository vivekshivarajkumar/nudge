import 'protocol.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;

import 'crypto.dart';
import 'vault.dart';

/// Biggest piece of a file in one message to the server, which takes 64 KB
/// after it has been encrypted and written as text.
const partSize = 31600;
const mediaLimit = 600000;
const photoLimit = 150000;

/// The display name is never used as a path. The encrypted metadata binds
/// all the parts, including the length and order of the final part.
class DocumentRef {
  final String name, digest;
  final int size;

  static const maxViews = 3;
  static const timers = [5, 10, 30];
  static bool validLimit(int views, int seconds) =>
      views >= 0 &&
      views <= maxViews &&
      (seconds == 0 || views == 1 && timers.contains(seconds));

  /// Zero is an ordinary file. Limited media require a supporting client.
  final int views, seconds;
  int get parts => Files.partsOf(size);
  static const limit = mediaLimit;
  const DocumentRef._(
    this.name,
    this.size,
    this.digest,
    this.views,
    this.seconds,
  );

  static String clean(String name) {
    final safe = name
        .replaceAll(
          RegExp(r'[\\/\x00-\x1f\x7f\u200e\u200f\u202a-\u202e\u2066-\u2069]'),
          '_',
        )
        .trim();
    return safe.isEmpty || safe.startsWith('.')
        ? 'Document'
        : String.fromCharCodes(safe.runes.take(100)).trim();
  }

  factory DocumentRef.of(
    String name,
    Uint8List bytes, {
    int views = 0,
    int seconds = 0,
  }) {
    RangeError.checkValueInInterval(views, 0, maxViews, 'views');
    if (!validLimit(views, seconds)) {
      throw ArgumentError.value(seconds, 'seconds');
    }
    return DocumentRef._(
      clean(name),
      bytes.length,
      sha256.convert(bytes).toString(),
      views,
      seconds,
    );
  }

  bool matches(Uint8List bytes) =>
      bytes.length == size && sha256.convert(bytes).toString() == digest;
  @override
  String toString() => jsonEncode([
    name,
    size,
    digest,
    if (views != 0) views,
    if (seconds != 0) seconds,
  ]);

  static DocumentRef? parse(String body) {
    try {
      if (jsonDecode(body) case [
        final String name,
        final int length,
        final String digest,
        ...final extra,
      ]) {
        // Older clients reject the extra field instead of showing timed
        // media as a normal, saveable attachment.
        final (views, seconds) = switch (extra) {
          [] => (0, 0),
          [final int n] when n > 0 => (n, 0),
          [final int n, final int s] when n == 1 && s > 0 => (1, s),
          _ => (-1, 0),
        };
        if (validLimit(views, seconds) &&
            clean(name) == name &&
            length > 0 &&
            length <= limit &&
            RegExp(r'^[0-9a-f]{64}$').hasMatch(digest)) {
          return DocumentRef._(name, length, digest, views, seconds);
        }
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}

/// Voice messages and added stickers, encrypted on this phone. They come and
/// go in pieces, each saved as it is: `id.0`, `id.1`...
class Files {
  final Directory dir;
  final Account _account;
  Files(this.dir, this._account);

  /// Voice messages of hidden chats go in here, as `id.0.h`.
  Vault? Function() vault = () => null;

  static final _id = RegExp(r'^[0-9a-f]{32}$');
  static bool isId(String id) => _id.hasMatch(id);

  File _part(String id, int i) => File('${dir.path}/$id.$i');

  static int partsOf(int bytes) => max(1, (bytes / partSize).ceil());

  File _hidden(String id, int i) => File('${dir.path}/$id.$i.h');

  Future<int> save(String id, Uint8List bytes, {bool secret = false}) async {
    if (bytes.isEmpty || bytes.length > mediaLimit) {
      throw const FormatException("Invalid media size");
    }
    final n = partsOf(bytes.length);
    for (var i = 0; i < n; i++) {
      final end = min((i + 1) * partSize, bytes.length);
      await savePart(id, i, bytes.sublist(i * partSize, end), secret: secret);
    }
    return n;
  }

  Future<void> savePart(
    String id,
    int i,
    Uint8List bytes, {
    bool secret = false,
  }) async {
    if (!isId(id) || !Part.fits(i, bytes.length)) return;
    await dir.create(recursive: true);
    final into = secret ? vault() : null;
    final file = into == null ? _part(id, i) : _hidden(id, i);
    if (await file.exists()) return; // the first one stays
    final half = File('${file.path}.new');
    await half.writeAsBytes(
      into?.seal(bytes) ?? _account.sealBytes(bytes),
      flush: true,
    );
    await half.rename(file.path);
  }

  Future<Uint8List?> part(String id, int i) async {
    try {
      final file = _part(id, i);
      if (!await file.exists()) {
        return vault()?.unseal(await _hidden(id, i).readAsBytes());
      }
      final bytes = await file.readAsBytes();
      try {
        return _account.openBytes(bytes);
      } catch (_) {
        // Upgrade old attachments when first accessed.
        final plain = _account.openBytes(bytes, legacy: true);
        final temp = File('${file.path}.upgrade');
        await temp.writeAsBytes(_account.sealBytes(plain), flush: true);
        await temp.rename(file.path);
        return plain;
      }
    } catch (_) {
      return null;
    }
  }

  /// Null until every piece is here.
  Future<Uint8List?> read(String id, int parts) async {
    if (parts < 1 || parts > Part.most) return null;
    final all = BytesBuilder(copy: false);
    for (var i = 0; i < parts; i++) {
      final p = await part(id, i);
      if (p == null ||
          !Part.fits(i, p.length) ||
          i + 1 < parts && p.length != partSize) {
        return null;
      }
      all.add(p);
    }
    return all.takeBytes();
  }

  /// Moves a voice message along when its chat is hidden or shown again.
  Future<void> settle(String id, int parts, {required bool secret}) async {
    if (!isId(id)) return;
    for (var i = 0; i < parts; i++) {
      final from = secret ? _part(id, i) : _hidden(id, i);
      if (!await from.exists()) continue;
      final bytes = await part(id, i);
      if (bytes == null) continue;
      await savePart(id, i, bytes, secret: secret);
      if (await (secret ? _hidden(id, i) : _part(id, i)).exists()) {
        await from.delete();
      }
    }
  }

  Future<void> removeAll() => _clean((_) => true);

  Future<void> remove(String id) async {
    if (isId(id)) await _clean((name) => name.startsWith('$id.'));
  }

  /// Reset can retire thousands of attachments. Scan the folder only once.
  Future<void> removeMany(Set<String> ids) async {
    if (ids.isEmpty) return;
    await _clean((name) {
      final dot = name.indexOf('.');
      return dot == 32 &&
          ids.contains(name.substring(0, dot)) &&
          isId(name.substring(0, dot));
    });
  }

  /// Pieces of messages that are gone. New ones may still be waiting for the
  /// message itself.
  Future<void> tidy(Set<String> keep) => _clean(
    (name) => !keep.contains(name.split('.').first),
    before: DateTime.now().subtract(const Duration(days: 7)),
  );

  Future<void> _clean(
    bool Function(String name) gone, {
    DateTime? before,
  }) async {
    try {
      await for (final f in dir.list()) {
        if (f is! File || !gone(f.uri.pathSegments.last)) continue;
        try {
          if (before == null || (await f.lastModified()).isBefore(before)) {
            await f.delete();
          }
        } on FileSystemException {
          // Already gone.
        }
      }
    } on PathNotFoundException {
      // A reset can remove the directory while cleanup is starting.
    }
  }
}

/// One piece on its way to a friend. Apps from before it drop it.
class Part {
  final String from;

  /// The message it is for, and the file it belongs to.
  final String message, file;
  final int index;
  final Uint8List bytes;

  /// Which ID of this phone it was for.
  final String to;
  const Part(
    this.message,
    this.file,
    this.index,
    this.bytes, [
    this.from = '',
    this.to = '',
  ]);

  /// The most pieces a file may have.
  static const most = (mediaLimit + partSize - 1) ~/ partSize;
  static bool fits(int index, int count) =>
      index >= 0 &&
      index < most &&
      count > 0 &&
      count <= partSize &&
      index * partSize + count <= mediaLimit;
  static (String, int)? tagged(String tag) {
    final parsed = readId(tag.split('@').first);
    return parsed != null && Files.isId(parsed.$1) ? parsed : null;
  }

  String get id => '$message-$index';

  /// A sticker's file has a name of its own, because it is used again.
  bool get isMessageFile => message == file;
  static (String, int)? readId(String id) {
    final cut = id.indexOf('-');
    final i = cut < 0 ? null : int.tryParse(id.substring(cut + 1));
    return i == null ? null : (id.substring(0, cut), i);
  }

  Uint8List encode() {
    if (!fits(index, bytes.length) ||
        !Files.isId(message) ||
        !Files.isId(file)) {
      throw const FormatException('Bad media part');
    }
    return utf8.encode(
      jsonEncode({
        'v': wireVersion,
        'id': id,
        'k': 'part',
        'f': file,
        'i': index,
        'b': base64Encode(bytes),
        // Spaces, so that the last piece takes as much room as the others.
      }).padRight(partSize),
    );
  }

  static Part? decode(String from, Uint8List plain, [String to = '']) {
    try {
      final j = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
      if (j['v'] != wireVersion || j['k'] != 'part') return null;
      final file = j['f'] as String, i = j['i'] as int;
      final bytes = base64Decode(j['b'] as String);
      if (!Files.isId(file) || i < 0 || i >= most) return null;
      final message = readId(j['id'] as String)?.$1 ?? '';
      return !Files.isId(message) ||
              j['id'] != '$message-$i' ||
              !fits(i, bytes.length)
          ? null
          : Part(message, file, i, bytes, from, to);
    } catch (_) {
      return null;
    }
  }
}
