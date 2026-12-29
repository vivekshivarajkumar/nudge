import 'package:flutter/widgets.dart';

enum OrbMood { calm, surprised, happy, wink, laugh, love, sad, angry, sleepy }

/// The same characters appear on Welcome, as profile pictures and on the chat list.
enum Orb {
  aqua(0xFFBCFFF8, 0xFF20F5FC, 0xFF03A8FF),
  blue(0xFF2BF6FF, 0xFF058CFF, 0xFF4830F8),
  sunset(0xFFFFEC56, 0xFFFF41AB, 0xFFCB26FF),
  mint(0xFF97FF73, 0xFF00F0AB, 0xFF00CEE6),

  /// Only for people. [aqua] and [blue] are Nudge itself.
  grape(0xFFEBD0FF, 0xFFA56BFF, 0xFF6B25DE),

  /// Only for reactions, never dealt out as somebody's picture.
  rose(0xFFFFC2D6, 0xFFFF6FA3, 0xFFF0357F),
  ember(0xFFFFC58A, 0xFFFF6A3D, 0xFFE5203B),

  /// Only for the Hey Bangaram stickers.
  gold(0xFFFFF6B0, 0xFFFFC933, 0xFFF08A00);

  static const cast = [aqua, blue, sunset, mint];

  final int light, mid, edge;
  const Orb(this.light, this.mid, this.edge);

  /// Two soft ears on a round body, like the top of a heart.
  static final body = () {
    Path half(double s) => Path()
      ..moveTo(0, -38)
      ..cubicTo(7 * s, -38, 11 * s, -48, 25 * s, -47)
      ..cubicTo(41 * s, -45, 49 * s, -21, 48 * s, 4)
      ..cubicTo(47 * s, 32, 27 * s, 48, 0, 48)
      ..close();
    return Path.combine(PathOperation.union, half(1), half(-1));
  }();

  static final heart = Path()
    ..moveTo(0, 9)
    ..cubicTo(-15, -1, -10, -12, 0, -5)
    ..cubicTo(10, -12, 15, -1, 0, 9)
    ..close();

  /// Centred on the origin, in a 100-unit coordinate system. Only shapes and
  /// gradients, no blur or bitmaps, so it is sharp at every size.
  void paint(
    Canvas canvas,
    double diameter, {
    OrbMood mood = OrbMood.calm,
    double blink = 0,
    double gaze = -1,
  }) {
    canvas.save();
    canvas.scale(diameter / 100);
    paintShell(canvas, body, light, mid, edge);
    canvas.translate(gaze * 2.5, 4);
    canvas.scale(1.2);
    _paintCheeks(canvas);
    _paintMouth(canvas, mood);
    for (final side in [-1.0, 1.0]) {
      _paintEye(canvas, mood, side, blink, gaze);
    }
    canvas.restore();
  }

