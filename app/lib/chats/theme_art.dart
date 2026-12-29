import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../widgets/heart_reveal.dart';

/// What is drawn behind a chat. Everything after the hearts is [Motif].
enum ThemeArt {
  scattered,
  floating,
  dots,
  big,
  outline,
  cricket,
  chai,
  movies,
  music,
  travel,
  study,
  party,
  beach,
  monsoon,
  garden,
  paws,
  galaxy,
  diwali,
  holi,
  kolam;

  bool get isHearts => index <= outline.index;
}

/// A line of a drawing, filled in softly unless it is open.
typedef _Shape = (Path path, bool filled);

Path _poly(List<double> p, {bool close = true}) => Path()
  ..addPolygon([
    for (var i = 0; i < p.length; i += 2) Offset(p[i], p[i + 1]),
  ], close);
Path _circle(double x, double y, double r) =>
    Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
Path _box(double x, double y, double w, double h, double r) => Path()
  ..addRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
  );
Path _rays(double from, double to, int n) {
  final p = Path();
  for (var i = 0; i < n; i++) {
    final a = Offset.fromDirection(i * 2 * pi / n);
    p
      ..moveTo(a.dx * from, a.dy * from)
      ..lineTo(a.dx * to, a.dy * to);
  }
  return p;
}

Path _star(int points, double out, double inner) => Path()
  ..addPolygon([
    for (var i = 0; i < points * 2; i++)
      Offset.fromDirection(-pi / 2 + i * pi / points, i.isEven ? out : inner),
  ], true);
Path _flower(int petals, double at, double r) {
  var p = Path();
  for (var i = 0; i < petals; i++) {
    final o = Offset.fromDirection(-pi / 2 + i * 2 * pi / petals, at);
    p = Path.combine(PathOperation.union, p, _circle(o.dx, o.dy, r));
  }
  return p;
}

Path _drop(double r) => Path()
  ..moveTo(0, -r * 1.7)
  ..cubicTo(r * .5, -r * .8, r, -r * .3, r, r * .2)
  ..arcToPoint(Offset(-r, r * .2), radius: Radius.circular(r))
  ..cubicTo(-r, -r * .3, -r * .5, -r * .8, 0, -r * 1.7)
  ..close();
Path _cloud() => Path.combine(
  PathOperation.union,
  Path.combine(PathOperation.union, _circle(-4, -1, 6), _circle(4, -2, 5)),
  _box(-13, -1, 26, 9, 4.5),
);
Path _umbrella() => Path()
  ..moveTo(-13, 0)
  ..arcToPoint(const Offset(13, 0), radius: const Radius.circular(13))
  ..quadraticBezierTo(8.7, -4, 4.3, 0)
  ..quadraticBezierTo(0, -4, -4.3, 0)
  ..quadraticBezierTo(-8.7, -4, -13, 0)
  ..close();
Path _waves() => Path()
  ..moveTo(-13, 0)
  ..quadraticBezierTo(-8.7, -7, -4.3, 0)
  ..quadraticBezierTo(0, 7, 4.3, 0)
  ..quadraticBezierTo(8.7, -7, 13, 0);

