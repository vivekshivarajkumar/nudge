import 'package:flutter/material.dart';

import '../emoji/emoji_art.dart';
import '../emoji/emoji_view.dart';
import '../stickers/sticker_data.dart';
import '../stickers/sticker_view.dart';
import 'photo.dart';

/// Backgrounds to choose from. New ones go last: pictures keep the number.
const faceColors = [
  Color(0xFFFFD6E0), Color(0xFFFF9DB5), Color(0xFFE8304F), Color(0xFFFFC9A3), //
  Color(0xFFFFE08A), Color(0xFFBFEBCB), Color(0xFF9ADBD3), Color(0xFFBFE1FF),
  Color(0xFF8FA8FF), Color(0xFFDCCBFF), Color(0xFF8E6BFF), Color(0xFF3A2140),
];

/// A picture is a [PhotoRef] or `heart-name`, then `~number` when a background
/// was picked. Older apps also used a sticker's id.
(String, Color?) _read(String id) {
  final cut = id.indexOf('~');
  if (cut < 0) return (id, null);
  final n = int.tryParse(id.substring(cut + 1)) ?? -1;
  return (id.substring(0, cut), n < 0 ? null : faceColors.elementAtOrNull(n));
}

NudgeEmoji? _heart(String base) => base.startsWith('heart-')
    ? NudgeEmoji.values.asNameMap()[base.substring(6)]
    : null;

/// False for anything this app cannot draw, as it may come from a friend.
bool isFace(String id) {
  if (PhotoRef.parse(id) != null) return true;
  final (base, color) = _read(id);
  if (id.contains('~') && color == null) return false;
  return isSticker(base) || _heart(base) != null;
}

/// What new people start with, until they choose.
const firstFace = 'heart-love';

String faceBase(String id) => _read(id).$1;
bool isHeartFace(String id) => _heart(faceBase(id)) != null;

/// Round profile picture.
class Face extends StatelessWidget {
  final String id;
  final double size;
  const Face(this.id, {super.key, this.size = 52});

  @override
  Widget build(BuildContext context) {
    if (PhotoRef.parse(id) case final photo?) {
      return PhotoView(photo, size: size);
    }
    final (base, color) = _read(id);
    final heart = _heart(base);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color:
            color ??
            (heart == null
                ? Color.lerp(stickerById(base).body, Colors.white, .68)
                : faceColors.first),
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: heart != null
          ? EmojiView(heart.text, size: size * .86)
          : StickerView(
              base,
              size: size * (stickerById(base).art == null ? .8 : .98),
              caption: false,
            ),
    );
  }
}

/// Only use the shared picture. The original camera file stays on its owner's phone.
Future<void> viewPicture(BuildContext context, String face, String name) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            surfaceTintColor: Colors.transparent,
            foregroundColor: Colors.white,
            leading: const CloseButton(),
            title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          body: SafeArea(
            child: LayoutBuilder(
              builder: (context, box) {
                final side = box.biggest.shortestSide;
                final photo = PhotoRef.parse(face);
                return Center(
                  child: InteractiveViewer(
                    maxScale: 5,
                    child: Semantics(
                      label: 'Profile picture of $name',
                      image: true,
                      child: photo == null
                          ? Face(face, size: side)
                          : PhotoView(photo, size: side, round: false),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );

class ProfilePicture extends StatelessWidget {
  final String face, name;
  final double size;
  const ProfilePicture(this.face, this.name, {super.key, required this.size});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'View profile picture of $name',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => viewPicture(context, face, name),
      child: Face(face, size: size),
    ),
  );
}
