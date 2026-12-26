import 'dart:math';

import 'package:flutter/material.dart';

/// A lake at dawn or twilight. All coordinates use a 400 x 200 canvas.
class ProfileLandscape extends CustomPainter {
  final bool night;
  const ProfileLandscape(this.night);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // On wide screens keep the moon round and crop the lower shoreline.
    final scale = max(size.width / 400, size.height / 200);
    canvas.translate(
      (size.width - 400 * scale) / 2,
      min(0.0, (size.height - 200 * scale) * .28),
    );
    canvas.scale(scale);
    final rng = Random(197);
    final brush = Paint();
    Color tone(int day, int evening) => Color(night ? evening : day);
    void wash(Rect area, List<Color> colors) {
      canvas.drawRect(
        area,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: colors,
          ).createShader(area),
      );
    }

    void glow(Offset at, double r, Color color) {
      canvas.drawCircle(
        at,
        r,
        Paint()
          ..shader = RadialGradient(colors: [color, color.withValues(alpha: 0)])
              .createShader(Rect.fromCircle(center: at, radius: r)),
      );
    }

    void shape(List<double> xy, Color color) {
      canvas.drawPath(
        Path()..addPolygon([
          for (var i = 0; i < xy.length; i += 2) Offset(xy[i], xy[i + 1]),
        ], true),
        brush..color = color,
      );
    }

    void line(
      double x,
      double y,
      double dx,
      double dy,
      double width,
      Color color,
    ) {
      canvas.drawLine(
        Offset(x, y),
        Offset(x + dx, y + dy),
        brush
          ..color = color
          ..strokeWidth = width
          ..strokeCap = StrokeCap.round,
      );
    }

    wash(
      const Rect.fromLTWH(0, 0, 400, 135),
      night
          ? const [
              Color(0xff071b48),
              Color(0xff2d48a2),
              Color(0xff997ad6),
              Color(0xffffab9b),
            ]
          : const [
              Color(0xff3899d3),
              Color(0xff87d7eb),
              Color(0xffffdeb0),
              Color(0xffffad73),
            ],
    );
    const orb = Offset(287, 57);
    const ivory = Color(0xfffff5cc);
    glow(orb, 86, tone(0xccffcd72, 0x5286caff));
    glow(orb, 36, tone(0x99fffde4, 0x4dfcffff));
    final moon = Path()
      ..addOval(Rect.fromCircle(center: orb, radius: night ? 15 : 19));
    canvas.drawPath(
      night
          ? Path.combine(
              PathOperation.difference,
              moon,
              Path()..addOval(
                Rect.fromCircle(center: orb.translate(-6, -6), radius: 14),
              ),
            )
          : moon,
      brush..color = ivory,
    );
    if (night) {
      for (var i = 0; i < 90; i++) {
        final x = rng.nextDouble() * 400, y = rng.nextDouble() * 84;
        if ((Offset(x, y) - orb).distance < 22) continue;
        final r = .25 + rng.nextDouble() * .65;
        canvas.drawCircle(
          Offset(x, y),
          r,
          brush..color = Colors.white.withValues(alpha: r),
        );
        if (i % 14 == 0) {
          line(x - 1.6, y, 3.2, 0, .65, ivory);
          line(x, y - 2.4, 0, 4.8, .65, ivory);
        }
      }
      const trail = Rect.fromLTRB(115, 17, 170, 44);
      canvas.drawLine(
        trail.bottomLeft,
        trail.topRight,
        Paint()
          ..strokeWidth = 1.1
          ..shader = const LinearGradient(
            colors: [Colors.white, Colors.transparent],
          ).createShader(trail),
      );
      canvas.drawCircle(trail.bottomLeft, 1.2, brush..color = ivory);
    } else {
      for (final (x, y, s) in [
        (127.0, 53.0, 5.0),
        (144.0, 45.0, 3.2),
        (154.0, 61.0, 3.8),
      ]) {
        canvas.drawPath(
          Path()
            ..moveTo(x - s, y - 2)
            ..quadraticBezierTo(x - 1, y - 2, x, y + 1)
            ..quadraticBezierTo(x + 2, y - 2, x + s, y - 1),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.3
            ..color = const Color(0xff245576),
        );
      }
    }
    for (var i = 0; i < 22; i++) {
      final x = rng.nextDouble() * 400, y = 64 + rng.nextDouble() * 37;
      final length = 10 + rng.nextDouble() * 55;
      shape([
        x,
        y,
        x + length * .55,
        y - rng.nextDouble() * 3,
        x + length,
        y - .5,
        x + length * .3,
        y + 1,
      ], tone(0x62fff7d6, 0x35ffc8e0));
    }
    // Successive mountain ridges recede into the haze.
    for (var layer = 0; layer < 3; layer++) {
      final ridge = Path()..moveTo(0, 136);
      for (var i = 0; i <= 200; i++) {
        final x = 2.0 * i;
        final y =
            91 +
            layer * 13 +
            sin(x * .037 + layer * 2) * 9 +
            sin(x * .095 + layer) * 3 +
            sin(x * .014 - 1) * 11 +
            rng.nextDouble() * 2;
        ridge.lineTo(x, min(y, 132.0));
      }
      ridge.lineTo(400, 136);
      canvas.drawPath(
        ridge,
        brush
          ..color = [
            tone(0xff8eb6be, 0xff7568b5),
            tone(0xff5094a5, 0xff384c97),
            tone(0xff26657c, 0xff172f6d),
          ][layer],
      );
    }
    wash(const Rect.fromLTRB(0, 132, 400, 200), [
      tone(0xffffd8a5, 0xffeaa2b8),
      tone(0xff6ac5d6, 0xff525cac),
      tone(0xff2686ad, 0xff102958),
    ]);
    for (var i = 0; i < 140; i++) {
      final y = 133 + rng.nextDouble() * 65;
      final shine = i.isEven;
      final x = shine
          ? orb.dx + (rng.nextDouble() - .5) * (y - 106)
          : rng.nextDouble() * 400;
      line(
        x,
        y,
        rng.nextDouble() * 13 + 2,
        0,
        rng.nextDouble() + .3,
        shine ? const Color(0x8cfff4ce) : const Color(0x42c0f9ff),
      );
    }
    void pine(double x, double y, double h, Color color) {
      line(x, y, 0, -h, h * .036, color);
      for (var i = 0; i < 6; i++) {
        final top = y - h + i * h * .12, w = h * (.06 + .025 * i);
        shape([
          x,
          top,
          x - w,
          top + h * .29,
          x,
          top + h * .25,
          x + w,
          top + h * .29,
        ], color);
      }
    }

    for (final right in [false, true]) {
      canvas.save();
      if (right) {
        canvas.translate(400, 0);
        canvas.scale(-1, 1);
      }
      final land = tone(0xff14485c, 0xff101f4c);
      final near = tone(0xff093746, 0xff08152e);
      if (right) canvas.scale(.77, 1);
      shape([0, 104, 62, 127, 121, 139, 151, 147, 0, 149], land);
      for (var i = 0; i < 62; i++) {
        final x = rng.nextDouble() * 132;
        pine(x, 114 + x * .25, 4 + rng.nextDouble() * (132 - x) * .26, land);
      }
      shape([0, 135, 60, 154, 92, 166, 145, 182, 198, 200, 0, 200], near);
      for (var i = 0; i < 25; i++) {
        final x = rng.nextDouble() * 101;
        pine(x, 146 + x * .33, 8 + rng.nextDouble() * (102 - x) * .38, near);
      }
      for (var i = 0; i < 60; i++) {
        final x = rng.nextDouble() * 144;
        pine(x, 140 + x * .32, 4 + rng.nextDouble() * (144 - x) * .18, near);
      }
      pine(9, 161, right ? 90 : 74, near);
      pine(34, 175, right ? 60 : 80, near);
      // Small lights along the lakeside path.
      if (night) {
        for (var i = 0; i < 15; i++) {
          final x = 24 + rng.nextDouble() * 111;
          final y = 145 + x * .34 + rng.nextDouble() * 16;
          glow(Offset(x, y), 4, const Color(0x55ffd684));
          canvas.drawCircle(
            Offset(x, y),
            rng.nextDouble() * .65 + .3,
            brush..color = ivory,
          );
        }
      }
      canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ProfileLandscape old) => night != old.night;
}
