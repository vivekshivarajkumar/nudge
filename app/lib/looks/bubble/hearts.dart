import 'dart:math';

import 'package:flutter/material.dart';

import '../../emoji/emoji_art.dart';
import '../../emoji/kylo_reaction.dart';

/// The Love reaction jumps out of a message, big and with little hearts.
const _few = [
  Color(0xFFFF4D6D),
  Color(0xFFFF7EB0),
  Color(0xFFFFB3C7),
  Color(0xFFE0123F),
];

void bubbleBurst(Canvas c, Size size, double t) {
  if (t == 0 || t == 1) return;
  final fade = t < .7 ? 1.0 : (1 - t) / .3;
  c.save();
  c.translate(size.width / 2, size.height / 2);

  final out = Curves.easeOutCubic.transform(((t - .1) / .9).clamp(0, 1));
  for (var i = 0; i < 12 && t > .1; i++) {
    final a = i / 12 * 2 * pi + (i.isEven ? .2 : 0);
    final far = 52.0 + i % 3 * 17;
    // They fly out, then float up.
    final o = Offset(cos(a) * far * out, sin(a) * far * .8 * out - t * t * 34);
    final r = (5.0 + i % 3 * 2.5) * min(1, out * 3);
    paintHeart(c, o, r, _few[i % 4].withValues(alpha: fade));
  }

  final pop = const ElasticOutCurve(.5).transform((t / .6).clamp(0.0, 1.0));
  final s = pop * (t < .7 ? 1 : 1 + (t - .7) * .8);
  c.saveLayer(
    const Rect.fromLTWH(-90, -90, 180, 180),
    Paint()..color = Color.fromRGBO(0, 0, 0, fade),
  );
  c.scale(max(.01, s) * .9);
  c.translate(-58, -62); // the middle of the character
  KyloReaction.love.paint(c, t);
  c.restore();
  c.restore();
}

/// Three bursts of hearts and laughing hearts, all over the chat.
const _many = [
  Color(0xFFFF4D6D),
  Color(0xFFFF7EB0),
  Color(0xFFE0123F),
  Color(0xFFFFA3BC),
  Color(0xFFFF8A5C),
];
const _faces = [NudgeEmoji.love, NudgeEmoji.laugh, NudgeEmoji.wow];

void bubbleShower(Canvas c, Size size, double time) {
  if (time == 0 || time == 1) return;
  final from = Offset(size.width / 2, size.height * .62);
  final r = Random(11);
  // Three bursts, one quickly after the other.
  for (var i = 0; i < 90; i++) {
    final angle = r.nextDouble() * 2 * pi, speed = .25 + r.nextDouble() * .75;
    final big = r.nextDouble(), spin = r.nextDouble() - .5;
    final t = ((time - i % 3 * .1) / .8).clamp(0.0, 1.0);
    if (t == 0 || t == 1) continue;
    final out = Curves.easeOutQuart.transform(t) * speed;
    final at =
        from +
        Offset(
          cos(angle) * size.width * .62 * out +
              sin(t * 7 + i) * 9 * t, // they sway while they fall
          sin(angle) * size.height * .6 * out -
              size.height * .16 * sin(t * pi) +
              size.height * .34 * t * t,
        );
    final grow = min(1.0, t * 9);
    final fade = t < .7 ? 1.0 : (1 - t) / .3;
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate(spin * (1 + t * 2));
    if (i % 9 == 0) {
      final side = (34 + big * 26) * grow;
      c.saveLayer(
        Rect.fromCircle(center: Offset.zero, radius: side),
        Paint()..color = Color.fromRGBO(0, 0, 0, fade),
      );
      c.scale(max(.01, side / 100));
      c.translate(-50, -50);
      paintEmoji(c, _faces[i ~/ 9 % _faces.length], t);
      c.restore();
    } else {
      paintHeart(
        c,
        Offset.zero,
        (6 + big * 13) * grow,
        _many[i % _many.length].withValues(alpha: fade),
      );
    }
    c.restore();
  }
}
