import 'sticker_data.dart';
import 'sticker_view.dart';
import 'sticker_voice.dart';

import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/files.dart';
import '../core/picture.dart';
import '../core/store.dart';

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
  String name;
  final List<String> stickers;

  /// Fingerprints of pictures taken out of a downloaded pack, and whether it
  /// has your own name. Both outlive updates of the pack.
  final Set<String> removed;
  bool renamed;
  final String? catalogId, hash, localId;
  bool get loose => catalogId == null && localId == null && name == 'Yours';
  String get key => catalogId == null ? 'local:$localId' : 'server:$catalogId';
  AddedPack(
    this.name,
    this.stickers, {
    this.catalogId,
    this.hash,
    this.localId,
    this.renamed = false,
    Set<String>? removed,
  }) : removed = removed ?? {};

  Map<String, dynamic> toJson() => {
    'n': name,
    's': stickers,
    'catalog': ?catalogId,
    'local': ?localId,
    'hash': ?hash,
    if (renamed) 'renamed': true,
    if (removed.isNotEmpty) 'removed': removed.toList(),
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
    renamed: j['renamed'] == true,
    removed: Set<String>.from(j['removed'] ?? []),
  );
}

const _keep = 500 * 1000;

/// Small enough to send, or null when it is not a picture. Moving stickers
/// that are already small stay exactly as they are.
/// A voice that came with it stays, if there is room.
Future<Uint8List?> shrinkSticker(Uint8List file) async {
  final (picture, voice) = splitVoice(file);
  final small = await _shrink(picture);
  return small == null || voice == null ? small : withVoice(small, voice);
}

Future<Uint8List?> _shrink(Uint8List bytes) async {
  try {
    String at(int from, int to) =>
        String.fromCharCodes(bytes.sublist(from, min(to, bytes.length)));
    final moves =
        at(0, 4) == 'GIF8' || at(0, 4) == 'RIFF' && at(8, 12) == 'WEBP';
    // Photos may be large, since they are made smaller here.
    if (!await isSafePicture(bytes, most: moves ? 2048 : 9000)) return null;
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

/// Progress belongs to the import so it survives switching tray tabs.
typedef StickerProgress = ({String label, double? fraction});
typedef StickerSource = Future<List<(String, List<Uint8List>)>?> Function();

Future<void> addStickers(BuildContext context, StickerSource source) async {
  final store = StoreScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  final message = await store.importStickers(source);
  if (message != null && messenger.mounted) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

Future<void> pickStickers(BuildContext context) =>
    addStickers(context, StoreScope.read(context).chooseStickers);

/// A single saved sticker keeps its original format when sent again.
class TraySticker extends StatelessWidget {
  final String body;
  final double size;

  /// Its voice can be heard here.
  final bool play;
  const TraySticker(
    this.body, {
    super.key,
    required this.size,
    this.play = false,
  });

  @override
  Widget build(BuildContext context) {
    if (isSticker(body)) return StickerView(body, size: size, play: play);
    if (namedOf(body) case (final id, final name)) {
      return StickerView(id, name: name, size: size, play: play);
    }
    return AddedSticker(body, size: size, play: play);
  }
}

class AddedSticker extends StatefulWidget {
  final String body;
  final double size;

  /// Its voice can be heard here.
  final bool play;
  const AddedSticker(
    this.body, {
    super.key,
    required this.size,
    this.play = false,
  });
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
    if (read == null || !await isSafePicture(read)) return;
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
          : voiced(
              widget.body,
              _bytes!,
              size: widget.size,
              play: widget.play,
              Image.memory(
                _bytes!,
                fit: BoxFit.contain,
                gaplessPlayback: true,
                cacheWidth: 512,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
    ),
  );
}
