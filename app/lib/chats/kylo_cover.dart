import 'dart:math';

import 'package:flutter/material.dart';

import '../widgets/nudge_orb.dart';

/// The same friends keep the same illustration across visits and restarts.
/// Only the contact ID determines the cast, poses and background.
class KyloCover extends CustomPainter {
  final String friendId;
  final bool night;
  const KyloCover(this.friendId, {required this.night});

  @override
  void paint(Canvas canvas, Size size) {
    final seed = friendId.codeUnits.fold<int>(
      17,
      (h, c) => (h * 31 + c) & 0x7fffffff,
    );
    final rng = Random(seed);
    final cast = Orb.cast.toList()..shuffle(rng);
    final moods = [
      OrbMood.happy,
      OrbMood.wink,
      OrbMood.laugh,
      OrbMood.surprised,
    ]..shuffle(rng);
    final colors = const [
      [Color(0xff402057), Color(0xff853890), Color(0xffec8e88)],
      [Color(0xff271c50), Color(0xff48459e), Color(0xff51cad6)],
      [Color(0xff271d46), Color(0xff6135a8), Color(0xffcd80ae)],
      [Color(0xff1a1e48), Color(0xff374b95), Color(0xff42babe)],
    ][rng.nextInt(4)];
    final area = Offset.zero & size;
    canvas.save();
    canvas.clipRect(area);
    canvas.drawRect(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors
              .map(
                (c) => Color.lerp(c, const Color(0xff130d42), night ? .54 : 0)!,
              )
              .toList(),
        ).createShader(area),
    );
    final unit = min(size.width / 400, size.height / 200);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(unit);
    final wide = size.width / (2 * unit);
    final thin = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0x47ffffff);
    canvas.save();
    canvas.rotate(-.17);
    for (final r in [81.0, 101.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: wide * 2.4, height: r * 2),
        thin,
      );
    }
    canvas.restore();
    final light = Paint()..color = const Color(0xaaffffff);
    for (var i = 0; i < 25; i++) {
      final x = (rng.nextDouble() * 2 - 1) * wide;
      final y = rng.nextDouble() * 200 - 100;
      canvas.drawCircle(Offset(x, y), .6 + rng.nextDouble() * 1.5, light);
    }
    void star(double x, double y, double d) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(.2);
      final path = Path()
        ..moveTo(0, -d)
        ..quadraticBezierTo(0, 0, d, 0)
        ..quadraticBezierTo(0, 0, 0, d)
        ..quadraticBezierTo(0, 0, -d, 0)
        ..quadraticBezierTo(0, 0, 0, -d);
      canvas.drawPath(path, light);
      canvas.restore();
    }

    star(-90, -62, 9);
    star(93, 18, 6);
    star(171, -64, 12);
    star(-180, 31, 7);
    void friend(int i, double x, double y, double d) {
      canvas.save();
      canvas.translate(x, y + rng.nextDouble() * 10 - 5);
      canvas.rotate((rng.nextDouble() - .5) * .55);
      canvas.drawShadow(
        Orb.body.transform(
          Matrix4.diagonal3Values(d / 100, d / 100, 1).storage,
        ),
        const Color(0x990d063f),
        6,
        false,
      );
      cast[i].paint(canvas, d, mood: moods[i], gaze: x < 0 ? 1 : -1);
      canvas.restore();
    }

    friend(0, -125, 7, 83);
    friend(1, 125, -22, 69);
    friend(2, -168, 66, 103);
    friend(3, 159, 66, 110);
    // A small typing bubble between the pair, clear of the profile photo.
    canvas.translate(8, -37);
    canvas.rotate(-.09);
    final bubble = Paint()..color = Colors.white;
    canvas.drawPath(
      Path()
        ..moveTo(-19, 9)
        ..lineTo(-23, 21)
        ..lineTo(-5, 12)
        ..close(),
      bubble,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-30, -16, 60, 32),
        const Radius.circular(16),
      ),
      bubble,
    );
    for (var i = 0; i < 3; i++) {
      canvas.drawCircle(
        Offset((i - 1) * 12.0, i == 1 ? -2 : 1),
        3.8,
        Paint()..color = colors[1],
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(KyloCover old) =>
      old.friendId != friendId || old.night != night;
}

/// Four friends talking, for the sticker shop.
class KyloFriends extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(min(size.width / 200, size.height / 161));
    void friend(Orb orb, OrbMood mood, double x, double y, double tilt) {
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(tilt);
      canvas.drawShadow(
        Orb.body.transform(Matrix4.diagonal3Values(.76, .76, 1).storage),
        const Color(0xCC12063A),
        5,
        false,
      );
      orb.paint(canvas, 76, mood: mood, gaze: x < 0 ? 1 : -1);
      canvas.restore();
    }

    friend(Orb.blue, OrbMood.surprised, -34, -28, -.12);
    friend(Orb.sunset, OrbMood.happy, 36, -30, .12);
    friend(Orb.aqua, OrbMood.love, -44, 34, -.05);
    friend(Orb.mint, OrbMood.laugh, 32, 37, .07);
    canvas.translate(74, -62);
    canvas.drawPath(
      Path()
        ..addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTRB(-20, -13, 20, 13),
            const Radius.circular(13),
          ),
        )
        ..moveTo(-13, 6)
        ..lineTo(-16, 20)
        ..lineTo(-2, 11)
        ..close(),
      Paint()..color = Colors.white,
    );
    canvas.scale(.95);
    canvas.drawPath(Orb.heart, Paint()..color = const Color(0xFFFF2F66));
  }

  @override
  bool shouldRepaint(KyloFriends old) => false;
}
