import 'dart:math';

import 'package:flutter/material.dart';

import '../core/store.dart';
import '../core/theme.dart';
import '../emoji/emoji_art.dart' show NudgeEmoji;
import '../emoji/emoji_view.dart';
import '../looks/bubble/bubble.dart';
import '../widgets/common.dart';
import '../widgets/cute_icons.dart';
import 'recorder.dart';
import 'voice.dart';

/// A voice message in its bubble.
class VoiceTile extends StatelessWidget {
  final String id;
  final Voice voice;
  final bool mine;
  const VoiceTile(this.id, this.voice, {super.key, required this.mine});

  Future<void> _tap(BuildContext context) async {
    final store = StoreScope.read(context), files = store.files;
    final ok = files != null && await store.player.toggle(files, id, voice);
    if (!ok && context.mounted) toast(context, 'This voice cannot be played');
  }

  @override
  Widget build(BuildContext context) {
    final player = StoreScope.read(context).player;
    final skin = context.skin;
    return ListenableBuilder(
      listenable: player,
      builder: (_, _) {
        final on = player.isPlaying(id);
        final at = player.progress(id, voice.length);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: on ? 'Pause' : 'Play voice message',
              onPressed: () => _tap(context),
              style: IconButton.styleFrom(
                fixedSize: const Size.square(44),
                backgroundColor: mine ? skin.onStrong : skin.strong,
              ),
              icon: Icon(
                on ? Icons.pause_rounded : Icons.play_arrow_rounded,
                size: 28,
                color: mine ? skin.strong : skin.onStrong,
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CustomPaint(
                  size: const Size(150, 30),
                  painter: _Wave(
                    voice.wave,
                    at,
                    mine ? skin.onStrong : skin.accent,
                    skin.kit.corner(3),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  minutes(at == 0 ? voice.length : voice.length * at),
                  style: TextStyle(
                    fontSize: 12.5,
                    color: mine
                        ? skin.onStrong.withValues(alpha: .9)
                        : skin.muted,
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

class _Wave extends CustomPainter {
  final List<int> wave;
  final double at;
  final Color ink;
  final double corner;
  _Wave(this.wave, this.at, this.ink, this.corner);

  @override
  void paint(Canvas c, Size size) {
    final step = size.width / wave.length;
    for (final (i, w) in wave.indexed) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset((i + .5) * step, size.height / 2),
            width: step * .62,
            height: max(4, w / 15 * size.height),
          ),
          Radius.circular(corner),
        ),
        Paint()
          ..color = (i + .5) / wave.length <= at
              ? ink
              : ink.withValues(alpha: .42),
      );
    }
  }

  @override
  bool shouldRepaint(_Wave old) => old.at != at || old.ink != ink;
}

/// The microphone at the end of the message box.
class MicButton extends StatelessWidget {
  final Recorder recorder;
  const MicButton(this.recorder, {super.key});

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final free = recorder.handsFree;
    return Semantics(
      button: true,
      label: free ? 'Send voice message' : 'Record a voice message',
      onTap: free ? recorder.finish : recorder.down,
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) =>
            recorder.handsFree ? recorder.finish() : recorder.down(),
        onPointerMove: (e) => recorder.move(e.localPosition.dx - 24),
        onPointerUp: (_) => recorder.up(),
        onPointerCancel: (_) => recorder.up(),
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: AnimatedScale(
              scale: recorder.on && !free ? 1.35 : 1,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutBack,
              child: Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: recorder.on ? skin.strong : Colors.transparent,
                ),
                child: free
                    ? CuteIcon(Cute.send, size: 22, color: skin.onStrong)
                    : Icon(
                        Icons.mic_rounded,
                        size: 28,
                        color: recorder.on ? skin.onStrong : skin.accent,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Covers the text field while recording.
class RecordBar extends StatelessWidget {
  final Recorder recorder;
  const RecordBar(this.recorder, {super.key});

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return ColoredBox(
      color: skin.card,
      child: Row(
        children: [
          EmojiView(
            NudgeEmoji.love.text,
            size: 36,
            play: true,
            kylo: context.skin.kit is BubbleKit,
          ),
          const SizedBox(width: 4),
          Text(
            minutes(recorder.length),
            style: TextStyle(
              color: skin.ink,
              fontSize: 16.5,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 28,
              child: CustomPaint(painter: _Live(recorder.levels, skin.accent)),
            ),
          ),
          if (recorder.handsFree)
            IconButton(
              tooltip: 'Throw away',
              onPressed: recorder.cancel,
              icon: CuteIcon(Cute.trash, size: 24, color: skin.muted),
            )
          else
            Transform.translate(
              offset: Offset(recorder.slide * .4, 0),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  '‹ Slide to cancel',
                  style: TextStyle(color: skin.muted, fontSize: 14),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The last few moments of sound, newest on the right.
class _Live extends CustomPainter {
  final List<double> levels;
  final int _n;
  final Color ink;
  _Live(this.levels, this.ink) : _n = levels.length;

  @override
  void paint(Canvas c, Size size) {
    const step = 5.0;
    final paint = Paint()
      ..color = ink
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < min(levels.length, size.width ~/ step); i++) {
      final h = max(1.0, levels[levels.length - 1 - i] * (size.height / 2 - 2));
      final x = size.width - i * step - 2;
      c.drawLine(
        Offset(x, size.height / 2 - h),
        Offset(x, size.height / 2 + h),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_Live old) => old._n != _n;
}