final Map<ThemeArt, List<List<_Shape>>> _drawings = {
  ThemeArt.cricket: [
    [(_box(-4.5, -4, 9, 19, 3.5), true), (_box(-1.6, -15, 3.2, 11, 1.5), true)],
    [
      (_circle(0, 0, 8), true),
      (
        Path()
          ..moveTo(-3, -7)
          ..quadraticBezierTo(1, 0, -3, 7)
          ..moveTo(1, -7.6)
          ..quadraticBezierTo(5, 0, 1, 7.6),
        false,
      ),
    ],
    [
      for (final x in [-7.0, -1.2, 4.6]) (_box(x, -9, 2.6, 21, 1.2), true),
      (_poly([-6.5, -12, 6.5, -12], close: false), false),
    ],
  ],
  ThemeArt.chai: [
    [
      (_poly([-7, -5, 7, -5, 5, 12, -5, 12]), true),
      (_poly([-6.4, 0, 6.4, 0], close: false), false),
      (
        Path()
          ..moveTo(-3, -9)
          ..quadraticBezierTo(-6, -12, -3, -15)
          ..moveTo(3, -9)
          ..quadraticBezierTo(0, -12, 3, -15),
        false,
      ),
    ],
    [
      (
        Path()
          ..moveTo(0, -10)
          ..quadraticBezierTo(9, 0, 12, 7)
          ..quadraticBezierTo(0, 12, -12, 7)
          ..quadraticBezierTo(-9, 0, 0, -10)
          ..close(),
        true,
      ),
      (_poly([-6, 5, -3, 1, 0, 5, 3, 1, 6, 5], close: false), false),
    ],
    [
      (_circle(0, 0, 9), true),
      for (final (x, y) in [(-3.0, -3.0), (3.0, -2.0), (0.0, 4.0)])
        (_circle(x, y, 1), true),
    ],
  ],
  ThemeArt.movies: [
    [
      (_poly([-8, -2, 8, -2, 5.5, 13, -5.5, 13]), true),
      (_flower(5, 4.5, 4).shift(const Offset(0, -7)), true),
      (_poly([-2.6, -2, -1.8, 13], close: false), false),
      (_poly([2.6, -2, 1.8, 13], close: false), false),
    ],
    [
      (_box(-12, -5, 24, 16, 2.5), true),
      (_poly([-12, -7, 10, -13, 11, -9.5, -11, -4]), true),
    ],
    [(_star(5, 10, 4.6), true)],
    [
      (_circle(0, 0, 10), true),
      (_circle(0, 0, 1.6), true),
      for (var i = 0; i < 5; i++)
        (
          _circle(5.6 * cos(i * 2 * pi / 5), 5.6 * sin(i * 2 * pi / 5), 2),
          false,
        ),
    ],
  ],
  ThemeArt.music: [
    [
      (_circle(-3, 8, 4), true),
      (
        Path()
          ..moveTo(1, 8)
          ..lineTo(1, -11)
          ..quadraticBezierTo(3, -5, 8, -3),
        false,
      ),
    ],
    [
      (_circle(-8, 8, 3.6), true),
      (_circle(5, 5, 3.6), true),
      (_poly([-4.4, 8, -4.4, -8, 8.6, -11, 8.6, 5], close: false), false),
    ],
    [
      (
        Path()
          ..moveTo(-10, 4)
          ..arcToPoint(const Offset(10, 4), radius: const Radius.circular(10)),
        false,
      ),
      (_box(-13, 2, 6, 10, 2.6), true),
      (_box(7, 2, 6, 10, 2.6), true),
    ],
  ],
  ThemeArt.travel: [
    [
      (_poly([-13, 1, 13, -10, 5, 11, -1, 4]), true),
      (_poly([-1, 4, 13, -10], close: false), false),
    ],
    [
      (
        Path()
          ..moveTo(0, 13)
          ..cubicTo(-4, 6, -8, 2, -8, -3)
          ..arcToPoint(const Offset(8, -3), radius: const Radius.circular(8))
          ..cubicTo(8, 2, 4, 6, 0, 13)
          ..close(),
        true,
      ),
      (_circle(0, -3, 3), false),
    ],
    [
      (_box(-11, -6, 22, 16, 3.5), true),
      (_poly([-4, -6, -4, -10, 4, -10, 4, -6], close: false), false),
      (_poly([-5, -6, -5, 10], close: false), false),
      (_poly([5, -6, 5, 10], close: false), false),
    ],
    [
      (_poly([-14, 9, -5, -8, 1, 2, 5, -4, 14, 9]), true),
    ],
  ],
  ThemeArt.study: [
    [
      (
        Path()
          ..moveTo(0, -5)
          ..quadraticBezierTo(-6, -10, -13, -7)
          ..lineTo(-13, 8)
          ..quadraticBezierTo(-6, 5, 0, 10)
          ..quadraticBezierTo(6, 5, 13, 8)
          ..lineTo(13, -7)
          ..quadraticBezierTo(6, -10, 0, -5)
          ..close(),
        true,
      ),
      (_poly([0, -5, 0, 10], close: false), false),
    ],
    [
      (_poly([-3, -13, 3, -13, 3, 7, 0, 13, -3, 7]), true),
      (_poly([-3, -8, 3, -8], close: false), false),
      (_poly([-3, 7, 3, 7], close: false), false),
    ],
    [
      (
        Path()
          ..moveTo(-4, 6)
          ..cubicTo(-4, 2, -8, 1, -8, -4)
          ..arcToPoint(const Offset(8, -4), radius: const Radius.circular(8))
          ..cubicTo(8, 1, 4, 2, 4, 6)
          ..close(),
        true,
      ),
      (_poly([-3, 9.5, 3, 9.5], close: false), false),
    ],
  ],
  ThemeArt.party: [
    [
      (Path()..addOval(const Rect.fromLTWH(-8, -14, 16, 19)), true),
      (
        Path()
          ..moveTo(0, 5)
          ..quadraticBezierTo(-4, 9, 0, 12)
          ..quadraticBezierTo(3, 14, 0, 17),
        false,
      ),
    ],
    [
      (_box(-10, -3, 20, 14, 2), true),
      (_box(-12, -7, 24, 5, 1.6), true),
      (_poly([0, -7, 0, 11], close: false), false),
      (_poly([0, -7, -6, -12, 0, -7, 6, -12], close: false), false),
    ],
    [
      (_poly([0, -13, 8, 9, -8, 9]), true),
      (_circle(0, -13, 2.4), true),
      (_poly([-3, -4, 5.5, 2], close: false), false),
    ],
    [(_star(4, 8, 2.6), true)],
  ],
  ThemeArt.beach: [
    [(_circle(0, 0, 6), true), (_rays(9, 13, 8), false)],
    [
      (_waves().shift(const Offset(0, -3)), false),
      (_waves().shift(const Offset(0, 4)), false),
    ],
    [(_star(5, 11, 5.6), true)],
    [
      (_umbrella(), true),
      (_poly([0, -2, 0, 14], close: false), false),
    ],
  ],
  ThemeArt.monsoon: [
    [(_cloud(), true)],
    [(_drop(5), true)],
    [
      (_umbrella(), true),
      (
        Path()
          ..moveTo(0, -2)
          ..lineTo(0, 9)
          ..quadraticBezierTo(0, 13, 4, 12),
        false,
      ),
    ],
    [(_drop(3.6), true)],
  ],
  ThemeArt.garden: [
    [(_flower(5, 6, 4.8), true), (_circle(0, 0, 2.8), true)],
    [
      (
        Path()
          ..moveTo(0, 12)
          ..cubicTo(-11, 4, -8, -8, 0, -13)
          ..cubicTo(8, -8, 11, 4, 0, 12)
          ..close(),
        true,
      ),
      (_poly([0, -7, 0, 15], close: false), false),
    ],
    [
      (_poly([-6, -11, -2.5, -6, 0, -11, 2.5, -6, 6, -11, 6, 0, -6, 0]), true),
      (
        Path()
          ..moveTo(0, 0)
          ..lineTo(0, 14)
          ..moveTo(0, 11)
          ..quadraticBezierTo(6, 10, 7, 4),
        false,
      ),
    ],
  ],
  ThemeArt.paws: [
    [
      (Path()..addOval(const Rect.fromLTWH(-7, 0, 14, 11)), true),
      for (final (x, y) in [
        (-8.5, -2.0),
        (-3.2, -7.0),
        (3.2, -7.0),
        (8.5, -2.0),
      ])
        (_circle(x, y, 2.7), true),
    ],
    [
      (
        Path()
          ..moveTo(-12, 0)
          ..quadraticBezierTo(-2, -10, 7, 0)
          ..lineTo(13, -6)
          ..lineTo(13, 6)
          ..lineTo(7, 0)
          ..quadraticBezierTo(-2, 10, -12, 0)
          ..close(),
        true,
      ),
      (_circle(-6, -1, .8), false),
    ],
    [
      (
        [
          _circle(-9, -3, 3.4),
          _circle(-9, 3, 3.4),
          _circle(9, -3, 3.4),
          _circle(9, 3, 3.4),
          _box(-9, -2.4, 18, 4.8, 1),
        ].reduce((a, b) => Path.combine(PathOperation.union, a, b)),
        true,
      ),
    ],
  ],
  ThemeArt.galaxy: [
    [
      (_circle(0, 0, 7), true),
      (
        Path()
          ..moveTo(-7, -2)
          ..cubicTo(-22, 8, 10, 6, 14, -5)
          ..quadraticBezierTo(14, -8, 6.6, -3),
        false,
      ),
    ],
    [(_star(4, 9, 2.4), true)],
    [
      (
        Path.combine(
          PathOperation.difference,
          _circle(0, 0, 10),
          _circle(6, -3, 9),
        ),
        true,
      ),
    ],
    [(_circle(0, 0, 1.6), true)],
    [
      (
        Path()
          ..moveTo(0, -14)
          ..quadraticBezierTo(8, -4, 5, 7)
          ..lineTo(-5, 7)
          ..quadraticBezierTo(-8, -4, 0, -14)
          ..close(),
        true,
      ),
      (_circle(0, -3, 2.4), false),
      (_poly([-2.5, 10, 0, 15, 2.5, 10], close: false), false),
    ],
  ],
  ThemeArt.diwali: [
    [
      (
        Path()
          ..moveTo(-13, 2)
          ..quadraticBezierTo(0, 7, 13, 2)
          ..quadraticBezierTo(9, 13, 0, 13)
          ..quadraticBezierTo(-9, 13, -13, 2)
          ..close(),
        true,
      ),
      (_drop(4).shift(const Offset(0, -4)), true),
    ],
    [(_rays(4, 11, 12), false), (_circle(0, 0, 1.4), true)],
    [(_star(4, 8, 2.4), true)],
  ],
  ThemeArt.holi: [
    [
      (
        [
          _circle(0, 0, 8),
          _circle(9, -3, 3.6),
          _circle(-7, 6, 4),
          _circle(-5, -8, 3.4),
          _circle(6, 8, 3),
        ].reduce((a, b) => Path.combine(PathOperation.union, a, b)),
        true,
      ),
      (_circle(14, -7, 1.6), true),
      (_circle(-13, -1, 1.8), true),
    ],
    [(_drop(4.4), true)],
    [(_circle(-3, 0, 3), true), (_circle(5, 4, 1.8), true)],
  ],
  ThemeArt.kolam: [
    [
      for (var i = 0; i < 4; i++)
        (
          (Path()
                ..moveTo(0, 0)
                ..cubicTo(-13, -9, -7, -21, 0, -21)
                ..cubicTo(7, -21, 13, -9, 0, 0))
              .transform(Matrix4.rotationZ(i * pi / 2).storage),
          false,
        ),
      for (final (x, y) in [
        (0.0, -13.0),
        (13.0, 0.0),
        (0.0, 13.0),
        (-13.0, 0.0),
      ])
        (_circle(x, y, 1.5), true),
    ],
    [(_circle(0, 0, 1.8), true)],
  ],
};

