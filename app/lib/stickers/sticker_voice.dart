import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/files.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../widgets/common.dart' show toast;

/// A sticker's voice travels at the end of its picture file: the sound, its
/// size in four bytes, then [_mark]. Pictures end before that for every
/// decoder, so apps from before voices just show the sticker.
/// server/tool/publish-stickers.js and StickerImport.kt write the same.
final _mark = ascii.encode('NUDGEVOX');

/// The most one sticker can be, picture and voice, to fit in a message.
const _room = Part.most * partSize;

int _voiceSize(Uint8List file) {
  final end = file.length - _mark.length - 4;
  if (end <= 0) return 0;
  for (final (i, c) in _mark.indexed) {
    if (file[end + 4 + i] != c) return 0;
  }
  final size = ByteData.sublistView(file, end, end + 4).getUint32(0);
  return size < end && _isSound(Uint8List.sublistView(file, end - size, end))
      ? size
      : 0;
}

/// Only kinds of sound every phone plays.
bool _isSound(Uint8List b) {
  if (b.length < 12) return false;
  bool has(int at, String s) => String.fromCharCodes(b, at, at + s.length) == s;
  return has(0, 'ID3') ||
      has(0, 'OggS') ||
      has(4, 'ftyp') ||
      has(0, 'RIFF') && has(8, 'WAVE') ||
      b[0] == 0xff && b[1] & 0xe0 == 0xe0; // MP3 and AAC
}

bool hasVoice(Uint8List file) => _voiceSize(file) > 0;

(Uint8List, Uint8List?) splitVoice(Uint8List file) {
  final size = _voiceSize(file);
  if (size == 0) return (file, null);
  final end = file.length - _mark.length - 4;
  return (file.sublist(0, end - size), file.sublist(end - size, end));
}

/// Just the picture when both do not fit, or the sound is not one we play.
Uint8List withVoice(Uint8List picture, Uint8List voice) {
  if (!_isSound(voice) ||
      picture.length + voice.length + 4 + _mark.length > _room) {
    return picture;
  }
  final size = ByteData(4)..setUint32(0, voice.length);
  return (BytesBuilder(copy: false)
        ..add(picture)
        ..add(voice)
        ..add(size.buffer.asUint8List())
        ..add(_mark))
      .takeBytes();
}

/// [picture] of [file] with its badge, if it has a voice. Very small ones stay
/// clean.
Widget voiced(
  String id,
  Uint8List file,
  Widget picture, {
  required double size,
  required bool play,
}) => size < 60 || !hasVoice(file)
    ? picture
    : Stack(
        fit: StackFit.expand,
        children: [
          picture,
          Positioned(
            right: 0,
            bottom: 0,
            child: VoiceBadge(id, file, size: 14, play: play),
          ),
        ],
      );

/// Marks a sticker that has a voice. With [play] it is a button to hear it,
/// otherwise the sticker below keeps its own taps.
class VoiceBadge extends StatelessWidget {
  final String id;
  final Uint8List file;
  final double size;
  final bool play;
  const VoiceBadge(
    this.id,
    this.file, {
    super.key,
    required this.size,
    this.play = false,
  });

  Future<void> _tap(BuildContext context) async {
    final voice = splitVoice(file).$2;
    if (voice == null) return;
    final ok = await StoreScope.read(context).player.sticker(id, voice);
    if (!ok && context.mounted) toast(context, 'This voice cannot be played');
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    if (!play) {
      return IgnorePointer(
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(color: skin.page, shape: BoxShape.circle),
          child: Icon(
            Icons.volume_up_rounded,
            size: size,
            color: skin.accent,
            semanticLabel: 'Has a voice',
          ),
        ),
      );
    }
    final player = StoreScope.read(context).player;
    return ListenableBuilder(
      listenable: player,
      builder: (_, _) {
        final on = player.isPlaying(id);
        return Semantics(
          container: true,
          button: true,
          label: on ? 'Stop voice' : 'Play voice',
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _tap(context),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: skin.strong,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: Icon(
                  on ? Icons.stop_rounded : Icons.volume_up_rounded,
                  size: 22,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
