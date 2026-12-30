import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../looks/look_kit.dart';
import '../widgets/nudge_orb.dart';
import '../emoji/emoji_art.dart';
import '../emoji/emoji_view.dart';
import '../stickers/sticker_data.dart';
import '../stickers/sticker_view.dart';
import 'creature.dart';
import 'photo.dart';

/// Backgrounds to choose from. New ones go last: pictures keep the number.
const faceColors = [
  Color(0xFFFFD6E0), Color(0xFFFF9DB5), Color(0xFFE8304F), Color(0xFFFFC9A3), //
  Color(0xFFFFE08A), Color(0xFFBFEBCB), Color(0xFF9ADBD3), Color(0xFFBFE1FF),
  Color(0xFF8FA8FF), Color(0xFFDCCBFF), Color(0xFF8E6BFF), Color(0xFF3A2140),
];

/// Avatars use an orb or heart ID with an optional `~number` background.
/// Uploaded pictures use [PhotoRef]. Older versions also used sticker IDs.
(String, Color?) _read(String id) {
  final cut = id.indexOf('~');
  final n = cut < 0 ? -1 : int.tryParse(id.substring(cut + 1)) ?? -1;
  final base = cut < 0 ? id : id.substring(0, cut);
  return (
    base == _logo ? _characters[max(n, 0) % _characters.length] : base,
    n < 0 ? null : faceColors.elementAtOrNull(n),
  );
}

/// The light blue one is the logo, so nobody wears it. People who still have it
/// from 1.3.10 and before are shown as one of the others.
const _logo = 'orb';
final _characters = orbFaces.keys.toList();

NudgeEmoji? _heart(String base) => base.startsWith('heart-')
    ? NudgeEmoji.values.asNameMap()[base.substring(6)]
    : null;

const orbFaces = {
  Brand.avatar: Orb.sunset,
  'orb-mint': Orb.mint,
  'orb-blue': Orb.grape, // looked too much like the logo
};

/// A little creature on one of the colours that it stands out from.
String randomFace(Random random, {Iterable<String> recent = const []}) {
  final previous = recent.toSet().take(12).map(_read).toList();
  final creature = Creature.random(
    random,
    recent: previous.map((p) => Creature.parse(p.$1)).whereType<Creature>(),
  );
  final colors = [
    for (final (i, color) in faceColors.indexed)
      if (creature.standsOutOn(color)) i,
  ];
  final background = Creature.pick(random, colors, [
    for (final (_, color) in previous)
      if (color != null) faceColors.indexOf(color),
  ]);
  return '${creature.id}~$background';
}

/// False for anything this app cannot draw, as it may come from a friend.
bool isFace(String id) {
  if (PhotoRef.parse(id) != null) return true;
  final (base, color) = _read(id);
  if (id.contains('~') && color == null) return false;
  return isAvatar(base) || isSticker(base);
}

/// Fallback for older profiles and empty picker selections.
const firstFace = Brand.avatar;

/// For somebody new, until their own picture is here.
String friendFace(String id) {
  final n = int.tryParse(id.substring(0, min(id.length, 6)), radix: 16) ?? 0;
  return '${_characters[n % _characters.length]}~'
      '${n ~/ _characters.length % faceColors.length}';
}

/// Null when it is another kind of picture.
(Creature, Color)? creatureOf(String id) {
  final (base, color) = _read(id);
  final creature = Creature.parse(base);
  return creature == null ? null : (creature, color ?? faceColors.first);
}

String faceBase(String id) => _read(id).$1;
bool isAvatar(String id) {
  final base = faceBase(id);
  return orbFaces.containsKey(base) ||
      _heart(base) != null ||
      Creature.parse(base) != null;
}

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
    if (orbFaces[base] case final character?) {
      final orb = NudgeOrb(
        orb: character,
        size: color == null ? size : size * .82,
      );
      if (color == null) return orb;
      return CircleAvatar(radius: size / 2, backgroundColor: color, child: orb);
    }
    if (creatureOf(id) case (final creature, final back)?) {
      return CircleAvatar(
        radius: size / 2,
        backgroundColor: back,
        child: CreatureView(creature, size: size * .86),
      );
    }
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
  final bool fresh;
  const ProfilePicture(
    this.face,
    this.name, {
    super.key,
    required this.size,
    this.fresh = false,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'View profile picture of $name',
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => viewPicture(context, face, name),
      child: ExcludeSemantics(
        child: context.skin.kit.picture(
          context,
          Person(face, name, fresh: fresh),
          size,
        ),
      ),
    ),
  );
}
