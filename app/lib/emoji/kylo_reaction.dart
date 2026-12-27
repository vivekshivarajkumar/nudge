import 'dart:math';

import 'package:flutter/widgets.dart';

import '../widgets/nudge_orb.dart';
import 'emoji_art.dart';

/// The mascot acting out one of the quick reactions. What is sent is still
/// the emoji, so older apps show their own picture of it.
enum KyloReaction {
  love(Orb.rose, OrbMood.love),
  laugh(Orb.sunset, OrbMood.laugh),
  wow(Orb.aqua, OrbMood.surprised),
  sad(Orb.blue, OrbMood.sad),
  angry(Orb.ember, OrbMood.angry);

  final Orb orb;
  final OrbMood mood;
  const KyloReaction(this.orb, this.mood);

  static KyloReaction? of(NudgeEmoji e) => values.asNameMap()[e.name];

  /// In a 116 unit box. [t] runs from 0 to 1 and both ends look the same, a
  /// readable still.
  void paint(Canvas c, double t) {
    final turn = t * 2 * pi;
    final beat = pow(sin(turn).abs(), 3).toDouble();
    c.save();
    c.translate(58, 62);
    c.save();
    c.translate(0, 45); // the feet stay on the ground
    switch (this) {
      case love:
        c.scale(1 + .07 * beat);
      case laugh:
        c.rotate(.1 * sin(turn * 3));
        c.translate(0, -5 * sin(turn * 3).abs());
      case wow:
        final up = max(0.0, sin(turn));
        c.translate(0, -9 * up);
        c.scale(1 - .05 * up, 1 + .07 * up);
      case sad:
        c.rotate(.05 * sin(turn));
        c.scale(1 + .02 * beat, 1 - .03 * beat);
      case angry:
        c.translate(1.6 * sin(turn * 9), 0);
        c.scale(1 + .03 * beat);
    }
    c.translate(0, -45);
    orb.paint(c, 92, mood: mood, gaze: 0);
    c.restore();
    _extras(c, t);
    c.restore();
  }

  void _extras(Canvas c, double t) {
    // Fades at both ends of its own loop, so nothing pops in or out.
    double part(double shift) => (t + shift) % 1;
    void at(double x, double y, double scale, double alpha, Path p, Color k) {
      c.save();
      c.translate(x, y);
      c.scale(scale);
      c.drawPath(
        p,
        Paint()..color = k.withValues(alpha: k.a * alpha.clamp(0, 1)),
      );
      c.restore();
    }

    final drop = Path()
      ..moveTo(0, -8)
      ..cubicTo(-9, 6, 9, 6, 0, -8);
    switch (this) {
      case love:
        for (final (x, shift, size) in [(-41.0, .35, .8), (42.0, .6, 1.0)]) {
          final p = part(shift);
          at(
            x + 3 * sin(p * 2 * pi),
            -12 - 38 * p,
            size,
            sin(p * pi) * 1.6,
            Orb.heart,
            const Color(0xFFFF2F66),
          );
        }
      case laugh:
        for (final side in [-1.0, 1.0]) {
          final p = part(.3);
          at(
            side * (37 + 14 * p),
            -10 + 22 * p,
            .95,
            sin(p * pi) * 1.6,
            drop,
            const Color(0xFF35B9FF),
          );
        }
      case wow:
        final star = Path()
          ..moveTo(0, -9)
          ..quadraticBezierTo(0, 0, 9, 0)
          ..quadraticBezierTo(0, 0, 0, 9)
          ..quadraticBezierTo(0, 0, -9, 0)
          ..quadraticBezierTo(0, 0, 0, -9);
        for (final (x, y, shift) in [(-47.0, -36.0, .4), (48.0, -30.0, .7)]) {
          final p = sin(part(shift) * pi);
          at(x, y, .5 + .6 * p, .3 + p, star, const Color(0xFFFFC21A));
        }
      case sad:
        final p = part(.35);
        at(
          -24,
          6 + 30 * p,
          1,
          sin(p * pi) * 1.6,
          drop,
          const Color(0xFFE9FBFF),
        );
      case angry:
        for (final side in [-1.0, 1.0]) {
          for (final shift in [.25, .75]) {
            final p = part(shift);
            at(
              side * (38 + 9 * p),
              -36 - 15 * p,
              .5 + .7 * p,
              sin(p * pi) * .9,
              Path()..addOval(const Rect.fromLTWH(-6, -6, 12, 12)),
              const Color(0xFFB9B3C9),
            );
          }
        }
    }
  }
}
