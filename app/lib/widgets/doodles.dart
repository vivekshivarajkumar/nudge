import 'dart:math';

import 'package:flutter/material.dart';

/// Line-drawn chat wallpaper: hearts, stars, bells, bubbles and squiggles.
class DoodlePainter extends CustomPainter {
  final Color color;
  const DoodlePainter(this.color);

  static const _step = 46.0;
  static final _shapes = [_heart(), _star(), _bell(), _bubble(), _squiggle()];

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final r = Random(11);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    var i = 0;
    for (var y = _step / 2; y < size.height + _step; y += _step) {
      final row = y ~/ _step;
      for (
        var x = row.isEven ? 0.0 : _step / 2;
        x < size.width + _step;
        x += _step
      ) {
        canvas.save();
        canvas.translate(
          x + r.nextDouble() * 10 - 5,
          y + r.nextDouble() * 10 - 5,
        );
        canvas.rotate(r.nextDouble() * .9 - .45);
        canvas.drawPath(_shapes[(i++ * 3 + row) % _shapes.length], line);
        canvas.restore();
      }
    }
  }

  static Path _heart() => Path()
    ..moveTo(0, 9)
    ..cubicTo(-17, -3, -7, -13, 0, -4)
    ..cubicTo(7, -13, 17, -3, 0, 9);

  static Path _star() => Path()
    ..addPolygon([
      for (var i = 0; i < 10; i++)
        Offset.fromDirection(-pi / 2 + i * pi / 5, i.isEven ? 10 : 4.6),
    ], true);

  static Path _bell() => Path()
    ..moveTo(-10, 6)
    ..quadraticBezierTo(-6, 3, -6, -3)
    ..cubicTo(-6, -12, 6, -12, 6, -3)
    ..quadraticBezierTo(6, 3, 10, 6)
    ..close()
    ..moveTo(-3, 9)
    ..quadraticBezierTo(0, 12, 3, 9);

  static Path _bubble() => Path()
    ..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-10, -8, 20, 14),
        const Radius.circular(5),
      ),
    )
    ..moveTo(-5, 6)
    ..lineTo(-6, 11)
    ..lineTo(0, 6);

  static Path _squiggle() => Path()
    ..moveTo(-10, 0)
    ..quadraticBezierTo(-6, -8, -2, 0)
    ..quadraticBezierTo(2, 8, 6, 0)
    ..quadraticBezierTo(8, -4, 10, -2);

  @override
  bool shouldRepaint(DoodlePainter old) => old.color != color;
}