/// Opaque pattern derived from the wallpaper, independent of the hidden art.
class MessageCover extends CustomPainter {
  final ThemeArt? art;
  final Color ink, paper;
  final int seed;
  final CustomPainter? pattern;
  const MessageCover(this.art, this.ink, this.paper, this.seed, {this.pattern});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final random = Random(seed);
    final colours = [
      for (final amount in [.08, .18, .36, .58, .78])
        Paint()..color = Color.lerp(paper, ink, amount)!,
    ];
    // The same terminal or desktop drawing as the chat, on an opaque grid.
    final theme = pattern == null ? art : null;
    final step = theme == null
        ? 11
        : theme.isHearts
        ? 18
        : 29;
    final cols = max(1, (size.width / step).round());
    final rows = max(1, (size.height / step).round());
    final w = size.width / cols, h = size.height / rows;
    final side = min(w, h);
    canvas.drawRect(Offset.zero & size, colours.first);
    for (var y = 0; y < rows; y++) {
      for (var x = 0; x < cols; x++) {
        final cell = Rect.fromLTWH(x * w, y * h, w, h);
        if (theme == null) {
          final levels = pattern == null ? colours.length : 2;
          canvas.drawRect(cell, colours[random.nextInt(levels)]);
          continue;
        }
        final level = 1 + random.nextInt(4);
        final paint = colours[level];
        if (theme.isHearts) {
          final r = side * (.18 + level * .05);
          if (theme == ThemeArt.dots) {
            canvas.drawCircle(cell.center, r, paint);
          } else {
            canvas.drawPath(heartPath(cell.center, r), paint);
          }
          continue;
        }
        final drawings = _drawings[theme]!;
        final symbol = drawings[(x + 2 * y) % drawings.length];
        canvas.save();
        canvas.translate(cell.center.dx, cell.center.dy);
        canvas.scale(side / 40);
        final line = _pen(paint.color, 1.8);
        for (final (path, filled) in symbol) {
          if (filled) canvas.drawPath(path, colours[1]);
          canvas.drawPath(path, line);
        }
        canvas.restore();
      }
    }
    if (pattern != null) {
      canvas.save();
      canvas.scale(.6);
      pattern!.paint(canvas, size / .6);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(MessageCover old) =>
      pattern != old.pattern ||
      seed != old.seed ||
      art != old.art ||
      ink != old.ink ||
      paper != old.paper;
}

/// Small drawings, faint enough to read over.
class MotifPainter extends CustomPainter {
  final ThemeArt art;
  final List<Color> tints;
  const MotifPainter(this.art, this.tints);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final r = Random(5), all = _drawings[art]!;
    // Kolam is drawn on an even grid of dots, the rest is scattered.
    final even = art == ThemeArt.kolam;
    final step = even ? 46.0 : 66.0;
    var row = 0;
    for (var y = step / 2; y < size.height + step; y += step, row++) {
      var col = 0;
      for (
        var x = row.isEven || even ? step / 3 : step * 5 / 6;
        x < size.width + step;
        x += step, col++
      ) {
        final jump = Offset(r.nextDouble() - .5, r.nextDouble() - .5) * 18;
        final turn = (r.nextDouble() - .5) * .7,
            grow = .8 + r.nextDouble() * .3;
        canvas.save();
        canvas.translate(x + (even ? 0 : jump.dx), y + (even ? 0 : jump.dy));
        if (!even) {
          canvas.rotate(turn);
          canvas.scale(grow);
        }
        final color = tints[(col + row * 2) % tints.length];
        final what = even ? (col + row) % 2 : (col + row * 2) % all.length;
        for (final (path, filled) in all[what]) {
          if (filled) {
            canvas.drawPath(
              path,
              Paint()..color = color.withValues(alpha: color.a * .5),
            );
          }
          canvas.drawPath(
            path,
            Paint()
              ..color = color
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.5
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round,
          );
        }
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(MotifPainter old) => old.art != art || old.tints != tints;
}

final Map<LookSymbol, List<_Shape>> _symbols = {
  LookSymbol.dusk: [
    (Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 9)), false),
    (
      Path()
        ..moveTo(-9, -1)
        ..cubicTo(-26, 16, 22, -3, 8, -5),
      false,
    ),
    (
      Path()
        ..moveTo(8, -11)
        ..lineTo(13, -11)
        ..moveTo(10.5, -13.5)
        ..lineTo(10.5, -8.5),
      false,
    ),
  ],
  LookSymbol.breeze: [
    (
      Path()
        ..moveTo(-11, -5)
        ..lineTo(0, -5)
        ..cubicTo(6, -5, 5, -14, -1, -11)
        ..moveTo(-14, 0)
        ..lineTo(10, 0)
        ..cubicTo(16, 0, 15, -9, 9, -6)
        ..moveTo(-8, 5)
        ..lineTo(4, 5)
        ..cubicTo(10, 5, 9, 14, 3, 11),
      false,
    ),
  ],
  LookSymbol.balloon: _drawings[ThemeArt.party]![0],
  LookSymbol.mango: [
    (
      Path()
        ..moveTo(3, -9)
        ..cubicTo(13, -8, 14, 6, 5, 11)
        ..cubicTo(-3, 15, -14, 11, -12, 3)
        ..cubicTo(-10, -5, -4, -4, 3, -9)
        ..close(),
      true,
    ),
    (
      Path()
        ..moveTo(3, -9)
        ..quadraticBezierTo(4, -16, 13, -14)
        ..quadraticBezierTo(11, -8, 3, -9)
        ..close(),
      true,
    ),
  ],
  LookSymbol.leaf: _drawings[ThemeArt.garden]![1],
  LookSymbol.umbrella: _drawings[ThemeArt.monsoon]![2],
  LookSymbol.flower: _drawings[ThemeArt.garden]![0],
  LookSymbol.jamun: [
    (Path()..addOval(const Rect.fromLTWH(-12, -2, 11, 14)), true),
    (Path()..addOval(const Rect.fromLTWH(1, -2, 11, 14)), true),
    (
      Path()
        ..moveTo(-6, -2)
        ..quadraticBezierTo(-5, -9, 0, -12)
        ..quadraticBezierTo(5, -9, 6, -2),
      false,
    ),
    (
      Path()
        ..moveTo(0, -12)
        ..quadraticBezierTo(6, -17, 12, -12)
        ..quadraticBezierTo(6, -8, 0, -12)
        ..close(),
      true,
    ),
  ],
  LookSymbol.heart: [(heartPath(Offset.zero, 11), true)],
  LookSymbol.sun: _drawings[ThemeArt.beach]![0],
  LookSymbol.feather: [
    (
      Path()
        ..moveTo(-9, 12)
        ..cubicTo(-13, 0, -2, -14, 11, -13)
        ..cubicTo(13, 0, 2, 12, -9, 12)
        ..close(),
      true,
    ),
    (_circle(4, -6, 3.4), true),
    (_poly([-13, 15, 2, -3], close: false), false),
  ],
  LookSymbol.cup: _drawings[ThemeArt.chai]![0],
  LookSymbol.planet: _drawings[ThemeArt.galaxy]![0],
  LookSymbol.bat: [
    for (final (path, filled) in _drawings[ThemeArt.cricket]![0])
      (
        path.transform(
          (Matrix4.rotationZ(.6)..translateByDouble(-2, 0, 0, 1)).storage,
        ),
        filled,
      ),
    (_circle(8, 9, 4), true),
  ],
};

/// The mark of an app theme on its round button.
class SymbolPainter extends CustomPainter {
  final Look look;

