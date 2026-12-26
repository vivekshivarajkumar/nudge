import 'package:flutter/widgets.dart';

enum OrbMood { surprised, happy, wink, laugh, sad, sleepy }

/// The same characters appear on Welcome, as profile pictures and on the chat list.
enum Orb {
  aqua(0xFFBCFFF8, 0xFF20F5FC, 0xFF03A8FF),
  blue(0xFF2BF6FF, 0xFF058CFF, 0xFF4830F8),
  sunset(0xFFFFEC56, 0xFFFF41AB, 0xFFCB26FF),
  mint(0xFF97FF73, 0xFF00F0AB, 0xFF00CEE6);

  final int light, mid, edge;
  const Orb(this.light, this.mid, this.edge);

  /// Centred on the origin, in a 100-unit coordinate system.
  void paint(
    Canvas canvas,
    double diameter, {
    OrbMood mood = OrbMood.surprised,
    double blink = 0,
    double gaze = -1,
  }) {
    canvas.save();
    canvas.scale(diameter / 100);
    const bounds = Rect.fromLTWH(-50, -50, 100, 100);
    final gradient = RadialGradient(
      center: this == sunset || this == mint
          ? const Alignment(.76, .55)
          : const Alignment(-.75, -.6),
      radius: 1.02,
      colors: [Color(light), Color(mid), Color(edge)],
      stops: const [0, .53, 1],
    );
    canvas.drawCircle(
      Offset.zero,
      50,
      Paint()..shader = gradient.createShader(bounds),
    );
    canvas.drawCircle(
      Offset.zero,
      49.3,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = const Color(0x54FFFFFF),
    );
    final ink = Paint()..color = const Color(0xFF0C0A1B);
    final white = Paint()..color = const Color(0xFFFFFFFF);
    final line = Paint()
      ..color = ink.color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3.5;
    canvas.translate(gaze * 2, -2);
    final blush = Paint()..color = const Color(0xA6FF5689);
    switch (mood) {
      case OrbMood.surprised:
        canvas.drawCircle(const Offset(0, 11), 6, line);
      case OrbMood.happy || OrbMood.wink:
        canvas.drawPath(
          Path()
            ..moveTo(-10, 10)
            ..quadraticBezierTo(0, 23, 10, 10),
          line,
        );
        for (final x in [-23.0, 23.0]) {
          canvas.drawOval(
            Rect.fromCenter(center: Offset(x, 8), width: 10, height: 5),
            blush,
          );
        }
      case OrbMood.laugh:
        canvas.drawPath(
          Path()
            ..moveTo(-13, 8)
            ..lineTo(13, 8)
            ..cubicTo(11, 29, -11, 29, -13, 8),
          ink,
        );
        canvas.drawOval(
          const Rect.fromLTWH(-7, 15, 14, 6),
          Paint()..color = const Color(0xFFFF7299),
        );
      case OrbMood.sad:
        canvas.drawPath(
          Path()
            ..moveTo(-8, 17)
            ..quadraticBezierTo(0, 7, 8, 17),
          line,
        );
        canvas.drawPath(
          Path()
            ..moveTo(22, 3)
            ..cubicTo(8, 21, 34, 21, 22, 3),
          white,
        );
      case OrbMood.sleepy:
        canvas.drawOval(const Rect.fromLTWH(-4, 8, 8, 10), ink);
    }
    for (final dx in [-11.5, 11.5]) {
      if (mood == OrbMood.sleepy) {
        canvas.drawPath(
          Path()
            ..moveTo(dx - 8, -6)
            ..quadraticBezierTo(dx, 2, dx + 8, -6),
          line,
        );
      } else if (blink > .7 ||
          mood == OrbMood.laugh ||
          (mood == OrbMood.wink && dx > 0)) {
        canvas.drawPath(
          Path()
            ..moveTo(dx - 8, -2)
            ..quadraticBezierTo(dx, -12, dx + 8, -2),
          line,
        );
      } else {
        canvas.save();
        canvas.translate(dx, -3);
        canvas.scale(1, 1 - blink);
        canvas.drawCircle(Offset.zero, 11.7, ink);
        canvas.drawCircle(Offset.zero, 8.8, white);
        canvas.drawCircle(
          Offset(2.4 * gaze, mood == OrbMood.sad ? 2 : -2.8),
          7.1,
          ink,
        );
        canvas.restore();
      }
    }
    canvas.restore();
  }
}

class NudgeOrb extends StatelessWidget {
  final double size, blink, gaze;
  final Orb orb;
  final OrbMood mood;
  const NudgeOrb({
    super.key,
    required this.size,
    this.orb = Orb.aqua,
    this.mood = OrbMood.surprised,
    this.blink = 0,
    this.gaze = -1,
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _OrbPainter(orb, mood, blink, gaze),
  );
}

class _OrbPainter extends CustomPainter {
  final Orb orb;
  final OrbMood mood;
  final double blink, gaze;
  const _OrbPainter(this.orb, this.mood, this.blink, this.gaze);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    orb.paint(canvas, size.shortestSide, mood: mood, blink: blink, gaze: gaze);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OrbPainter old) =>
      old.orb != orb ||
      old.mood != mood ||
      old.blink != blink ||
      old.gaze != gaze;
}
