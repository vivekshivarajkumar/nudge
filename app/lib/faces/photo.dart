import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart';

import '../main.dart';
import '../core/files.dart';
import '../core/phone.dart';
import '../core/picture.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../emoji/emoji_view.dart';
import '../widgets/common.dart';

/// A photo as a profile picture: `photo|file|parts`. The file is small, square
/// and lies encrypted on the phone.
class PhotoRef {
  final String file;
  final int parts;
  const PhotoRef(this.file, this.parts);

  static const most = 5;

  static PhotoRef? parse(String face) {
    final cut = face.split('|');
    if (cut.length != 3 || cut[0] != 'photo' || !Files.isId(cut[1])) {
      return null;
    }
    final n = int.tryParse(cut[2]) ?? 0;
    return n < 1 || n > most ? null : PhotoRef(cut[1], n);
  }

  @override
  String toString() => 'photo|$file|$parts';
}

/// The photo, or a heart until it can be read.
class PhotoView extends StatefulWidget {
  final PhotoRef photo;
  final double size;
  final bool round;
  const PhotoView(
    this.photo, {
    super.key,
    required this.size,
    this.round = true,
  });
  @override
  State<PhotoView> createState() => _PhotoViewState();
}

class _PhotoViewState extends State<PhotoView> {
  static final _cache = <String, Uint8List>{};
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PhotoView old) {
    super.didUpdateWidget(old);
    if (old.photo.file != widget.photo.file) _load();
  }

  Future<void> _load() async {
    final photo = widget.photo;
    _bytes = _cache[photo.file];
    if (_bytes != null) return;
    final files = StoreScope.read(context).files;
    final read = await files?.read(photo.file, photo.parts);
    if (read == null || !await isSafePicture(read)) return;
    _cache[photo.file] = read;
    if (_cache.length > 60) _cache.remove(_cache.keys.first);
    if (mounted && widget.photo.file == photo.file) {
      setState(() => _bytes = read);
    }
  }

  @override
  Widget build(BuildContext context) {
    final heart = Center(child: EmojiView('❤️', size: widget.size * .86));
    final picture = SizedBox.square(
      dimension: widget.size,
      child: _bytes == null
          ? heart
          : Image.memory(
              _bytes!,
              fit: widget.round ? BoxFit.cover : BoxFit.contain,
              cacheWidth: 400,
              excludeFromSemantics: true,
              errorBuilder: (_, _, _) => heart,
            ),
    );
    return widget.round ? ClipOval(child: picture) : picture;
  }
}

/// Picks a photo and lets you move it into the circle. Null when closed.
Future<String?> pickPhoto(BuildContext context) async {
  final store = StoreScope.read(context), pages = Navigator.of(context);
  final route = ModalRoute.of(context);
  final bytes = await store.pickIdentityPhoto();
  if (bytes == null || !context.mounted || route?.isCurrent != true) {
    return null;
  }
  final image = await readPhoto(bytes);
  if (!context.mounted || route?.isCurrent != true) {
    image?.dispose();
    return null;
  }
  if (image == null) {
    toast(context, 'That picture could not be opened');
    return null;
  }
  final cut = await pages.push<Uint8List>(
    MaterialPageRoute(fullscreenDialog: true, builder: (_) => CropPage(image)),
  );
  image.dispose();
  if (cut == null || !context.mounted || route?.isCurrent != true) return null;
  return store.savePhoto(cut);
}

/// The right way up, and no bigger than it needs to be.
Future<ui.Image?> readPhoto(Uint8List bytes) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (w, h) {
        final k = 1600 / (w > h ? w : h);
        if (k >= 1) return ui.TargetImageSize(width: w, height: h);
        return ui.TargetImageSize(
          width: (w * k).ceil(),
          height: (h * k).ceil(),
        );
      },
    );
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    return image;
  } catch (_) {
    return null;
  }
}

class CropPage extends StatefulWidget {
  final ui.Image photo;
  const CropPage(this.photo, {super.key});
  @override
  State<CropPage> createState() => _CropPageState();
}

class _CropPageState extends State<CropPage> {
  static const _out = 400;
  final _shot = GlobalKey();
  TransformationController? _place;
  var _busy = false;

  @override
  void dispose() {
    _place?.dispose();
    super.dispose();
  }

  Future<void> _use(double side) async {
    if (_busy) return;
    setState(() => _busy = true);
    final box = _shot.currentContext!.findRenderObject();
    final image = await (box! as RenderRepaintBoundary).toImage(
      pixelRatio: _out / side,
    );
    final cut = await Phone.jpeg(image);
    image.dispose();
    if (!mounted) return;
    if (cut != null) return Navigator.pop(context, cut);
    setState(() => _busy = false);
    toast(context, 'That did not work, try another photo');
  }

  @override
  Widget build(BuildContext context) {
    const white = Colors.white;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.clear,
      child: Theme(
        data: buildTheme(Skin.night),
        child: Scaffold(
          backgroundColor: const Color(0xFF111014),
          body: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 16, 0),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.pop(context),
                        icon: const CloseButtonIcon(),
                        color: white,
                      ),
                      const Text(
                        'Move and zoom',
                        style: TextStyle(
                          color: white,
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (_, room) {
                      final side = room.biggest.shortestSide - 32;
                      final w = widget.photo.width, h = widget.photo.height;
                      final k = side / (w < h ? w : h);
                      final width = w * k, height = h * k;
                      _place ??= TransformationController(
                        Matrix4.translationValues(
                          (side - width) / 2,
                          (side - height) / 2,
                          0,
                        ),
                      );
                      return Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox.square(
                            dimension: side,
                            child: Stack(
                              children: [
                                RepaintBoundary(
                                  key: _shot,
                                  child: InteractiveViewer(
                                    transformationController: _place,
                                    constrained: false,
                                    minScale: 1,
                                    maxScale: 5,
                                    child: SizedBox(
                                      width: width,
                                      height: height,
                                      child: RawImage(
                                        image: widget.photo,
                                        fit: BoxFit.fill,
                                        filterQuality: FilterQuality.medium,
                                      ),
                                    ),
                                  ),
                                ),
                                const Positioned.fill(
                                  child: IgnorePointer(
                                    child: CustomPaint(painter: _Ring()),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 36, 20, 0),
                            child: BigButton(
                              'Use this photo',
                              onPressed: _busy ? null : () => _use(side),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Darkens what falls outside the circle.
class _Ring extends CustomPainter {
  const _Ring();
  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    canvas.drawPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(all)
        ..addOval(all.deflate(2)),
      Paint()..color = const Color(0xB3111014),
    );
    canvas.drawOval(
      all.deflate(2),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_Ring old) => false;
}
