import 'dart:math';

import 'package:flutter/material.dart';

/// A little creature put together from a colour, a head, eyes, a mouth and
/// something on top. For people who want another picture for one friend.
///
/// Phones write them as `mix-` and one digit for each part, so a part keeps its
/// number and new ones go last.
class Creature {
  final int coat, head, eyes, mouth, top;
  const Creature(this.coat, this.head, this.eyes, this.mouth, this.top);

  /// Light, middle and edge. None is light blue: that one is the logo.
  static const _coats = [
    (0xFFFFC58A, 0xFFFF6A3D, 0xFFDB2B36), //
    (0xFFFFF6B0, 0xFFFFC933, 0xFFF08A00),
    (0xFFE0FF9C, 0xFF86D84F, 0xFF2F9A4B),
    (0xFFEBD0FF, 0xFFA56BFF, 0xFF6B25DE),
    (0xFFFFCADB, 0xFFFF6FA3, 0xFFE0327A),
    (0xFFA6F2D8, 0xFF35BF9C, 0xFF0D7A6C),
    (0xFFFFE6C9, 0xFFD99A63, 0xFF93552F),
    (0xFFF6F1FF, 0xFFBDB1DA, 0xFF7466A3),
  ];
  static const _heads = 5, _eyes = 6, _mouths = 6, _tops = 7;

  factory Creature.random(Random random) => Creature(
    random.nextInt(_coats.length),
    random.nextInt(_heads),
    random.nextInt(_eyes),
    random.nextInt(_mouths),
    random.nextInt(_tops),
  );

  /// Null for anything this app cannot draw, as it may come from a friend.
  static Creature? parse(String id) {
    final m = _form.firstMatch(id);
    if (m == null) return null;
    final [a, b, c, d, e] = [for (var i = 1; i < 6; i++) int.parse(m[i]!)];
    return a < _coats.length &&
            b < _heads &&
            c < _eyes &&
            d < _mouths &&
            e < _tops
        ? Creature(a, b, c, d, e)
        : null;
  }

  static final _form = RegExp(r'^mix-(\d)(\d)(\d)(\d)(\d)$');
  String get id => 'mix-$coat$head$eyes$mouth$top';

  /// Not on its own colour, and the red feeler not on red.
  bool standsOutOn(Color back) {
    double far(Color a) =>
        (a.r - back.r).abs() + (a.g - back.g).abs() + (a.b - back.b).abs();
    return far(_mid) > .55 && far(const Color(0xFFE8304F)) > .3;
  }

  // Drawing: around the middle, 100 units wide. Shapes and gradients only.

  static const _box = Rect.fromLTRB(-36, -24, 36, 44);
  static const _ink = Color(0xFF1A1033);
  static Paint get _fill => Paint()..color = _ink;
  static Paint _line([double width = 3.6]) => Paint()
    ..color = _ink
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width;

  Color get _light => Color(_coats[coat].$1);
  Color get _mid => Color(_coats[coat].$2);
  Color get _edge => Color(_coats[coat].$3);

