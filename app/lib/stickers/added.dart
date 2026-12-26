import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/files.dart';
import '../core/phone.dart';
import '../core/store.dart';
import '../widgets/common.dart';

/// A sticker somebody added themself: `file|parts`.
class AddedRef {
  final String file;
  final int parts;
  const AddedRef(this.file, this.parts);

  static AddedRef? parse(String body) {
    final cut = body.split('|');
    final parts = cut.length == 2 ? int.tryParse(cut[1]) ?? 0 : 0;
    return Files.isId(cut[0]) && parts > 0 && parts <= Part.most
        ? AddedRef(cut[0], parts)
        : null;
  }

  @override
  String toString() => '$file|$parts';
}

/// Stickers that were added together.
class AddedPack {
  final String name;
  final List<String> stickers;
  final String? catalogId, hash, localId;
  bool get loose => catalogId == null && localId == null && name == 'Yours';
  String get key => catalogId == null ? 'local:$localId' : 'server:$catalogId';
  AddedPack(
    this.name,
    this.stickers, {
    this.catalogId,
    this.hash,
    this.localId,
  });

  Map<String, dynamic> toJson() => {
    'n': name,
    's': stickers,
    'catalog': ?catalogId,
    'local': ?localId,
    'hash': ?hash,
  };
  factory AddedPack.fromJson(Map<String, dynamic> j) => AddedPack(
    j['n'],
    [...(j['s'] as List).cast<String>()],
    catalogId: j['catalog'],
    localId:
        j['local'] ??
        (j['catalog'] == null && j['n'] != 'Yours'
            ? (j['s'] as List).firstOrNull
            : null),
    hash: j['hash'],
  );
}

const _keep = 500 * 1000;

/// Small enough to send, or null when it is not a picture. Moving stickers
/// that are already small stay exactly as they are.
Future<Uint8List?> shrinkSticker(Uint8List bytes) async {
  try {
    String at(int from, int to) =>
        String.fromCharCodes(bytes.sublist(from, min(to, bytes.length)));
    final moves =
        at(0, 4) == 'GIF8' || at(0, 4) == 'RIFF' && at(8, 12) == 'WEBP';
    for (final side in [512, 320, 200]) {
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      final codec = await ui.instantiateImageCodecWithSize(
        buffer,
        getTargetSize: (w, h) {
          final k = min(1.0, side / max(w, h));
          return ui.TargetImageSize(
            width: max(1, (w * k).round()),
            height: max(1, (h * k).round()),
          );
        },
      );
      final image = (await codec.getNextFrame()).image;
      if (moves && bytes.length <= _keep) {
        image.dispose();
        codec.dispose();
        return bytes;
      }
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      codec.dispose();
      if (png != null && png.lengthInBytes <= _keep) {
        return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
      }
    }
  } catch (_) {
    // Not a picture this phone can read.
  }
  return null;
}

/// Adds what Android handed over and says how it went.
Future<void> addStickers(
  BuildContext context,
  Future<List<(String, List<Uint8List>)>?> from,
) async {
  final store = StoreScope.read(context);
  final packs = await from;
  if (packs == null || packs.isEmpty) return; // closed without choosing
  var n = 0;
  for (final (name, pictures) in packs) {
    n += await store.addStickers(name, pictures);
  }
  if (!context.mounted) return;
  toast(
    context,
    n == 0
        ? 'No stickers were found in that'
        : 'Added $n ${n == 1 ? 'sticker' : 'stickers'} to your tray',
  );
}

Future<void> pickStickers(BuildContext context) =>
    addStickers(context, Phone.pickStickers());

class AddedSticker extends StatefulWidget {
  final String body;
  final double size;
  const AddedSticker(this.body, {super.key, required this.size});
  @override
  State<AddedSticker> createState() => _AddedStickerState();
}

class _AddedStickerState extends State<AddedSticker> {
  /// The last ones shown, so scrolling does not read them again.
  static final _cache = <String, Uint8List>{};
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(AddedSticker old) {
    super.didUpdateWidget(old);
    if (old.body != widget.body) _load();
  }

  Future<void> _load() async {
    final body = widget.body, ref = AddedRef.parse(body);
    _bytes = _cache[body];
    if (_bytes != null || ref == null) return;
    final files = StoreScope.read(context).files;
    final read = await files?.read(ref.file, ref.parts);
    if (read == null) return;
    _cache[body] = read;
    if (_cache.length > 40) _cache.remove(_cache.keys.first);
    if (mounted && widget.body == body) setState(() => _bytes = read);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Sticker',
    image: true,
    child: SizedBox.square(
      dimension: widget.size,
      child: _bytes == null
          ? null
          : Image.memory(
              _bytes!,
              fit: BoxFit.contain,
              gaplessPlayback: true,
              cacheWidth: 512,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
    ),
  );
}