  /// 0 in the middle of the picker, 1 for the others.
  final double faint;
  const SymbolPainter(this.look, {this.faint = 0});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 48);
    final line = Color.lerp(look.strong, Colors.white, faint)!;
    final fill = Color.lerp(look.top, const Color(0x73FFFFFF), faint)!;
    for (final (path, filled) in _symbols[look.symbol]!) {
      if (filled) canvas.drawPath(path, Paint()..color = fill);
      canvas.drawPath(path, _pen(line, 1.9));
    }
  }

  @override
  bool shouldRepaint(SymbolPainter old) =>
      old.look != look || old.faint != faint;
}

Paint _pen(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// The mark of [look], small and pale, over a whole page.
void paintSymbols(Canvas canvas, Size size, Look look, double alpha) {
  final r = Random(3);
  final line = _pen(Colors.white.withValues(alpha: alpha), 1.5);
  final fill = Paint()..color = Colors.white.withValues(alpha: alpha * .5);
  const step = 84.0;
  var row = 0;
  for (var y = step / 2; y < size.height + step; y += step, row++) {
    for (
      var x = row.isEven ? step / 3 : step * 5 / 6;
      x < size.width + step;
      x += step
    ) {
      canvas.save();
      canvas.translate(
        x + r.nextDouble() * 24 - 12,
        y + r.nextDouble() * 24 - 12,
      );
      canvas.rotate(r.nextDouble() - .5);
      canvas.scale(.7 + r.nextDouble() * .4);
      for (final (path, filled) in _symbols[look.symbol]!) {
        if (filled) canvas.drawPath(path, fill);
        canvas.drawPath(path, line);
      }
      canvas.restore();
    }
  }
}