  Path get _shape => switch (head) {
    0 => Path()..addOval(const Rect.fromLTRB(-34, -24, 34, 44)),
    1 =>
      Path()..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTRB(-32, -23, 32, 43),
          const Radius.circular(19),
        ),
      ),
    2 =>
      Path()
        ..moveTo(0, -26)
        ..cubicTo(20, -26, 35, 2, 35, 20)
        ..cubicTo(35, 38, 18, 44, 0, 44)
        ..cubicTo(-18, 44, -35, 38, -35, 20)
        ..cubicTo(-35, 2, -20, -26, 0, -26)
        ..close(),
    // Fluffy.
    3 =>
      [
        for (var i = 0; i < 9; i++)
          Path()..addOval(
            Rect.fromCircle(
              center: Offset(
                25 * sin(i * 2 * pi / 9),
                10 - 24 * cos(i * 2 * pi / 9),
              ),
              radius: 11.5,
            ),
          ),
      ].fold(
        Path()..addOval(const Rect.fromLTRB(-26, -15, 26, 35)),
        (all, puff) => Path.combine(PathOperation.union, all, puff),
      ),
    _ =>
      Path()
        ..moveTo(-24, -20)
        ..quadraticBezierTo(0, -27, 24, -20)
        ..quadraticBezierTo(38, 10, 36, 32)
        ..quadraticBezierTo(18, 47, 0, 43)
        ..quadraticBezierTo(-18, 47, -36, 32)
        ..quadraticBezierTo(-38, 10, -24, -20)
        ..close(),
  };

  Paint _glow(Rect box) => Paint()
    ..shader = RadialGradient(
      center: const Alignment(-.4, -.6),
      radius: 1.15,
      colors: [_light, _mid, _edge],
      stops: const [0, .45, 1],
    ).createShader(box);

  void paint(Canvas canvas, double diameter) {
    canvas
      ..save()
      ..scale(diameter / 100);
    _paintBehind(canvas);
    final shape = _shape;
    canvas
      ..drawPath(shape, _glow(_box))
      ..save()
      ..clipPath(shape)
      ..drawOval(
        const Rect.fromLTRB(-27, -19, -7, -8),
        Paint()..color = const Color(0x73FFFFFF),
      )
      ..drawPath(
        shape,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..color = _edge.withValues(alpha: .55),
      )
      ..restore();
    for (final side in [-1.0, 1.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(side * 24, 19), width: 10, height: 6),
        Paint()..color = const Color(0x99FF86B0),
      );
    }
    _paintEyes(canvas);
    _paintMouth(canvas);
    _paintTop(canvas);
    canvas.restore();
  }

  /// Ears are part of the head.
  void _paintBehind(Canvas canvas) {
    final inside = Paint()..color = const Color(0xFFFFB3C7);
    for (final side in [-1.0, 1.0]) {
      canvas
        ..save()
        ..scale(side, 1);
      void ear(Path path, Path inner) => canvas
        ..drawPath(path, _glow(path.getBounds()))
        ..drawPath(inner, inside);
      Path pointed(double by) => Path()
        ..moveTo(9 + by, -19)
        ..quadraticBezierTo(20, -36 + by, 27, -44 + by * 2)
        ..quadraticBezierTo(35, -28 + by, 33 - by, -4)
        ..close();
      if (top == 0) ear(pointed(0), pointed(4));
      if (top == 5) {
        Path long(double by) =>
            Path()..addOval(Rect.fromLTRB(6 + by, -50 + by, 23 - by, -8));
        ear(long(0), long(4.5));
      }
      if (top == 6) {
        Path round(double by) => Path()
          ..addOval(
            Rect.fromCircle(center: const Offset(25, -21), radius: 14 - by),
          );
        ear(round(0), round(6));
      }
      canvas.restore();
    }
  }

  void _paintTop(Canvas canvas) {
    switch (top) {
      case 1: // a crown
        final crown = Path()
          ..moveTo(-18, -18)
          ..lineTo(-21, -40)
          ..lineTo(-9, -31)
          ..lineTo(0, -46)
          ..lineTo(9, -31)
          ..lineTo(21, -40)
          ..lineTo(18, -18)
          ..quadraticBezierTo(0, -24, -18, -18)
          ..close();
        canvas
          ..drawPath(
            crown,
            Paint()
              ..shader = const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFFE98A), Color(0xFFF2A900)],
              ).createShader(crown.getBounds()),
          )
          ..drawPath(crown, _line(2)..color = const Color(0xFFB87400))
          ..drawCircle(
            const Offset(0, -27),
            3,
            Paint()..color = const Color(0xFFE8304F),
          );
      case 2: // a feeler
        canvas
          ..drawPath(
            Path()
              ..moveTo(0, -23)
              ..quadraticBezierTo(-5, -32, 1, -38),
            _line(3.2),
          )
          ..drawCircle(
            const Offset(1, -41),
            6.5,
            Paint()..color = const Color(0xFFE8304F),
          )
          ..drawCircle(
            const Offset(-1, -43),
            2,
            Paint()..color = const Color(0xCCFFFFFF),
          );
      case 3: // a seedling
        canvas.drawPath(
          Path()
            ..moveTo(0, -20)
            ..lineTo(0, -32),
          _line(3.2)..color = const Color(0xFF23743B),
        );
        for (final side in [-1.0, 1.0]) {
          canvas.drawPath(
            Path()
              ..moveTo(0, -30)
              ..cubicTo(side * 3, -46, side * 16, -47, side * 21, -44)
              ..cubicTo(side * 20, -32, side * 9, -27, 0, -30)
              ..close(),
            Paint()..color = Color(side < 0 ? 0xFF3FA95A : 0xFF5CC873),
          );
        }
      case 4: // a party hat
        final hat = Path()
          ..moveTo(-17, -17)
          ..lineTo(0, -47)
          ..lineTo(17, -17)
          ..quadraticBezierTo(0, -25, -17, -17)
          ..close();
        canvas
          ..drawPath(hat, Paint()..color = const Color(0xFF5A46D8))
          ..save()
          ..clipPath(hat);
        for (final y in [-24.0, -37.0]) {
          canvas.drawLine(
            Offset(-20, y),
            Offset(20, y - 8),
            Paint()
              ..color = const Color(0xFFFFD23F)
              ..strokeWidth = 4,
          );
        }
        canvas
          ..restore()
          ..drawCircle(
            const Offset(0, -46),
            4.5,
            Paint()..color = const Color(0xFFFFF3D6),
          );
    }
  }

  void _paintEyes(Canvas canvas) {
    void shiny(double x, double w, double h) {
      final at = Offset(x, 4);
      canvas
        ..drawOval(Rect.fromCenter(center: at, width: w, height: h), _fill)
        ..drawCircle(
          at.translate(-w * .14, -h * .2),
          w * .23,
          Paint()..color = Colors.white,
        )
        ..drawCircle(
          at.translate(w * .16, h * .2),
          w * .1,
          Paint()..color = Colors.white,
        );
    }

    void shut(double x, double bend) => canvas.drawPath(
      Path()
        ..moveTo(x - 6.5, 5)
        ..quadraticBezierTo(x, 5 + bend, x + 6.5, 5),
      _line(),
    );
    switch (eyes) {
      case 0:
        shiny(-13, 12, 15);
        shiny(13, 12, 15);
      case 1:
        shut(-13, -10);
        shut(13, -10);
      case 2: // sunglasses
        for (final x in [-13.5, 13.5]) {
          canvas
            ..drawRRect(
              RRect.fromRectAndCorners(
                Rect.fromCenter(center: Offset(x, 4), width: 23, height: 15),
                topLeft: const Radius.circular(4),
                topRight: const Radius.circular(4),
                bottomLeft: const Radius.circular(8),
                bottomRight: const Radius.circular(8),
              ),
              _fill,
            )
            ..drawLine(
              Offset(x - 6, 5),
              Offset(x - 1, 0),
              _line(2.4)..color = const Color(0x99FFFFFF),
            );
        }
        canvas.drawLine(const Offset(-4, 0), const Offset(4, 0), _line(3));
      case 3:
        shiny(-13, 12, 15);
        shut(13, -9);
      case 4:
        shut(-13, 7);
        shut(13, 7);
      case 5: // only one
        canvas.drawCircle(
          const Offset(0, 3),
          13.5,
          Paint()..color = Colors.white,
        );
        shiny(0, 15, 16);
    }
  }

  void _paintMouth(Canvas canvas) {
    final smile = Path()
      ..moveTo(-9, 23)
      ..quadraticBezierTo(0, 33, 9, 23);
    switch (mouth) {
      case 0:
        canvas.drawPath(smile, _line(3.4));
      case 1:
        final open = Path()
          ..moveTo(-11, 21)
          ..quadraticBezierTo(0, 23.5, 11, 21)
          ..cubicTo(11, 41, -11, 41, -11, 21)
          ..close();
        canvas
          ..drawPath(open, _fill)
          ..save()
          ..clipPath(open)
          ..drawOval(
            const Rect.fromLTWH(-8, 29, 16, 12),
            Paint()..color = const Color(0xFFFF6F91),
          )
          ..restore();
      case 2:
        canvas.drawOval(const Rect.fromLTWH(-4.5, 21, 9, 11), _fill);
      case 3: // a moustache
        for (final side in [-1.0, 1.0]) {
          canvas.drawPath(
            Path()
              ..moveTo(0, 20)
              ..cubicTo(side * 7, 15, side * 13, 24, side * 21, 18)
              ..cubicTo(side * 19, 31, side * 5, 32, 0, 24)
              ..close(),
            _fill,
          );
        }
      case 4: // like a cat
        canvas.drawPath(
          Path()
            ..moveTo(-10, 22)
            ..quadraticBezierTo(-5, 31, 0, 23)
            ..quadraticBezierTo(5, 31, 10, 22),
          _line(3.2),
        );
      case 5: // a tooth
        canvas
          ..drawRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(1, 26, 6, 7.5),
              const Radius.circular(1.8),
            ),
            Paint()..color = Colors.white,
          )
          ..drawPath(smile, _line(3.4));
    }
  }
}

class CreatureView extends StatelessWidget {
  final Creature creature;
  final double size;
  const CreatureView(this.creature, {super.key, required this.size});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _CreaturePainter(creature));
}

class _CreaturePainter extends CustomPainter {
  final Creature creature;
  const _CreaturePainter(this.creature);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate(size.width / 2, size.height / 2);
    creature.paint(canvas, size.shortestSide);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CreaturePainter old) => old.creature.id != creature.id;
}
