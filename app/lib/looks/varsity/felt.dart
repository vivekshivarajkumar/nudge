import 'dart:math';

import 'package:flutter/material.dart';

import '../line_icons.dart';

const navy = Color(0xFF12284B), crimson = Color(0xFFA3162E);
const cream = Color(0xFFF4F1E6), gold = Color(0xFFF2B632);

/// Three layers of felt: the outline, the edge inside it, and the top.
class Felt {
  final Color out, edge, top;
  const Felt(this.out, this.edge, this.top);

  static const mark = Felt(crimson, cream, crimson);
  static const people = [
    Felt(navy, cream, crimson),
    Felt(gold, navy, gold),
    Felt(crimson, navy, cream),
    Felt(navy, gold, navy),
  ];
}

/// One big letter cut out of felt.
class FeltLetter extends CustomPainter {
  final String letter;
  final Felt felt;
  final bool star;
  const FeltLetter(this.letter, this.felt, {this.star = false});

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn 56 wide. Wide letters get smaller, so that their edge still fits.
    canvas.save();
    canvas.scale(size.width / 56);
    canvas.translate(1, 1);
    TextPainter text(double size, Paint ink) => TextPainter(
      text: TextSpan(
        text: letter,
        style: TextStyle(
          fontFamily: 'Graduate',
          fontSize: size,
          foreground: ink,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final wide = text(46, Paint());
    final height = 46.0 * min(1.0, 43 / wide.width);
    wide.dispose();
    for (final (color, width) in [
      (felt.out, 11.0),
      (felt.edge, 6.5),
      (felt.top, 1.5),
    ]) {
      for (final style in [PaintingStyle.stroke, PaintingStyle.fill]) {
        final t = text(
          height,
          Paint()
            ..color = color
            ..style = style
            ..strokeWidth = width
            ..strokeJoin = StrokeJoin.round,
        );
        // Capitals of Graduate are .7 of their size high.
        final base = t.computeDistanceToActualBaseline(TextBaseline.alphabetic);
        t.paint(canvas, Offset(27 - t.width / 2, 27 + height * .35 - base));
        t.dispose();
      }
    }
    if (star) {
      final burst = burstPath(const Rect.fromLTWH(33, -1, 22, 22));
      canvas.drawPath(burst, Paint()..color = navy);
      canvas.drawPath(
        burstPath(const Rect.fromLTWH(35, 1, 18, 18)),
        Paint()..color = gold,
      );
      canvas.drawPath(
        lineHeart(const Rect.fromLTWH(39.4, 6, 9.2, 8.4)),
        Paint()..color = crimson,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(FeltLetter old) =>
      old.letter != letter || old.felt != felt || old.star != star;
}

/// A star with many short points, pulled wide when [r] is.
Path burstPath(Rect r) {
  final line =
      (Path()..addRRect(
            RRect.fromRectAndRadius(r, Radius.circular(r.shortestSide / 2)),
          ))
          .computeMetrics()
          .first;
  final points = (line.length / r.shortestSide * 3.6).round() * 2;
  final deep = r.shortestSide * .11;
  final out = Path();
  for (var i = 0; i < points; i++) {
    final at = line.getTangentForOffset(line.length * i / points)!;
    final side = Offset(-at.vector.dy, at.vector.dx);
    final p = at.position + side * (i.isOdd ? deep : 0);
    i == 0 ? out.moveTo(p.dx, p.dy) : out.lineTo(p.dx, p.dy);
  }
  return out..close();
}

class Burst extends CustomPainter {
  final Color color;
  const Burst(this.color);

  @override
  void paint(Canvas canvas, Size size) =>
      canvas.drawPath(burstPath(Offset.zero & size), Paint()..color = color);

  @override
  bool shouldRepaint(Burst old) => old.color != color;
}

/// A heart out of the same felt.
class FeltHeart extends CustomPainter {
  final Felt felt;
  const FeltHeart(this.felt);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 56);
    final heart = lineHeart(const Rect.fromLTRB(9, 10, 47, 47));
    for (final (color, width) in [(felt.out, 13.0), (felt.edge, 7.0)]) {
      canvas.drawPath(
        heart,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = width
          ..strokeJoin = StrokeJoin.round,
      );
    }
    canvas.drawPath(heart, Paint()..color = felt.top);
    canvas.restore();
  }

  @override
  bool shouldRepaint(FeltHeart old) => old.felt != felt;
}

/// The cuff of a jacket: three stripes that end at [bottom].
class Sleeve extends CustomPainter {
  final double bottom;
  const Sleeve(this.bottom);

  @override
  void paint(Canvas canvas, Size size) {
    void stripe(double up, double high, Color color) => canvas.drawRect(
      Rect.fromLTWH(0, bottom - up, size.width, high),
      Paint()..color = color,
    );
    stripe(32, 3, cream);
    stripe(26, 14, cream);
    stripe(24, 10, crimson);
    stripe(9, 3, cream);
  }

  @override
  bool shouldRepaint(Sleeve old) => old.bottom != bottom;
}

/// The stripes on the sleeve of a jacket. The seed picks colours and slant.
class SleeveCover extends CustomPainter {
  final String seed;
  const SleeveCover(this.seed);

  static const _cloth = [
    [navy, cream, crimson],
    [crimson, cream, navy],
    [navy, gold, crimson],
    [Color(0xFF0B1A33), gold, cream],
    [Color(0xFF7C0F22), gold, navy],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final random = Random(
      seed.codeUnits.fold<int>(11, (a, c) => a * 31 + c & 0xffffff),
    );
    final [base, light, dark] = _cloth[random.nextInt(_cloth.length)];
    canvas.clipRect(Offset.zero & size);
    canvas.drawRect(Offset.zero & size, Paint()..color = base);
    canvas.save();
    canvas.translate(size.width / 2, size.height * .72);
    // Up to the right: the back button is at the top left.
    canvas.rotate(-.2 - random.nextDouble() * .1);
    final wide = size.width * 1.3;
    void stripe(double y, double high, Color color) => canvas.drawRect(
      Rect.fromLTWH(-wide / 2, y - high / 2, wide, high),
      Paint()..color = color,
    );
    final seam = Paint()
      ..color = light.withValues(alpha: .55)
      ..strokeWidth = 1.5;
    stripe(0, 62, light);
    stripe(0, 42, dark);
    for (final y in [-46.0, 46.0]) {
      stripe(y, 9, light);
    }
    for (final y in [-60.0, 60.0, -15.0, 15.0]) {
      for (var x = -wide / 2; x < wide / 2; x += 9) {
        canvas.drawLine(Offset(x, y), Offset(x + 5, y), seam);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SleeveCover old) => old.seed != seed;
}
