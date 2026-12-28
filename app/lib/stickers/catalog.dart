import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../core/road.dart';
import '../core/updates.dart';

/// Metadata is trusted only after the whole index passes signature verification.
class CatalogPack {
  final String id, name, hash;
  final int size, count;
  final bool classic, hidden;
  final Uint8List cover;
  final List<String> tags;

  @visibleForTesting
  CatalogPack.of(Map<String, dynamic> j) : this._(j);

  CatalogPack._(Map<String, dynamic> j)
    : classic = j['classic'] == true,
      hidden = j['hidden'] == true,
      id = j['id'],
      name = j['name'],
      hash = j['hash'],
      size = j['size'],
      count = j['count'],
      cover = base64Decode(j['cover']),
      tags = List<String>.from(j['tags']) {
    if (!RegExp(r'^[a-z0-9-]{1,48}$').hasMatch(id) ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(hash) ||
        name.trim().isEmpty ||
        name.length > 40 ||
        size < 1 ||
        size > 10000000 ||
        count < 1 ||
        count > 60 ||
        cover.isEmpty) {
      throw const FormatException('Invalid sticker pack');
    }
  }

  bool matches(String query) =>
      [name, ...tags].any((t) => t.toLowerCase().contains(query));
}

/// Reuse Nudge's release origin and verification key with a distinct signing prefix.
class StickerCatalog {
  final Updates releases;
  const StickerCatalog(this.releases);

  Future<List<CatalogPack>> load() async {
    final data = await _get('catalog.json', 2000000);
    return parse(data);
  }

  List<CatalogPack> parse(Uint8List data) {
    final envelope = jsonDecode(utf8.decode(data));
    final manifest = envelope['manifest'] as String;
    if (!releases.account.verify(
      base64Decode(envelope['sig']),
      utf8.encode('nudge-stickers-v1\n$manifest'),
      releases.releaseKey,
    )) {
      throw const FormatException('Unverified sticker catalog');
    }
    final body = jsonDecode(manifest);
    if (body['version'] != 1) {
      throw const FormatException('Unknown catalog format');
    }
    final entries = [for (final p in body['packs'] as List) CatalogPack._(p)];
    if (entries.map((p) => p.id).toSet().length != entries.length) {
      throw const FormatException('Duplicate pack');
    }
    return entries;
  }

  Future<List<Uint8List>> download(
    CatalogPack pack, {
    ValueChanged<int>? onDownload,
  }) async {
    final data = await _get(
      '${pack.hash}.zip',
      pack.size,
      onDownload: onDownload,
    );
    return compute(_unpack, (pack, data));
  }

  Future<Uint8List> _get(
    String file,
    int limit, {
    ValueChanged<int>? onDownload,
  }) async {
    final client = Road.client('packs');
    try {
      final request = await client.getUrl(
        releases.server.resolve('/stickers/$file'),
      );
      request.followRedirects = false;
      final response = await request.close().timeout(
        Road.patience(const Duration(seconds: 15)),
      );
      if (response.statusCode != 200 || response.contentLength > limit) {
        throw const HttpException('Sticker download unavailable');
      }
      final bytes = BytesBuilder(copy: false);
      var last = -1;
      await for (final chunk in response.timeout(
        Road.patience(const Duration(seconds: 15)),
      )) {
        if (bytes.length + chunk.length > limit) {
          throw const FormatException('Download too large');
        }
        bytes.add(chunk);
        final percent = bytes.length * 100 ~/ limit;
        if (percent != last) {
          last = percent;
          onDownload?.call(percent);
        }
      }
      return bytes.takeBytes();
    } finally {
      Road.done(client);
    }
  }
}

// Only the publisher's flat, uncompressed archive format. Never extract paths.
List<Uint8List> _unpack((CatalogPack, Uint8List) input) {
  final (pack, data) = input;
  if (data.length != pack.size ||
      sha256.convert(data).toString() != pack.hash) {
    throw const FormatException('Damaged sticker download');
  }
  final archive = ZipDecoder().decodeBytes(data);
  if (archive.length != pack.count + 1) {
    throw const FormatException('Unexpected file count');
  }
  final result = <Uint8List>[];
  for (var i = 0; i < pack.count; i++) {
    final file = archive.findFile('${i.toString().padLeft(2, '0')}.webp');
    if (file == null ||
        !file.isFile ||
        file.size < 12 ||
        file.size > 500000 ||
        file.compression != CompressionType.none) {
      throw const FormatException('Invalid sticker entry');
    }
    final bytes = file.content;
    if (bytes.length != file.size ||
        ascii.decode(bytes.sublist(0, 4)) != 'RIFF' ||
        ascii.decode(bytes.sublist(8, 12)) != 'WEBP') {
      throw const FormatException('Invalid WebP');
    }
    result.add(bytes);
  }
  return result;
}

/// Public artwork from older messages has stable wire IDs. Fetch the same
/// defaults for everyone, independently of which chats and profiles are open.
class ClassicCache {
  final Directory dir;
  final StickerCatalog api;
  final VoidCallback changed;
  final images = <String, Uint8List>{};
  final _ready = <String, String>{};
  List<CatalogPack> entries = [];
  Future<void>? _sync;
  bool failed = false, closed = false;
  ClassicCache(this.dir, this.api, this.changed);

  Future<void> refresh() =>
      _sync ??= _refresh().whenComplete(() => _sync = null);

  Future<void> _save(File file, Uint8List bytes) async {
    final temp = File('${file.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(file.path);
  }

  Future<void> _refresh() async {
    failed = false;
    try {
      await dir.create(recursive: true);
      final index = File('${dir.path}/catalog.json');
      if (entries.isEmpty && await index.exists()) {
        try {
          entries = api.parse(await index.readAsBytes());
          await _fill(false);
        } catch (_) {
          /* A corrupt local index can be refreshed. */
        }
      }
      if (closed) return;
      final bytes = await api._get('catalog.json', 2000000);
      final fresh = api.parse(bytes);
      if (closed) return;
      if (entries.isEmpty) await _save(index, bytes);
      if (closed) return;
      entries = fresh;
      changed();
      await _fill(true);
      if (!closed && !failed) await _save(index, bytes);
    } catch (_) {
      failed = true;
    }
    if (!closed) changed();
  }

  Future<void> _fill(bool network) async {
    final queue = entries
        .where((p) => p.classic && _ready[p.id] != p.hash)
        .toList()
        .iterator;
    Future<void> worker() async {
      while (!closed && queue.moveNext()) {
        final pack = queue.current;
        try {
          final file = File('${dir.path}/${pack.hash}.zip');
          List<Uint8List>? decoded;
          if (await file.exists()) {
            try {
              decoded = await compute(_unpack, (
                pack,
                await file.readAsBytes(),
              ));
            } catch (_) {}
          }
          if (decoded == null) {
            if (!network) continue;
            final data = await api._get('${pack.hash}.zip', pack.size);
            decoded = await compute(_unpack, (pack, data));
            await _save(file, data);
          }
          if (closed) return;
          for (final (i, bytes) in decoded!.indexed) {
            images['${pack.id}_$i'] = bytes;
          }
          _ready[pack.id] = pack.hash;
          changed();
        } catch (_) {
          if (network) failed = true;
        }
      }
    }

    await Future.wait([worker(), worker(), worker()]);
  }
}
