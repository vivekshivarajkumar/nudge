import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'crypto.dart';

/// Biggest piece of a file in one message to the server, which takes 64 KB
/// after it has been encrypted and written as text.
const partSize = 30000;

/// Voice messages and added stickers, encrypted on this phone. They come and
/// go in pieces, each saved as it is: `id.0`, `id.1`...
class Files {
  final Directory dir;
  final Account _account;
  Files(this.dir, this._account);

  static final _id = RegExp(r'^[0-9a-f]{32}$');
  static bool isId(String id) => _id.hasMatch(id);

  File _part(String id, int i) => File('${dir.path}/$id.$i');

  static int partsOf(int bytes) => max(1, (bytes / partSize).ceil());

  Future<int> save(String id, Uint8List bytes) async {
    final n = partsOf(bytes.length);
    for (var i = 0; i < n; i++) {
      final end = min((i + 1) * partSize, bytes.length);
      await savePart(id, i, bytes.sublist(i * partSize, end));
    }
    return n;
  }

  Future<void> savePart(String id, int i, Uint8List bytes) async {
    if (!isId(id)) return;
    await dir.create(recursive: true);
    final file = _part(id, i);
    if (await file.exists()) return; // the first one stays
    final half = File('${file.path}.new');
    await half.writeAsBytes(_account.sealBytes(bytes), flush: true);
    await half.rename(file.path);
  }

  Future<Uint8List?> part(String id, int i) async {
    try {
      final file = _part(id, i);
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
    final all = BytesBuilder(copy: false);
    for (var i = 0; i < parts; i++) {
      final p = await part(id, i);
      if (p == null) return null;
      all.add(p);
    }
    return all.takeBytes();
  }

  Future<void> removeAll() => _clean((_) => true);

  Future<void> remove(String id) async {
    if (isId(id)) await _clean((name) => name.startsWith('$id.'));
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
    if (!await dir.exists()) return;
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
  }
}

/// One piece on its way to a friend. Apps from before it drop it.
class Part {
  final String from;

  /// The message it is for, and the file it belongs to.
  final String message, file;
  final int index;
  final Uint8List bytes;
  const Part(this.message, this.file, this.index, this.bytes, [this.from = '']);

  /// The most pieces a file may have.
  static const most = 20;

  String get id => '$message-$index';
  static (String, int)? readId(String id) {
    final cut = id.indexOf('-');
    final i = cut < 0 ? null : int.tryParse(id.substring(cut + 1));
    return i == null ? null : (id.substring(0, cut), i);
  }

  Uint8List encode() => utf8.encode(
    jsonEncode({
      'v': 1,
      'id': id,
      'k': 'part',
      'f': file,
      'i': index,
      'b': base64Encode(bytes),
    }),
  );

  static Part? decode(String from, Uint8List plain) {
    try {
      final j = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
      if (j['v'] != 1 || j['k'] != 'part') return null;
      final file = j['f'] as String, i = j['i'] as int;
      final bytes = base64Decode(j['b'] as String);
      if (!Files.isId(file) || i < 0 || i >= most) return null;
      return bytes.length > partSize ? null : Part('', file, i, bytes, from);
    } catch (_) {
      return null;
    }
  }
}