  /// Shared lighting for Bubble and the invite creatures. The silhouette
  /// fits a 100-unit square centred on the origin.
  static void paintShell(
    Canvas canvas,
    Path shape,
    int light,
    int mid,
    int edge,
  ) {
    const box = Rect.fromLTRB(-50, -50, 50, 50);
    Paint glow(
      Alignment at,
      double radius,
      List<Color> colors, [
      List<double>? stops,
    ]) => Paint()
      ..shader = RadialGradient(
        center: at,
        radius: radius,
        colors: colors,
        stops: stops,
      ).createShader(box);
    final deep = Color.lerp(Color(edge), const Color(0xFF1B0B57), .28)!;
    canvas.save();
    canvas.clipPath(shape);
    canvas.drawRect(
      box,
      glow(
        const Alignment(-.45, -.6),
        1.12,
        [Color(light), Color(mid), Color(edge), deep],
        const [0, .42, .84, 1],
      ),
    );
    // Light bounced back from below, then the sky on top.
    canvas.drawRect(
      box,
      glow(const Alignment(.5, .95), .62, [
        Color(light).withValues(alpha: .62),
        Color(light).withValues(alpha: 0),
      ]),
    );
    canvas.drawPath(
      Path()
        ..moveTo(-41, -14)
        ..cubicTo(-40, -34, -29, -45, -17, -43)
        ..cubicTo(-9, -42, -12, -36, -19, -33)
        ..cubicTo(-29, -29, -34, -22, -36, -13)
        ..cubicTo(-37, -9, -41, -9, -41, -14),
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xE6FFFFFF), Color(0x40FFFFFF)],
        ).createShader(const Rect.fromLTRB(-41, -44, -9, -9)),
    );
    canvas.drawOval(
      const Rect.fromLTWH(20, -42, 11, 5.5),
      Paint()..color = const Color(0x8CFFFFFF),
    );
    canvas.drawPath(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [const Color(0x99FFFFFF), deep.withValues(alpha: .5)],
        ).createShader(box),
    );
    canvas.restore();
  }

  void _paintCheeks(Canvas canvas) {
    final blush = Paint()..color = const Color(0xD9FF86B0);
    for (final x in [-26.5, 26.5]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 10), width: 10.5, height: 6),
        blush,
      );
    }
  }

  static const _ink = Color(0xFF1A1033);
  static Paint get _fill => Paint()..color = _ink;
  static Paint _line([double width = 3.6]) => Paint()
    ..color = _ink
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = width;

  void _paintMouth(Canvas canvas, OrbMood mood) {
    void curve(double w, double y, double bend) => canvas.drawPath(
      Path()
        ..moveTo(-w, y)
        ..quadraticBezierTo(0, y + bend, w, y),
      _line(3.4),
    );
    // Open, with a tongue that stays inside.
    void open(Path mouth, Rect tongue) {
      canvas.drawPath(mouth, _fill);
      canvas.save();
      canvas.clipPath(mouth);
      canvas.drawOval(tongue, Paint()..color = const Color(0xFFFF6F91));
      canvas.restore();
    }

    Path grin(double w, double top, double depth) => Path()
      ..moveTo(-w, top)
      ..quadraticBezierTo(0, top + 2.5, w, top)
      ..cubicTo(w, top + depth, -w, top + depth, -w, top)
      ..close();
    switch (mood) {
      case OrbMood.calm:
        curve(6.5, 9, 9);
      case OrbMood.wink:
        curve(8, 9, 11);
      case OrbMood.surprised:
        open(
          Path()..addOval(const Rect.fromLTWH(-5.5, 7, 11, 14)),
          const Rect.fromLTWH(-5, 15, 10, 9),
        );
      case OrbMood.happy || OrbMood.love:
        open(grin(8.5, 8, 16), const Rect.fromLTWH(-6, 14, 12, 10));
      case OrbMood.laugh:
        open(grin(13.5, 6, 26), const Rect.fromLTWH(-9, 16, 18, 14));
      case OrbMood.sad:
        curve(6.5, 15, -9);
      case OrbMood.angry:
        curve(7.5, 15, -8);
      case OrbMood.sleepy:
        open(
          Path()..addOval(const Rect.fromLTWH(-4, 9, 8, 8)),
          const Rect.fromLTWH(-4, 14, 8, 6),
        );
    }
  }

  void _paintEye(
    Canvas canvas,
    OrbMood mood,
    double side,
    double blink,
    double gaze,
  ) {
    canvas.save();
    canvas.translate(side * 16, -6);
    final shut = Path()..moveTo(-7.5, 2);
    if (mood == OrbMood.love) {
      canvas.scale(1.18 * (1 - blink * .5));
      canvas.drawPath(heart, Paint()..color = const Color(0xFFFF2F66));
      canvas.drawOval(
        const Rect.fromLTWH(-7, -5.5, 4.5, 3.6),
        Paint()..color = const Color(0xE6FFFFFF),
      );
    } else if (mood == OrbMood.sleepy) {
      canvas.drawPath(shut..quadraticBezierTo(0, 9, 7.5, 2), _line());
    } else if (blink > .7 ||
        mood == OrbMood.laugh ||
        (mood == OrbMood.wink && side > 0)) {
      canvas.drawPath(shut..quadraticBezierTo(0, -10, 7.5, 2), _line());
    } else {
      canvas.scale(1, 1 - blink);
      final big = mood == OrbMood.surprised ? 1.1 : 1.0;
      canvas.scale(big);
      const eye = Rect.fromLTRB(-7.6, -9.6, 7.6, 9.6);
      canvas.drawOval(eye, _fill);
      // A little of the body's own color low in the eye.
      canvas.save();
      canvas.clipPath(Path()..addOval(eye.deflate(1.3)));
      canvas.drawOval(
        const Rect.fromLTWH(-6.5, 2.4, 13, 9),
        Paint()..color = Color(edge).withValues(alpha: .75),
      );
      canvas.restore();
      final white = Paint()..color = const Color(0xFFFFFFFF);
      canvas.drawCircle(Offset(1.9 * gaze, -4), 3.5, white);
      canvas.drawCircle(Offset(-2.2 * gaze, 3.6), 1.6, white);
    }
    canvas.restore();
    if (mood == OrbMood.angry || mood == OrbMood.sad) {
      final tilt = mood == OrbMood.angry ? 4.0 : -3.5;
      canvas.drawLine(
        Offset(side * 23, -20 - tilt / 2),
        Offset(side * 9.5, -20 + tilt),
        _line(mood == OrbMood.angry ? 4 : 3.2),
      );
    }
    if (mood == OrbMood.sad && side > 0) {
      canvas.drawPath(
        Path()
          ..moveTo(23, 2)
          ..cubicTo(13, 17, 33, 17, 23, 2),
        Paint()..color = const Color(0xFFE9FBFF),
      );
    }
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
    this.mood = OrbMood.calm,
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
