import 'dart:math';

import 'package:flutter/widgets.dart';

import '../../core/theme.dart';
import '../../widgets/nudge_orb.dart';

/// Stable IDs are sent in the message. The receiver draws each reaction locally.
enum OrbReply {
  ayo('orbs_ayo', 'Ayo!', Orb.aqua, OrbMood.surprised, ['ayo', 'hey', 'hi']),
  laugh('orbs_laugh', 'Haha!', Orb.mint, OrbMood.laugh, ['haha', 'lol']),
  yes('orbs_yes', 'I’m in!', Orb.sunset, OrbMood.wink, [
    "i'm in",
    'yes',
    'count me in',
  ]),
  wow('orbs_wow', 'Whoa!', Orb.blue, OrbMood.surprised, ['wow', 'whoa', 'omg']),
  oops('orbs_oops', 'Oops!', Orb.sunset, OrbMood.sad, ['oops', 'sorry']),
  thanks('orbs_thanks', 'Thanks!', Orb.aqua, OrbMood.happy, [
    'thanks',
    'thank you',
  ]),
  yay('orbs_yay', 'Yay!', Orb.mint, OrbMood.happy, ['yay', 'yayy', 'woohoo']),
  night('orbs_night', 'Zzz…', Orb.blue, OrbMood.sleepy, [
    'sleepy',
    'good night',
    'zzz',
  ]);

  final String id, text;
  final Orb orb;
  final OrbMood mood;
  final List<String> words;
  const OrbReply(this.id, this.text, this.orb, this.mood, this.words);

  /// Starts and ends on a readable still, including with reduced motion.
  void paint(Canvas canvas, double t) {
    final phase = t * 2 * pi;
    final wave = sin(phase);
    final lift = (1 - cos(phase)) / 2;
    final jump = switch (this) {
      laugh => 6 * sin(phase * 3).abs(),
      yay => 10 * sin(phase).abs(),
      night || oops => -3 * lift,
      _ => 6 * lift,
    };
    final tilt = switch (this) {
      yes || thanks => .18 * sin(phase * 2),
      night => -.25 * lift,
      oops => .18 * sin(phase * 3) * lift,
      _ => .09 * wave,
    };
    canvas.save();
    canvas.translate(47 + 3 * wave, 61 - jump);
    canvas.rotate(tilt);
    final stretch = this == wow ? lift * .1 : jump * .006;
    canvas.scale(1 - stretch, 1 + stretch);
    canvas.drawPath(
      Orb.body.transform(Matrix4.diagonal3Values(.66, .66, 1).storage),
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 4,
    );
    orb.paint(
      canvas,
      66,
      mood: mood,
      gaze: this == night ? 0 : 1 - lift * 2,
      blink: max(0, 1 - (t - .68).abs() * 18),
    );
    canvas.restore();

    // The tail stays anchored while the reply pops up, then settles.
    final pop = sin(phase * 2) * (1 - t);
    canvas.save();
    canvas.translate(58, 33 - jump * .25);
    canvas.scale(1 + .11 * pop);
    canvas.rotate(-.065 + .05 * wave);
    final bubble = Path.combine(
      PathOperation.union,
      Path()..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-34, -26, 68, 25),
          const Radius.circular(12.5),
        ),
      ),
      Path()
        ..moveTo(-17, -4)
        ..lineTo(-19, 5)
        ..lineTo(-7, -3)
        ..close(),
    );
    canvas.drawShadow(bubble, const Color(0x99182851), 2, false);
    canvas.drawPath(bubble, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawPath(
      bubble,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .6
        ..color = const Color(0x33182851),
    );
    final label = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          color: Brand.ink,
          fontFamily: 'Roboto',
          fontSize: 14,
          height: 1,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.translate(0, -13.5);
    canvas.scale(min(1, 56 / label.width));
    label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
    label.dispose();
    canvas.restore();
  }
}
