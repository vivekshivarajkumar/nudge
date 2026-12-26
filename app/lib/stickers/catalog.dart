import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../core/updates.dart';

/// Metadata is trusted only after the whole index passes signature verification.
class CatalogPack {
  final String id, name, hash;
  final int size, count;
  final Uint8List cover;
  final List<String> tags;

  CatalogPack._(Map<String, dynamic> j)
    : id = j['id'],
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

  Future<List<Uint8List>> download(CatalogPack pack) async {
    final data = await _get('${pack.hash}.zip', pack.size);
    return compute(_unpack, (pack, data));
  }

  Future<Uint8List> _get(String file, int limit) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(
        releases.server.resolve('/stickers/$file'),
      );
      request.followRedirects = false;
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      if (response.statusCode != 200 || response.contentLength > limit) {
        throw const HttpException('Sticker download unavailable');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(const Duration(seconds: 15))) {
        if (bytes.length + chunk.length > limit) {
          throw const FormatException('Download too large');
        }
        bytes.add(chunk);
      }
      return bytes.takeBytes();
    } finally {
      client.close(force: true);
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
