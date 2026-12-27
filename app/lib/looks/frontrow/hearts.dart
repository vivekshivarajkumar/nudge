import 'dart:math';

import 'package:flutter/material.dart';

/// Two rounded blocks in a corner, standing on that corner: as fat and flat as
/// the tiles of the crowd. Reaches from -1 to 1.
final _heart = () {
  const long = Radius.circular(.5), tip = Radius.circular(.3);
  RRect block(double w, double h) => RRect.fromLTRBAndCorners(
    0,
    0,
    w,
    h,
    topLeft: tip,
    topRight: long,
    bottomLeft: long,
    bottomRight: long,
  );
  final p = Path.combine(
    PathOperation.union,
    Path()..addRRect(block(1.62, 1)),
    Path()..addRRect(block(1, 1.62)),
  ).transform(Matrix4.rotationZ(-pi * .75).storage);
  final b = p.getBounds();
  return p
      .shift(-b.center)
      .transform(Matrix4.diagonal3Values(2 / b.width, 2 / b.width, 1).storage);
}();

/// With [line], only an edge that wide.
void blockHeart(
  Canvas c,
  Offset at,
  double r,
  Color color, {
  double turn = 0,
  double? line,
}) {
  if (r < 1) return;
  final paint = Paint()..color = color;
  if (line != null) {
    paint
      ..style = PaintingStyle.stroke
      ..strokeWidth = line / r;
  }
  c.save();
  c.translate(at.dx, at.dy);
  c.rotate(turn);
  c.scale(r);
  c.drawPath(_heart, paint);
  c.restore();
}

double _part(double t, double from, double length) =>
    ((t - from) / length).clamp(0.0, 1.0);

/// A loudspeaker in the shape of a heart. It pumps twice, and every beat sends
/// out rings and throws hearts.
void speakerBurst(Canvas c, Size size, double t, List<Color> loud, Color ink) {
  if (t == 0 || t == 1) return;
  final middle = size.center(Offset.zero);
  const beats = [.05, .36];

  for (final (b, beat) in beats.indexed) {
    for (var i = 0; i < 2; i++) {
      final k = _part(t, beat + i * .13, .42);
      if (k == 0 || k == 1) continue;
      final out = Curves.easeOut.transform(k);
      blockHeart(
        c,
        middle,
        18 + 60 * out,
        loud[1 + (b * 2 + i) % 3],
        line: 10 * (1 - k),
      );
    }
    final n = 4 + b * 3;
    for (var i = 0; i < n; i++) {
      final k = _part(t, beat, .55);
      if (k == 0 || k == 1) continue;
      final a = -pi / 2 + (i + .5 - n / 2) * (b == 0 ? 1.35 : .82);
      final far = (76 + i * 5 % 3 * 10) * Curves.easeOutQuart.transform(k);
      blockHeart(
        c,
        // Thrown out, then they drop a little.
        middle + Offset(cos(a) * far, sin(a) * far + 26 * k * k),
        (10.0 + i * 7 % 3 * 2.5) * (1 - pow(k, 4)),
        loud[(i + b) % 4],
        turn: (i.isEven ? 1 : -1) * .5 * k,
      );
    }
  }

  // Hits at once and swings back, the cone inside a moment later.
  double hit(double late) => beats.fold(0.0, (s, b) {
    final d = t - b - late;
    return d < 0 ? s : max(s, exp(-d * 13) * min(1, d * 60));
  });
  final there =
      Curves.easeOutBack.transform(_part(t, 0, .09)) *
      (1 - Curves.easeInBack.transform(_part(t, .78, .2)));
  final r = 33 * there;
  blockHeart(c, middle, r * (1 + .42 * hit(0)), loud[0]);
  blockHeart(c, middle, r * (.62 + .3 * hit(.02)), ink);
  blockHeart(c, middle, r * (.3 + .34 * hit(.04)), loud[1]);
}

/// Hearts stand along the bottom like the bars of an equaliser and jump to the
/// beat. On the last beat the crowd lets go: they race up, each lane at its own
/// speed.
void crowdShower(Canvas c, Size size, double t, List<Color> loud) {
  if (t == 0 || t == 1) return;
  const beat = .105, go = .42;
  final lanes = (size.width / 48).round().clamp(5, 13);
  final wide = size.width / lanes, r = min(wide * .42, 24.0), step = r * 1.85;
  for (var i = 0; i < lanes; i++) {
    final tall = 4 + i * 5 % 4;
    // Jumps up on a beat, from where the one before has fallen to.
    final n = t ~/ beat, since = t / beat - n;
    double high(int n) =>
        n < 0 ? 0 : 1.5 + (i * 7 + n * 5) % 11 / 10 * (tall - 1);
    final level = max<double>(
      high(n - 1) * .5 * (1 - since),
      t >= go - .04
          ? 7 * min(1.0, (t - go + .04) * 40)
          : high(n) * min(1.0, since * 6) * (1 - .45 * since),
    );
    final speed = .27 + i * 4 % 7 * .02;
    for (var j = 0; j < tall; j++) {
      final up = _part(t, go + (tall - 1 - j) * .022 + i * 3 % 4 * .012, speed);
      final grow = up > 0 ? 1.0 : _part(level, j * 1.0, 1);
      if (up == 1 || grow == 0) continue;
      // Neighbours sway the same way, so they do not bump.
      final sway = j.isEven ? 1 : -1, big = (i + j).isEven ? 1 : -1;
      blockHeart(
        c,
        Offset(
          (i + .5) * wide + sway * wide * .25 * sin(up * 5),
          size.height - (j + .55) * step - (size.height + r) * pow(up, 1.5),
        ),
        r * grow * (1 + big * .2 * min(1, up * 3)),
        loud[j == 0 ? 1 : (j + 1) % 4],
        turn: sway * .28 * sin(up * 5),
      );
    }
  }
}

/// Three bars of an equaliser.
class TypingBars extends CustomPainter {
  final Animation<double> clock;
  final List<Color> colours;
  TypingBars(this.clock, this.colours) : super(repaint: clock);

  @override
  void paint(Canvas c, Size size) {
    for (var i = 0; i < 3; i++) {
      final up = pow(sin((clock.value - i * .11) * 2 * pi).abs(), 1.6);
      c.drawRRect(
        RRect.fromLTRBR(
          i * 12.5,
          size.height - 6 - 8 * up,
          i * 12.5 + 9,
          size.height,
          const Radius.circular(3),
        ),
        Paint()..color = colours[i],
      );
    }
  }

  @override
  bool shouldRepaint(TypingBars old) => old.colours != colours;
}
