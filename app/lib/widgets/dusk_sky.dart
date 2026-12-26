import 'dart:math';

import 'package:flutter/material.dart';

/// A wide night sky. Keep the small planet in the gap between title and actions.
class DuskSky extends CustomPainter {
  final bool night;
  final bool planet;
  final double reveal;
  const DuskSky({this.night = false, this.planet = true, this.reveal = 1});
  static const launch = Color(0xff211d45);
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final bounds = Offset.zero & size;
    final w = size.width, h = size.height;
    canvas.save();
    canvas.clipRect(bounds);
    canvas.drawRect(
      bounds,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            for (final c in const [
              Color(0xff37173f),
              Color(0xff37235f),
              Color(0xff1b2451),
              Color(0xff0e2442),
            ])
              Color.lerp(launch, c, reveal)!,
          ],
        ).createShader(bounds),
    );
    void glow(double x, double y, double r, Color color) {
      canvas.drawRect(
        bounds,
        Paint()
          ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: Offset(x, y), radius: r)),
      );
    }

    glow(w * .43, -20, w * .42, const Color(0x967f4ccb));
    glow(w * .92, 118, w * .45, const Color(0x963056a6));
    glow(w * .04, 95, w * .43, const Color(0x99bc456c));
    if (h > 300) {
      glow(w * .85, h * .65, w * .9, const Color(0x824a42c0));
      glow(w * .05, h * .78, w * .78, const Color(0x778c378d));
    }

    // Translucent ribbons catch pink light at one end and blue at the other.
    void ribbon(double y, double slope, List<Color> colors) {
      final p = Path()
        ..moveTo(-10, y + 28 * slope)
        ..cubicTo(
          .34 * w,
          y - 100 * slope,
          .59 * w,
          y + 96 * slope,
          w + 10,
          y - 44 * slope,
        );
      canvas.drawPath(
        p,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..color = const Color(0x23ffffff),
      );
      p
        ..lineTo(w + 10, y + 235)
        ..lineTo(-10, y + 235)
        ..close();
      canvas.drawPath(
        p,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
          ).createShader(Rect.fromLTWH(0, y - 32, w, 138)),
      );
    }

    ribbon(52, 1, const [Color(0x669686ef), Color(0x002d2786)]);
    ribbon(70, -1, const [Color(0x557cb5ff), Color(0x00141357)]);
    ribbon(103, 1.15, const [Color(0x779253ad), Color(0x00271f5f)]);
    final rng = Random(48);
    final star = Paint();
    for (var i = 0; i < min(160, (w * h / 820).ceil()); i++) {
      final center = Offset(rng.nextDouble() * w, rng.nextDouble() * h);
      final r = .4 + rng.nextDouble() * .8;
      star.color = Colors.white.withValues(alpha: .18 + rng.nextDouble() * .5);
      canvas.drawCircle(center, r, star);
      if (i % 11 == 0) {
        canvas.drawOval(
          Rect.fromCenter(center: center, width: r * 7, height: r * .9),
          star,
        );
        canvas.drawOval(
          Rect.fromCenter(center: center, width: r * .9, height: r * 8),
          star,
        );
      }
    }
    if (planet && w >= 360) {
      canvas.save();
      canvas.translate(w * .586, 42);
      canvas.rotate(-.34);
      final ring = Rect.fromCenter(center: Offset.zero, width: 56, height: 12);
      final stroke = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = const Color(0xaaffdac7);
      canvas.drawArc(ring, pi, pi, false, stroke);
      final planetBounds = Rect.fromCircle(center: Offset.zero, radius: 16);
      canvas.drawOval(
        planetBounds,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(-.52, -.86),
            radius: .98,
            colors: [
              Color(0xffffe9ac),
              Color(0xffffa986),
              Color(0xffcb679c),
              Color(0xff663d9a),
              Color(0xff3c3178),
            ],
            stops: [0, .23, .54, .86, 1],
          ).createShader(planetBounds),
      );
      canvas.drawArc(ring, 0, pi, false, stroke);
      canvas.restore();
    }
    if (night) {
      canvas.drawRect(bounds, Paint()..color = const Color(0x4d09091b));
    }
    if (reveal < 1) {
      canvas.drawRect(
        bounds,
        Paint()..color = launch.withValues(alpha: 1 - reveal),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(DuskSky old) =>
      night != old.night || planet != old.planet || reveal != old.reveal;
}
