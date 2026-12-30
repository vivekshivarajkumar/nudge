import 'dart:math';

import 'package:flutter/material.dart';

import '../widgets/nudge_orb.dart';

/// A layered character shared by profile and invitation pictures.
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
    (0xFFFFD5BA, 0xFFFF5266, 0xFFC91750),
    (0xFFDBDDFF, 0xFF747BFF, 0xFF4226C0),
  ];
  static const _eyes = 8, _mouths = 7, _tops = 10;

  // Prefer unused traits, falling back to the least recent when all were used.
  static int pick(Random random, List<int> options, Iterable<int> recent) {
    for (final value in recent) {
      if (options.length == 1) break;
      options.remove(value);
    }
    return options[random.nextInt(options.length)];
  }

  /// Every set of ten choices covers all ten colours and accessories.
  static Iterable<Creature> choices(Random random) sync* {
    final recent = <Creature>[];
    for (var i = 0; i < _tops; i++) {
      final next = Creature.random(random, recent: recent.reversed);
      recent.add(next);
      yield next;
    }
  }

  factory Creature.random(
    Random random, {
    Iterable<Creature> recent = const [],
  }) {
    int part(int count, int Function(Creature) read, {int window = 2}) => pick(
      random,
      List.generate(count, (i) => i),
      recent.take(window).map(read),
    );
    return Creature(
      part(_coats.length, (c) => c.coat, window: 10),
      part(_shapes.length, (c) => c.head),
      part(_eyes, (c) => c.eyes),
      part(_mouths, (c) => c.mouth),
      part(_tops, (c) => c.top, window: 10),
    );
  }

  /// Null for anything this app cannot draw, as it may come from a friend.
  static Creature? parse(String id) {
    final m = _form.firstMatch(id);
    if (m == null) return null;
    final [a, b, c, d, e] = [for (var i = 1; i < 6; i++) int.parse(m[i]!)];
    return a < _coats.length &&
            b < _shapes.length &&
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

  // Reuse the silhouettes as the picker draws many faces at once.
  static final _shapes = [
    Orb.body,
    Path()..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(-46, -45, 46, 46),
        const Radius.circular(32),
      ),
    ),
    Path()
      ..moveTo(0, -46)
      ..cubicTo(30, -46, 48, -10, 48, 14)
      ..cubicTo(48, 37, 28, 46, 0, 46)
      ..cubicTo(-28, 46, -48, 37, -48, 14)
      ..cubicTo(-48, -10, -30, -46, 0, -46)
      ..close(),
    // A soft, scalloped cloud.
    [
      for (var i = 0; i < 8; i++)
        Path()..addOval(
          Rect.fromCircle(
            center: Offset.fromDirection(i * pi / 4, 29),
            radius: 20,
          ),
        ),
    ].fold(
      Path()..addOval(const Rect.fromLTRB(-31, -31, 31, 31)),
      (all, puff) => Path.combine(PathOperation.union, all, puff),
    ),
    Path()..addOval(const Rect.fromLTRB(-49, -43, 49, 44)),
    // A mochi with two plump cheeks.
    Path()
      ..moveTo(0, -43)
      ..cubicTo(34, -43, 35, -21, 46, -3)
      ..cubicTo(63, 28, 31, 50, 0, 43)
      ..cubicTo(-31, 50, -63, 28, -46, -3)
      ..cubicTo(-35, -21, -34, -43, 0, -43)
      ..close(),
  ];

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
    final (light, mid, edge) = _coats[coat];
    canvas
      ..save()
      ..translate(0, 7)
      ..scale(.84);
    Orb.paintShell(canvas, _shapes[head], light, mid, edge);
    canvas.restore();
    for (final x in [-26.0, 26.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 17), width: 11, height: 6),
        Paint()..color = const Color(0xDEFF86A8),
      );
    }
    _paintEyes(canvas);
    _paintNose(canvas);
    canvas.save();
    canvas.translate(0, -4);
    _paintMouth(canvas);
    canvas.restore();
    _paintTop(canvas);
    canvas.restore();
  }

  /// Ears are part of the head.
  void _paintBehind(Canvas canvas) {
    if (top == 9) {
      canvas.drawArc(
        const Rect.fromLTRB(-39, -37, 39, 46),
        pi,
        pi,
        false,
        _line(6),
      );
    }
    final inside = Paint()..color = const Color(0xFFFFB3C7);
    for (final side in [-1.0, 1.0]) {
      canvas
        ..save()
        ..scale(side, 1);
      void ear(Path path, Path inner) => canvas
        ..drawPath(path, _glow(path.getBounds()))
        ..drawPath(inner, inside);
      if (top == 0) {
        Path pointed(double by) => Path()
          ..moveTo(7 + by, -20)
          ..cubicTo(17, -36 + by, 26, -48 + by * 2, 32 - by, -41 + by)
          ..quadraticBezierTo(40 - by, -31, 36 - by, -4)
          ..close();
        ear(pointed(0), pointed(5));
      }
      if (top == 5) {
        canvas.translate(17, -29);
        canvas.rotate(.24);
        Path long(double by) =>
            Path()..addOval(Rect.fromLTRB(-11 + by, -21 + by, 11 - by, 21));
        ear(long(0), long(5));
      }
      if (top == 6) {
        Path round(double by) => Path()
          ..addOval(
            Rect.fromCircle(center: const Offset(26, -22), radius: 17 - by),
          );
        ear(round(0), round(6));
      }
      canvas.restore();
    }
  }

  void _paintTop(Canvas canvas) {
    canvas.translate(0, -3);
    switch (top) {
      case 7: // a daisy tucked over one ear
        canvas.translate(21, -23);
        for (var i = 0; i < 6; i++) {
          canvas.rotate(pi / 3);
          canvas.drawOval(
            const Rect.fromLTRB(-5.3, -16, 5.3, 0),
            Paint()..color = const Color(0xFFFFF9EC),
          );
        }
        canvas.drawCircle(
          Offset.zero,
          6,
          Paint()..color = const Color(0xFFFFAB19),
        );
        canvas.drawCircle(
          const Offset(-1.6, -2),
          2,
          Paint()..color = const Color(0xFFFFED9C),
        );
      case 8: // a satin bow
        canvas.translate(-14, -29);
        canvas.rotate(-.24);
        final ribbon = Paint()..color = const Color(0xFFCC155D);
        for (final side in [-1.0, 1.0]) {
          canvas.save();
          canvas.scale(side, 1);
          canvas.drawPath(
            Path()
              ..moveTo(0, -3)
              ..cubicTo(19, -18, 21, -11, 18, 6)
              ..quadraticBezierTo(17, 15, 0, 3)
              ..close(),
            ribbon,
          );
          canvas.drawLine(
            const Offset(4, 0),
            const Offset(11, -3),
            _line(3)..color = const Color(0xFFFF659C),
          );
          canvas.restore();
        }
        canvas.drawCircle(
          Offset.zero,
          5.8,
          Paint()..color = const Color(0xFFFF78A0),
        );
      case 9: // headphones
        for (final side in [-1.0, 1.0]) {
          final at = Offset(side * 40, 9);
          canvas.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: at, width: 16, height: 28),
              const Radius.circular(7),
            ),
            _fill,
          );
          canvas.drawLine(
            at.translate(side * 3, -7),
            at.translate(side * 3, 6),
            _line(4)..color = const Color(0xFF88FFF0),
          );
        }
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
            const Offset(1, -40),
            6.5,
            Paint()..color = const Color(0xFFE8304F),
          )
          ..drawCircle(
            const Offset(-1, -42),
            2,
            Paint()..color = const Color(0xCCFFFFFF),
          );
      case 3: // a seedling
        canvas.drawPath(
          Path()
            ..moveTo(0, -18)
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
          ..moveTo(-19, -18)
          ..lineTo(0, -43)
          ..lineTo(19, -18)
          ..quadraticBezierTo(0, -14, -19, -18)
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
            const Offset(0, -43),
            4.5,
            Paint()..color = const Color(0xFFFFF3D6),
          );
    }
  }

  void _paintEyes(Canvas canvas) {
    void shiny(double x, {double y = 4}) {
      final at = Offset(x, y);
      canvas
        ..drawOval(Rect.fromCenter(center: at, width: 16, height: 20), _fill)
        ..drawOval(
          Rect.fromCenter(center: at.translate(0, 5), width: 10, height: 6),
          Paint()..color = _edge.withValues(alpha: .72),
        )
        ..drawCircle(at.translate(-2, -4), 3.65, Paint()..color = Colors.white)
        ..drawCircle(
          at.translate(2.3, 3.7),
          1.8,
          Paint()..color = Colors.white,
        );
    }

    void shut(double x, double bend) => canvas.drawPath(
      Path()
        ..moveTo(x - 7.5, 5)
        ..quadraticBezierTo(x, 5 + bend, x + 7.5, 5),
      _line(),
    );
    switch (eyes) {
      case 0:
        shiny(-15);
        shiny(15);
      case 1:
        shut(-15, -10);
        shut(15, -10);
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
        shiny(-15);
        shut(15, -9);
      case 4:
        shut(-15, 7);
        shut(15, 7);
      case 5: // only one
        canvas.drawCircle(
          const Offset(0, 3),
          13.5,
          Paint()..color = Colors.white,
        );
        shiny(0, y: 3);
      case 6: // starry eyes
        for (final x in [-15.0, 15.0]) {
          canvas.drawCircle(Offset(x, 4), 9.6, _fill);
          canvas.drawPath(
            Path()
              ..moveTo(x, -4)
              ..quadraticBezierTo(x + 1, 3, x + 7, 4)
              ..quadraticBezierTo(x + 1, 5, x, 12)
              ..quadraticBezierTo(x - 1, 5, x - 7, 4)
              ..quadraticBezierTo(x - 1, 3, x, -4),
            Paint()..color = const Color(0xFFFFF09D),
          );
        }
      case 7:
        for (final x in [-15.0, 15.0]) {
          canvas.save();
          canvas.translate(x, 4);
          canvas.drawPath(
            Orb.heart,
            _line(2.5)..color = const Color(0xFF990B49),
          );
          canvas.drawPath(Orb.heart, Paint()..color = const Color(0xFFFF3368));
          canvas.drawCircle(
            const Offset(-4, -3),
            2,
            Paint()..color = Colors.white,
          );
          canvas.restore();
        }
    }
  }

  // Keep five-digit IDs readable on older phones. The nose is its own
  // drawing layer, chosen deterministically without another digit.
  void _paintNose(Canvas canvas) {
    if (eyes == 5) return; // The single eye fills the bridge.
    canvas.save();
    canvas.translate(0, 11);
    switch ((head + 3 * coat + top) % 4) {
      case 0: // glossy button
        canvas
          ..drawOval(const Rect.fromLTRB(-4, -3, 4, 3), _fill)
          ..drawCircle(
            const Offset(-1.2, -1),
            1,
            Paint()..color = Colors.white,
          );
      case 1: // cat
        canvas.drawPath(
          Path()
            ..moveTo(-4, -1)
            ..quadraticBezierTo(0, -3.5, 4, -1)
            ..quadraticBezierTo(0, 7, -4, -1),
          Paint()..color = const Color(0xff8c214d),
        );
      case 2: // beak
        final beak = Path()
          ..moveTo(-4.5, 0)
          ..quadraticBezierTo(0, -5, 4.5, 0)
          ..lineTo(0, 4)
          ..close();
        canvas
          ..drawPath(beak, Paint()..color = const Color(0xffffbd34))
          ..drawPath(beak, _line(1.3)..color = const Color(0xff813310));
      case 3: // snout
        canvas.drawOval(
          const Rect.fromLTRB(-5.5, -3.5, 5.5, 3.5),
          Paint()..color = const Color(0xffffadc5),
        );
        for (final x in [-2.0, 2.0]) {
          canvas.drawCircle(Offset(x, 0), 1.2, _fill);
        }
    }
    canvas.restore();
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
      case 6: // tongue out
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(-6, 24, 6, 36),
            const Radius.circular(6),
          ),
          Paint()..color = const Color(0xFFE62E6C),
        );
        canvas.drawPath(smile, _line(3.4));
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
