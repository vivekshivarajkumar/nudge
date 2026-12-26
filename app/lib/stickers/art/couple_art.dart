import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../sticker_data.dart';

// An original chibi couple. Every sticker is a scene function drawn three
// times through [CpPen]: once as a soft shadow, once as the white die-cut edge
// and once in colour, so the edge always follows the whole silhouette.

// ---------------------------------------------------------------- palette

const cpSkinLine = Color(0xFF7A3B22);
const _hair = Color(0xFF43263A);
const cpHairLine = Color(0xFF24101F);
const _hairShine = Color(0xFF7D4D68);
const _boyHair = Color(0xFF54301F);
const _boyHairLine = Color(0xFF2C140D);
const _boyHairShine = Color(0xFF97603F);
const _teal = Color(0xFF1FB0A2);
const _tealLine = Color(0xFF0C635C);
const cpPink = Color(0xFFF5548C);
const cpPinkLine = Color(0xFF9C1D4F);
const cpGold = Color(0xFFFFBE3D);
const cpGoldLine = Color(0xFFA86410);
const _red = Color(0xFFF23B5C);
const cpRedLine = Color(0xFFA01235);
const cpCream = Color(0xFFFFF6E3);
const cpCreamLine = Color(0xFFA98A6B);

Paint cpFill(Color c) => Paint()..color = c;

Paint cpStroke(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

Paint cpDown(double y0, double y1, Color a, Color b) =>
    Paint()..shader = ui.Gradient.linear(Offset(0, y0), Offset(0, y1), [a, b]);

Paint cpGlow(Offset o, double r, List<Color> colors, [List<double>? stops]) =>
    Paint()..shader = ui.Gradient.radial(o, r, colors, stops);

// -------------------------------------------------------------------- pen

const _tau = 2 * pi;
double cpWave(double t, [int k = 1, double phase = 0]) =>
    sin(_tau * (k * t + phase));

/// 1 at t = 0, easing to 0 at t = .5 and back.
double cpEase(double t, [int k = 1]) => .5 + .5 * cos(_tau * k * t);

/// 0 normally, 1 while the eyes are shut around [at].
double cpBlink(double t, [double at = .55]) =>
    (1 - ((t - at).abs() / .055)).clamp(0.0, 1.0);

class CpPen {
  final Canvas c;

  /// Set on the shadow and die-cut passes, when only silhouettes are drawn.
  final Color? edge;
  CpPen(this.c, [this.edge]);

  bool get ink => edge == null;

  void shape(Path path, Paint fill, {Color? line, double w = 1.3}) {
    if (edge case final e?) {
      c.drawPath(path, cpStroke(e, 9));
      return;
    }
    c.drawPath(path, fill);
    if (line != null) c.drawPath(path, cpStroke(line, w));
  }

  /// White backing that closes pinholes between shapes in the die-cut edge.
  void pad(Path path) {
    if (edge case final e?) c.drawPath(path, cpFill(e));
  }

  /// A thick rounded line, such as an arm.
  void tube(
    Path path,
    double w,
    Color color,
    Color line, [
    double edgeW = 1.3,
  ]) {
    if (edge case final e?) {
      c.drawPath(path, cpStroke(e, w + 9));
      return;
    }
    c.drawPath(path, cpStroke(line, w + edgeW));
    c.drawPath(path, cpStroke(color, w - edgeW));
  }

  void at(
    Offset o,
    VoidCallback draw, {
    double turn = 0,
    double sx = 1,
    double? sy,
  }) {
    c.save();
    c.translate(o.dx, o.dy);
    if (turn != 0) c.rotate(turn);
    c.scale(sx, sy ?? sx);
    draw();
    c.restore();
  }
}

final _shadowLayer = Paint()
  ..color = const Color(0x47000000)
  ..imageFilter = ui.ImageFilter.blur(sigmaX: .9, sigmaY: .9);

void cpSticker(Canvas c, void Function(CpPen p) scene) {
  c.save();
  // Leaves breathing room around the edge, resting just above the caption.
  c.translate(50, 78);
  c.scale(.94);
  c.translate(-50, -80);
  c.saveLayer(const Rect.fromLTRB(-4, -6, 104, 90), _shadowLayer);
  c.translate(0, 1.4);
  scene(CpPen(c, const Color(0xFF3A1030)));
  c.restore();
  scene(CpPen(c, Colors.white));
  scene(CpPen(c));
  c.restore();
}

Path cpOval(double x, double y, double rx, double ry) => Path()
  ..addOval(
    Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2),
  );

// ----------------------------------------------------------------- hearts

/// Heart of unit size, centred on the origin.
final _heartPath = Path()
  ..moveTo(0, 1)
  ..cubicTo(-.5, .62, -1.12, .2, -1.12, -.36)
  ..cubicTo(-1.12, -1.08, -.24, -1.14, 0, -.5)
  ..cubicTo(.24, -1.14, 1.12, -1.08, 1.12, -.36)
  ..cubicTo(1.12, .2, .5, .62, 0, 1)
  ..close();

final _heartFill = cpGlow(
  const Offset(-.4, -.5),
  1.9,
  const [Color(0xFFFF8FA9), _red, Color(0xFFD41F4A)],
  const [0, .5, 1],
);

void cpHeart(CpPen p, Offset o, double r, {double turn = 0}) {
  if (r < 1.1) return;
  if (p.edge case final e?) {
    p.at(
      o,
      () => p.c.drawPath(_heartPath, cpStroke(e, min(9 / r, 3))),
      turn: turn,
      sx: r,
    );
    return;
  }
  p.at(
    o,
    () {
      p.shape(_heartPath, _heartFill, line: cpRedLine, w: min(.3, 1.2 / r));
      p.c.drawOval(
        const Rect.fromLTWH(-.78, -.72, .42, .32),
        cpFill(Colors.white70),
      );
    },
    turn: turn,
    sx: r,
  );
}

Float64List cpScaleM(double r) => Matrix4.diagonal3Values(r, r, 1).storage;

/// A heart that swells, drifts up and pops, once per loop.
void cpFloaty(
  CpPen p,
  double t,
  Offset from,
  double r,
  double phase, {
  double rise = 14,
}) {
  final u = (t + phase) % 1.0;
  final size = r * sin(pi * u).clamp(0, .8) / .8;
  cpHeart(
    p,
    from + Offset(2 * sin(_tau * u), -rise * u),
    size,
    turn: .2 * sin(_tau * u),
  );
}

// ------------------------------------------------------------------ heads

final _headPath = Path()
  ..moveTo(0, -20)
  ..cubicTo(14, -20, 22, -10, 22.6, 3)
  ..cubicTo(23, 15.5, 12, 21, 0, 21)
  ..cubicTo(-12, 21, -23, 15.5, -22.6, 3)
  ..cubicTo(-22, -10, -14, -20, 0, -20)
  ..close();

final _girlSkin = cpGlow(
  const Offset(-5, -2),
  30,
  const [Color(0xFFEDB585), Color(0xFFDD9A68), Color(0xFFBE7548)],
  const [0, .55, 1],
);
final _boySkin = cpGlow(
  const Offset(-5, -2),
  30,
  const [Color(0xFFDDA070), Color(0xFFC98556), Color(0xFFA5603A)],
  const [0, .55, 1],
);
const cpGirlHand = Color(0xFFE3A372);
const cpBoyHand = Color(0xFFD08D5E);

final _girlFringe = Path()
  ..moveTo(-22, 11)
  ..cubicTo(-27, 2, -26, -25, 1, -25)
  ..cubicTo(26, -25, 27, 2, 22, 11)
  ..cubicTo(19.5, 7, 21, -5, 3, -14)
  ..cubicTo(-3, -4, -18, -4, -19, 4)
  ..cubicTo(-19.3, 7, -20, 9, -22, 11)
  ..close();
final _girlBack = Path()
  ..moveTo(0, -24)
  ..cubicTo(22, -24, 27, -6, 25.5, 8)
  ..cubicTo(25, 18, 16, 20.5, 0, 20.5)
  ..cubicTo(-16, 20.5, -25, 18, -25.5, 8)
  ..cubicTo(-27, -6, -22, -24, 0, -24)
  ..close();
final _boyFringe = Path()
  ..moveTo(-22.6, 4)
  ..cubicTo(-27, -9, -21, -21, -11, -21.5)
  ..cubicTo(-10, -27, -4, -29, 2, -28)
  ..cubicTo(-1, -26.5, -1, -25, 0, -24)
  ..cubicTo(5, -27, 11, -26, 14, -23.5)
  ..cubicTo(12, -23, 12, -22, 13, -21)
  ..cubicTo(23, -17, 26, -7, 22.6, 4)
  ..cubicTo(20, 1, 19, -3, 18, -8)
  ..cubicTo(16, -5, 13, -4.5, 10, -5)
  ..cubicTo(11, -7, 10, -10, 8, -12)
  ..cubicTo(6, -7, 1, -4.5, -5, -5)
  ..cubicTo(-3, -7, -3, -9, -4, -11)
  ..cubicTo(-8, -5, -15, -5, -18, -3)
  ..cubicTo(-20, -1, -21, 1, -22.6, 4)
  ..close();

Path _cast(Path fringe) => Path.combine(
  PathOperation.intersect,
  _headPath,
  fringe.shift(const Offset(0, 2.2)),
);
final _girlCast = _cast(_girlFringe), _boyCast = _cast(_boyFringe);

final _girlHairFill = cpDown(-25, 12, const Color(0xFF5C3550), _hair);
final _boyHairFill = cpDown(-26, 4, const Color(0xFF70422B), _boyHair);

enum CpLook { open, happy, shut, puppy, cross, wink }

enum CpLips { smile, open, kiss, tiny, sad, puff, wavy, oh }

final _eyeFill = cpDown(
  -6,
  6,
  const Color(0xFF20101C),
  const Color(0xFF7B4030),
);
final _cheekFill = cpGlow(
  Offset.zero,
  1,
  const [Color(0xD9FF5C7C), Color(0x99FF5C7C), Color(0x00FF5C7C)],
  const [0, .45, 1],
);

/// Draws a head centred on the origin, about 46 wide and 45 tall.
/// [turn] slides the features sideways, from -1 (left) to 1 (right).
void cpHead(
  CpPen p, {
  required bool girl,
  CpLook look = CpLook.open,
  CpLips lips = CpLips.smile,
  double turn = 0,
  double blink = 0,
  Offset gaze = Offset.zero,
  double blush = 1,
  double flowers = 1,
}) {
  final c = p.c;
  if (girl) {
    p.shape(_girlBack, cpFill(_hair), line: cpHairLine);
  } else {
    for (final s in [-1.0, 1.0]) {
      p.shape(
        cpOval(22.2 * s - turn * 1.5, 6, 3.6, 4.4),
        _boySkin,
        line: cpSkinLine,
      );
    }
  }
  p.shape(_headPath, girl ? _girlSkin : _boySkin, line: cpSkinLine);
  if (p.ink) {
    c.drawPath(girl ? _girlCast : _boyCast, cpFill(const Color(0x40803018)));
    _face(p, girl, look, lips, turn, blink, gaze, blush);
  }
  if (girl) {
    p.shape(_girlFringe, _girlHairFill, line: cpHairLine);
    if (p.ink) {
      c.drawPath(
        Path()
          ..moveTo(-18, -9)
          ..quadraticBezierTo(-13, -18.5, -4, -20),
        cpStroke(_hairShine, 2.6),
      );
      c.drawPath(
        Path()
          ..moveTo(11, -18.5)
          ..quadraticBezierTo(17, -15, 19.5, -8),
        cpStroke(_hairShine, 2),
      );
    }
    for (final s in [-1.0, 1.0]) {
      p.shape(
        cpOval(21.8 * s, 13.6, 2.1, 2.5),
        cpFill(cpGold),
        line: cpGoldLine,
        w: 1,
      );
    }
    // Jasmine tucked over one ear.
    for (final (x, y) in const [(17.5, -17.5), (21.5, -13.0), (23.8, -7.5)]) {
      cpJasmine(p, Offset(x * flowers, y), 3.3);
    }
  } else {
    p.shape(_boyFringe, _boyHairFill, line: _boyHairLine);
    if (p.ink) {
      c.drawPath(
        Path()
          ..moveTo(-18.5, -9)
          ..quadraticBezierTo(-15, -17, -7, -18.5),
        cpStroke(_boyHairShine, 2.6),
      );
    }
  }
}

// Side view, facing right. Mirror it with a negative sx.
final _sidePath = Path()
  ..moveTo(0, -20)
  ..cubicTo(14, -20, 21, -11, 21, 0)
  ..quadraticBezierTo(25, 3.6, 21.6, 6.6)
  ..cubicTo(22, 15, 13, 21, 1, 21)
  ..cubicTo(-13, 21, -22.6, 15, -22.6, 3)
  ..cubicTo(-22, -10, -14, -20, 0, -20)
  ..close();
final _girlSide = Path()
  ..moveTo(19.6, -9)
  ..cubicTo(17, -20, 9, -25, -1, -25)
  ..cubicTo(-19, -25, -27, -10, -25.5, 6)
  ..cubicTo(-25, 16, -18, 21.5, -9, 21)
  ..cubicTo(-5, 17, -5, 8, -2, 1)
  ..cubicTo(2, -5, 9, -10, 19.6, -9)
  ..close();
final _boySide = Path()
  ..moveTo(20.6, -4)
  ..cubicTo(23, -13, 18, -20, 11, -22)
  ..cubicTo(13, -25, 11, -28, 7, -29)
  ..cubicTo(8, -26.5, 6, -25.5, 4, -25)
  ..cubicTo(0, -28, -6, -27.5, -9, -24.5)
  ..cubicTo(-20, -22, -26, -11, -24.5, 3)
  ..cubicTo(-24, 9, -20, 13, -15, 14)
  ..cubicTo(-12, 11, -13, 5, -10, 1)
  ..cubicTo(-7, 0, -5, -2, -4, -5)
  ..cubicTo(0, -4, 5, -6, 8, -10)
  ..cubicTo(11, -5, 16, -4, 20.6, -4)
  ..close();
final _girlSideCast = Path.combine(
  PathOperation.intersect,
  _sidePath,
  _girlSide.shift(const Offset(1.4, 2.2)),
);
final _boySideCast = Path.combine(
  PathOperation.intersect,
  _sidePath,
  _boySide.shift(const Offset(1, 2.2)),
);

/// A head in profile. [pucker] pushes the lips out for a kiss.
void _sideHead(
  CpPen p, {
  required bool girl,
  double pucker = 0,
  double blush = 1,
}) {
  final c = p.c;
  if (pucker > 0) {
    p.shape(
      cpOval(20.6 + 2.8 * pucker, 11, 3.2, 3),
      cpFill(const Color(0xFFE23A5C)),
      line: const Color(0xFF96203C),
      w: 1,
    );
  }
  p.shape(_sidePath, girl ? _girlSkin : _boySkin, line: cpSkinLine);
  if (p.ink) {
    c.drawPath(
      girl ? _girlSideCast : _boySideCast,
      cpFill(const Color(0x40803018)),
    );
    p.at(
      const Offset(8, 12.4),
      () => c.drawCircle(Offset.zero, 1, _cheekFill),
      sx: 6.4 * blush,
      sy: 4.4 * blush,
    );
    const dark = Color(0xFF2B1220);
    c.drawPath(
      Path()
        ..moveTo(7.6, 3.6)
        ..quadraticBezierTo(12.4, 9, 17.4, 4),
      cpStroke(dark, 2.2),
    );
    if (girl) {
      c.drawLine(
        const Offset(7.8, 4),
        const Offset(5.4, 4.8),
        cpStroke(dark, 1.7),
      );
      c.drawOval(
        Rect.fromCenter(
          center: const Offset(19.4, -4.4),
          width: 2.2,
          height: 3,
        ),
        cpFill(const Color(0xFFE0243F)),
      );
    }
    c.drawPath(
      Path()
        ..moveTo(10, -3.4)
        ..quadraticBezierTo(12.6, -5.8, 15.6, -5),
      cpStroke(girl ? cpHairLine : _boyHairLine, girl ? 1.4 : 2),
    );
    if (pucker == 0) {
      c.drawPath(
        Path()
          ..moveTo(14.6, 11.4)
          ..quadraticBezierTo(16.8, 14.6, 20, 12.2),
        cpStroke(const Color(0xFF7A2430), 1.6),
      );
    }
  }
  p.shape(
    girl ? _girlSide : _boySide,
    girl ? _girlHairFill : _boyHairFill,
    line: girl ? cpHairLine : _boyHairLine,
  );
  if (p.ink) {
    c.drawPath(
      Path()
        ..moveTo(-18, -9)
        ..quadraticBezierTo(-13, -18.5, -3, -20),
      cpStroke(girl ? _hairShine : _boyHairShine, 2.6),
    );
  }
  if (girl) {
    p.shape(
      cpOval(-3.4, 14.4, 2.2, 2.7),
      cpFill(cpGold),
      line: cpGoldLine,
      w: 1,
    );
    for (final (x, y) in const [(-21.0, -13.5), (-24.0, -7.5), (-25.0, -1.0)]) {
      cpJasmine(p, Offset(x, y), 3.3);
    }
  } else {
    p.shape(cpOval(-9, 6, 3.8, 4.6), _boySkin, line: cpSkinLine);
  }
}

void cpJasmine(CpPen p, Offset o, double r) {
  p.shape(
    cpOval(o.dx, o.dy, r, r),
    cpFill(const Color(0xFFFFFDF4)),
    line: const Color(0xFFC9AE8C),
    w: .9,
  );
  if (p.ink) p.c.drawCircle(o, r * .36, cpFill(cpGold));
}

void _face(
  CpPen p,
  bool girl,
  CpLook look,
  CpLips lips,
  double turn,
  double blink,
  Offset gaze,
  double blush,
) {
  final c = p.c;
  const dark = Color(0xFF2B1220);
  c.save();
  c.translate(turn * 4.5, 0);
  // Cheeks.
  for (final s in [-1.0, 1.0]) {
    p.at(
      Offset(15.2 * s, 12),
      () {
        c.drawCircle(Offset.zero, 1, _cheekFill);
      },
      sx: 5.4 * blush,
      sy: 3.9 * blush,
    );
  }
  for (final s in [-1.0, 1.0]) {
    c.save();
    c.translate(10.6 * s, 5);
    // The far eye narrows a little when the head turns.
    if (turn * s > 0) c.scale(1 - .12 * turn.abs(), 1);
    final shut =
        look == CpLook.shut || blink > .6 || (look == CpLook.wink && s > 0);
    if (look == CpLook.happy || (look == CpLook.wink && s > 0)) {
      c.drawPath(
        Path()
          ..moveTo(-4.6, 2)
          ..quadraticBezierTo(0, -5.6, 4.6, 2),
        cpStroke(dark, 2.2),
      );
    } else if (shut) {
      c.drawPath(
        Path()
          ..moveTo(-4.6, .2)
          ..quadraticBezierTo(0, 5, 4.6, .2),
        cpStroke(dark, 2.1),
      );
      if (girl) {
        c.drawLine(
          Offset(4.4 * s, .6),
          Offset(6.4 * s, 1.6),
          cpStroke(dark, 1.6),
        );
      }
    } else {
      c.save();
      c.scale(1, 1 - .85 * blink);
      c.drawOval(const Rect.fromLTWH(-5, -6.2, 10, 12.4), _eyeFill);
      final g = gaze * 1.2;
      c.drawOval(
        Rect.fromCenter(
          center: const Offset(0, 3.4) + g * .5,
          width: 5.6,
          height: 3.4,
        ),
        cpFill(const Color(0x66E89A5A)),
      );
      final big = look == CpLook.puppy ? 2.5 : 2.15;
      c.drawCircle(const Offset(-1.5, -2.5) + g, big, cpFill(Colors.white));
      c.drawCircle(const Offset(2.1, 2) + g, 1.15, cpFill(Colors.white));
      if (look == CpLook.puppy) {
        c.drawOval(
          const Rect.fromLTWH(-3.8, 3.6, 7.6, 3),
          cpFill(const Color(0xFF9ADCFF)),
        );
      }
      if (look == CpLook.cross) {
        // A heavy lid slanting towards the nose.
        c.drawPath(
          Path()
            ..moveTo(-6 * s, -4.2)
            ..lineTo(6 * s, -7.4)
            ..lineTo(6 * s, -9)
            ..lineTo(-6 * s, -9)
            ..close(),
          girl ? _girlSkin : _boySkin,
        );
      }
      c.restore();
      if (girl && look != CpLook.cross) {
        c.drawPath(
          Path()
            ..moveTo(-4.4 * s, -4.4)
            ..quadraticBezierTo(1 * s, -8.2, 5 * s, -2.8)
            ..lineTo(7 * s, -4.2),
          cpStroke(dark, 1.6),
        );
      }
    }
    // Brows.
    final brow = cpStroke(girl ? cpHairLine : _boyHairLine, girl ? 1.4 : 2);
    final (double inner, double outer) = switch (look) {
      CpLook.cross => (-5.4, -9.4),
      CpLook.puppy => (-10.4, -7.6),
      _ => (-9, -8.4),
    };
    c.drawPath(
      Path()
        ..moveTo(-2.6 * s, inner)
        ..quadraticBezierTo(
          .4 * s,
          min(inner, outer) - (look == CpLook.cross ? -1.4 : 1),
          3 * s,
          outer,
        ),
      brow,
    );
    c.restore();
  }
  if (girl) {
    c.drawCircle(const Offset(0, -4.4), 1.5, cpFill(const Color(0xFFE0243F)));
  }

  c.translate(turn * 1.5, 0);
  final line = cpStroke(const Color(0xFF7A2430), 1.6);
  switch (lips) {
    case CpLips.smile:
      c.drawPath(
        Path()
          ..moveTo(-3, 11)
          ..quadraticBezierTo(0, 14.6, 3, 11),
        line,
      );
    case CpLips.open:
      final m = Path()
        ..moveTo(-3.6, 10.6)
        ..quadraticBezierTo(0, 11.6, 3.6, 10.6)
        ..cubicTo(3.6, 17, -3.6, 17, -3.6, 10.6)
        ..close();
      c.drawPath(m, cpFill(const Color(0xFF8C1F35)));
      c.drawOval(
        const Rect.fromLTWH(-2, 13, 4, 2.2),
        cpFill(const Color(0xFFFF7F93)),
      );
      c.drawPath(m, cpStroke(const Color(0xFF7A2430), 1.1));
    case CpLips.kiss:
      p.at(
        const Offset(0, 12),
        () {
          c.drawPath(_heartPath, cpFill(const Color(0xFFE23A5C)));
        },
        sx: 2.5,
        sy: 2.2,
      );
    case CpLips.tiny:
      c.drawPath(
        Path()
          ..moveTo(-1.8, 11.6)
          ..quadraticBezierTo(0, 13.4, 1.8, 11.6),
        line,
      );
    case CpLips.sad:
      c.drawPath(
        Path()
          ..moveTo(-2.8, 13.6)
          ..quadraticBezierTo(0, 10.4, 2.8, 13.6),
        line,
      );
    case CpLips.puff:
      c.drawPath(
        Path()
          ..moveTo(-2.4, 13)
          ..quadraticBezierTo(0, 11, 2.4, 13),
        line,
      );
    case CpLips.oh:
      final m = cpOval(0, 13.4, 3.6, 4.2);
      c.drawPath(m, cpFill(const Color(0xFF8C1F35)));
      c.drawOval(
        const Rect.fromLTWH(-2.2, 14, 4.4, 2.8),
        cpFill(const Color(0xFFFF7F93)),
      );
      c.drawPath(m, cpStroke(const Color(0xFF7A2430), 1.1));
    case CpLips.wavy:
      c.drawPath(
        Path()
          ..moveTo(-3.4, 12.6)
          ..quadraticBezierTo(-1.7, 10.4, 0, 12.4)
          ..quadraticBezierTo(1.7, 14.4, 3.4, 12.2),
        line,
      );
  }
  c.restore();
}

// ----------------------------------------------------------------- bodies

final _skirt = Path()
  ..moveTo(-7, 9)
  ..cubicTo(-10, 15, -14, 20, -15, 26)
  ..quadraticBezierTo(0, 31, 15, 26)
  ..cubicTo(14, 20, 10, 15, 7, 9)
  ..close();
final _blouse = Path()
  ..moveTo(-6, -4)
  ..cubicTo(-9.5, 1, -9, 6, -8, 11)
  ..quadraticBezierTo(0, 14, 8, 11)
  ..cubicTo(9, 6, 9.5, 1, 6, -4)
  ..close();
final _kurta = Path()
  ..moveTo(-6.5, -4)
  ..cubicTo(-11, 3, -11.5, 14, -12, 22)
  ..quadraticBezierTo(0, 25.4, 12, 22)
  ..cubicTo(11.5, 14, 11, 3, 6.5, -4)
  ..close();
final _skirtFill = cpDown(
  8,
  28,
  const Color(0xFFFF7BA8),
  const Color(0xFFE23A78),
);
final _kurtaFill = cpDown(
  -2,
  24,
  const Color(0xFF39CDBC),
  const Color(0xFF148F85),
);
final _blouseFill = cpDown(
  -2,
  12,
  const Color(0xFFFFD166),
  const Color(0xFFF7A62B),
);

/// Colours for a change of clothes. Leave it out for their usual pair.
class CpOutfit {
  final Paint main;
  final Color line, sleeve, sleeveLine, sash;
  CpOutfit(
    Color light,
    Color dark,
    this.line, {
    required this.sleeve,
    required this.sleeveLine,
    this.sash = cpCream,
  }) : main = cpDown(-2, 28, light, dark);
}

/// Half-saree body. The origin is the neck, just under the chin.
void cpGirlBody(CpPen p, [CpOutfit? wear]) {
  final c = p.c;
  for (final x in [-4.6, 4.6]) {
    p.shape(cpOval(x, 28.4, 3.6, 2.3), cpFill(cpGirlHand), line: cpSkinLine);
  }
  p.shape(
    _blouse,
    wear == null ? _blouseFill : cpFill(wear.sleeve),
    line: wear?.sleeveLine ?? cpGoldLine,
  );
  p.shape(_skirt, wear?.main ?? _skirtFill, line: wear?.line ?? cpPinkLine);
  if (!p.ink) return;
  c.drawPath(
    Path()
      ..moveTo(-13.2, 23.4)
      ..quadraticBezierTo(0, 28, 13.2, 23.4),
    cpStroke(cpGold, 2),
  );
  final sash = Path()
    ..moveTo(-7.4, 0)
    ..cubicTo(-3, 5, 3, 9, 9, 13);
  c.drawPath(sash, cpStroke(wear?.line ?? cpPinkLine, 6.4));
  c.drawPath(sash, cpStroke(wear?.sash ?? const Color(0xFFFFA9C6), 4.4));
}

/// Kurta body. The origin is the neck, just under the chin.
void cpBoyBody(CpPen p, [CpOutfit? wear]) {
  final c = p.c;
  for (final x in [-5.0, 5.0]) {
    p.shape(
      cpOval(x * 1.1, 28.4, 4, 2.4),
      cpFill(const Color(0xFF8A4A2C)),
      line: _boyHairLine,
    );
    p.shape(
      Path()..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, 23.4), width: 7.6, height: 8),
          const Radius.circular(2.4),
        ),
      ),
      cpFill(cpCream),
      line: cpCreamLine,
    );
  }
  p.shape(_kurta, wear?.main ?? _kurtaFill, line: wear?.line ?? _tealLine);
  if (!p.ink) return;
  c.drawLine(const Offset(0, 2), const Offset(0, 13), cpStroke(cpGold, 2.6));
  c.drawPath(
    Path()
      ..moveTo(-10.6, 20)
      ..quadraticBezierTo(0, 23, 10.6, 20),
    cpStroke(cpGold, 1.6),
  );
}

/// An arm from shoulder [a] past [k] to a mitten hand at [b].
void cpArm(
  CpPen p,
  Offset a,
  Offset k,
  Offset b, {
  required bool girl,
  double w = 6,
  CpOutfit? wear,
}) {
  final skin = girl ? cpGirlHand : cpBoyHand;
  Path curve(double u) {
    // The first [u] of the quadratic, by de Casteljau.
    final m = Offset.lerp(a, k, u)!, n = Offset.lerp(k, b, u)!;
    final e = Offset.lerp(m, n, u)!;
    return Path()
      ..moveTo(a.dx, a.dy)
      ..quadraticBezierTo(m.dx, m.dy, e.dx, e.dy);
  }

  p.tube(curve(1), w - .4, skin, cpSkinLine);
  p.shape(cpOval(b.dx, b.dy, w * .58, w * .58), cpFill(skin), line: cpSkinLine);
  if (p.ink) {
    // Hide the wrist line so hand and arm read as one piece.
    p.c.drawPath(curve(1), cpStroke(skin, w - 1.8));
  }
  p.tube(
    curve(girl ? .42 : .66),
    w + .6,
    wear?.sleeve ?? (girl ? cpGold : _teal),
    wear?.sleeveLine ?? (girl ? cpGoldLine : _tealLine),
  );
}

/// Her long plait, hanging from [o]; [sway] swings the tip.
void cpPlait(CpPen p, Offset o, double sway, {int links = 5, double lean = 0}) {
  for (var i = links; i >= 0; i--) {
    final u = i / links;
    final at = o + Offset(sway * u * u * 3 + lean * u, i * 4.6);
    if (i == links) {
      p.shape(
        Path()
          ..moveTo(at.dx - 2, at.dy - 1)
          ..quadraticBezierTo(at.dx - 4, at.dy + 4, at.dx + sway, at.dy + 6.5)
          ..quadraticBezierTo(at.dx + 4, at.dy + 4, at.dx + 2, at.dy - 1)
          ..close(),
        cpFill(_hair),
        line: cpHairLine,
      );
      p.shape(
        cpOval(at.dx, at.dy - 1, 2.9, 1.9),
        cpFill(cpPink),
        line: cpPinkLine,
        w: 1,
      );
    } else {
      final r = 4.7 - u * 1.4;
      p.shape(cpOval(at.dx, at.dy, r, 3.6), cpFill(_hair), line: cpHairLine);
      if (p.ink) {
        p.c.drawLine(
          at + Offset(-r * .45, -.6),
          at + Offset(r * .1, 1),
          cpStroke(_hairShine, 1.3),
        );
      }
    }
  }
}

// ----------------------------------------------------------------- scenes

/// She leans in and plants one on his cheek.
void coupleKiss(Canvas c, double t) {
  final k = cpEase(t); // 1 while the kiss lands
  cpSticker(c, (p) {
    p.pad(cpOval(44, 58, 28, 14));
    p.at(Offset(66 + k, 49), () => cpBoyBody(p), sx: .92, turn: .04 * k);
    cpArm(
      p,
      const Offset(74, 54),
      const Offset(83, 57),
      Offset(80, 65 - k * 2),
      girl: false,
    );
    p.at(Offset(33 + 2 * k, 50), () => cpGirlBody(p), sx: .9, turn: .1 * k);
    p.at(
      Offset(70 + 1.5 * k, 32),
      () {
        cpHead(
          p,
          girl: false,
          look: k > .35 ? CpLook.wink : CpLook.open,
          turn: .35,
          blush: 1 + .25 * k,
        );
      },
      turn: .1 * k,
      sx: .92 * (1 - .06 * k),
      sy: .92 * (1 + .03 * k),
    );
    cpPlait(p, const Offset(13, 46), cpWave(t), links: 4);
    p.at(
      Offset(28.5 + 4 * k, 33),
      () {
        _sideHead(p, girl: true, pucker: 1, blush: 1.1);
      },
      turn: .1 * k,
      sx: .9,
    );
    cpArm(
      p,
      const Offset(37, 55),
      const Offset(46, 61),
      Offset(56 + k, 57),
      girl: true,
    );
    cpFloaty(p, t, const Offset(50, 19), 5, .5, rise: 8);
    cpFloaty(p, t, const Offset(42, 13), 3, .2, rise: 3);
  });
}

/// Cheek to cheek, squeezing tighter with every breath.
void coupleHug(Canvas c, double t) {
  final k = cpEase(t);
  cpSticker(c, (p) {
    final sq = 1 - .03 * k;
    p.pad(cpOval(34, 58, 20, 13));
    p.at(Offset(61 - k, 49), () => cpBoyBody(p), sx: .93);
    p.at(Offset(40 + k, 50), () => cpGirlBody(p), sx: .91, turn: .05);
    cpPlait(p, const Offset(15, 47), cpWave(t), links: 4);
    p.at(
      Offset(72 - 1.5 * k, 31),
      () {
        cpHead(p, girl: false, look: CpLook.happy, lips: CpLips.open, turn: .1);
      },
      turn: -.1 - .03 * k,
      sx: .9 * sq,
      sy: .9,
    );
    p.at(
      Offset(30 + 1.5 * k, 33),
      () {
        cpHead(p, girl: true, look: CpLook.shut, turn: .5, flowers: -1);
      },
      turn: .1 + .03 * k,
      sx: .9 * sq,
      sy: .9,
    );
    cpArm(
      p,
      Offset(69 - k, 56),
      const Offset(56, 69),
      Offset(37 + k, 63),
      girl: false,
    );
    cpArm(
      p,
      Offset(33 + k, 56),
      const Offset(46, 61),
      Offset(63 - k, 58),
      girl: true,
    );
    cpFloaty(p, t, const Offset(51, 17), 5.5, .5, rise: 8);
  });
}

final _wrap = Path()
  ..moveTo(8, 53)
  ..cubicTo(12, 47, 22, 51, 30, 54)
  ..cubicTo(38, 57, 45, 56, 50, 58)
  ..cubicTo(55, 56, 62, 57, 70, 54)
  ..cubicTo(78, 51, 88, 47, 92, 53)
  ..cubicTo(96, 62, 94, 73, 87, 77)
  ..quadraticBezierTo(80, 82, 73, 79)
  ..quadraticBezierTo(65, 84, 57.5, 80)
  ..quadraticBezierTo(50, 84, 42.5, 80)
  ..quadraticBezierTo(35, 84, 27, 79)
  ..quadraticBezierTo(20, 82, 13, 77)
  ..cubicTo(6, 73, 4, 62, 8, 53)
  ..close();

/// The fluffy hem running along the top of the blanket.
final _hem = Path()
  ..moveTo(8.5, 55)
  ..cubicTo(12, 49, 22, 53, 30, 56)
  ..cubicTo(38, 59, 45, 58, 50, 60.4)
  ..cubicTo(55, 58, 62, 59, 70, 56)
  ..cubicTo(78, 53, 88, 49, 91.5, 55);
final _wrapFill = cpDown(
  48,
  82,
  const Color(0xFFB79CFF),
  const Color(0xFF7F5DD8),
);

/// Two faces in one blanket.
void coupleBlanket(Canvas c, double t) {
  final b = cpWave(t); // shared breath
  const line = Color(0xFF47308C);
  cpSticker(c, (p) {
    p.pad(cpOval(50, 50, 14, 12));
    p.at(
      Offset(71, 33 + .7 * b),
      () {
        cpHead(
          p,
          girl: false,
          gaze: const Offset(-1, 0),
          turn: -.5,
          blink: cpBlink(t, .3),
        );
      },
      turn: -.09 + .025 * b,
      sx: .92,
    );
    p.at(
      Offset(29, 34 - .7 * b),
      () {
        cpHead(p, girl: true, look: CpLook.happy, turn: .5, flowers: -1);
      },
      turn: .1 + .025 * b,
      sx: .92,
    );
    p.at(
      const Offset(50, 80),
      () {
        c.translate(-50, -80);
        p.shape(_wrap, _wrapFill, line: line);
        if (!p.ink) return;
        c.drawPath(_hem, cpStroke(line, 7.4));
        c.drawPath(_hem, cpStroke(const Color(0xFFEFE7FF), 5));
        for (final s in [-1.0, 1.0]) {
          // Folds pulled in by their hands.
          c.drawPath(
            Path()
              ..moveTo(50 + 3 * s, 69)
              ..quadraticBezierTo(50 + 7 * s, 73, 50 + 8.6 * s, 78.4),
            cpStroke(const Color(0x8047308C), 1.5),
          );
          for (final (x, y) in const [
            (16.0, 70.5),
            (27.0, 65.5),
            (36.0, 71.5),
          ]) {
            p.at(
              Offset(50 + x * s, y),
              () => c.drawPath(_heartPath, cpFill(const Color(0xFFFFC3DA))),
              sx: 2.9,
            );
          }
        }
        p.shape(cpOval(45.2, 61, 4.4, 4), cpFill(cpGirlHand), line: cpSkinLine);
        p.shape(cpOval(54.8, 61, 4.4, 4), cpFill(cpBoyHand), line: cpSkinLine);
      },
      sx: 1 - .008 * b,
      sy: 1 + .025 * b,
    );
    cpFloaty(p, t, const Offset(50, 18), 5.5, .5, rise: 8);
  });
}

final cpSteel = Paint()
  ..shader = ui.Gradient.linear(
    const Offset(-9, 0),
    const Offset(9, 0),
    const [
      Color(0xFFB9C2CE),
      Color(0xFFFFFFFF),
      Color(0xFFD3DAE3),
      Color(0xFF93A0B0),
    ],
    const [0, .3, .6, 1],
  );

/// One steel tumbler of filter coffee, two pairs of hands.
void coupleCoffee(Canvas c, double t) {
  final b = cpWave(t);
  const line = Color(0xFF56657A);
  cpSticker(c, (p) {
    p.pad(cpOval(50, 62, 26, 10));
    p.at(const Offset(71, 49), () => cpBoyBody(p), sx: .9);
    p.at(const Offset(29, 50), () => cpGirlBody(p), sx: .88);
    cpPlait(p, const Offset(11, 45), b, links: 4);
    p.at(
      Offset(72, 32 + .6 * b),
      () {
        cpHead(
          p,
          girl: false,
          look: CpLook.happy,
          lips: CpLips.open,
          turn: -.6,
        );
      },
      turn: -.05 + .02 * b,
      sx: .88,
    );
    p.at(
      Offset(28, 33 - .6 * b),
      () {
        cpHead(
          p,
          girl: true,
          gaze: const Offset(.8, .4),
          turn: .6,
          blink: cpBlink(t),
          flowers: -1,
        );
      },
      turn: .05 + .02 * b,
      sx: .88,
    );
    p.at(Offset(50, 56 + .5 * b), () {
      // Davara, then tumbler.
      p.shape(
        Path()
          ..moveTo(-13, 12)
          ..lineTo(13, 12)
          ..quadraticBezierTo(12, 20, 7, 20.5)
          ..lineTo(-7, 20.5)
          ..quadraticBezierTo(-12, 20, -13, 12)
          ..close(),
        cpSteel,
        line: line,
      );
      p.shape(
        Path()
          ..moveTo(-9, -5)
          ..lineTo(-6.6, 14)
          ..quadraticBezierTo(0, 16, 6.6, 14)
          ..lineTo(9, -5)
          ..close(),
        cpSteel,
        line: line,
      );
      p.shape(
        cpOval(0, -5, 9.6, 3.6),
        cpFill(const Color(0xFFE9EEF4)),
        line: line,
      );
      if (p.ink) {
        c.drawOval(
          const Rect.fromLTWH(-7.4, -7.2, 14.8, 4.8),
          cpFill(const Color(0xFF9A5B32)),
        );
        c.drawOval(
          const Rect.fromLTWH(-5.4, -6.6, 8.6, 2.8),
          cpFill(const Color(0xFFE9BE8E)),
        );
      }
    });
    cpArm(
      p,
      const Offset(37, 56),
      const Offset(36, 65),
      Offset(43, 63 + .5 * b),
      girl: true,
      w: 5.6,
    );
    cpArm(
      p,
      const Offset(63, 56),
      const Offset(64, 65),
      Offset(57, 63 + .5 * b),
      girl: false,
      w: 5.6,
    );
    cpFloaty(p, t, const Offset(50, 40), 4.4, .3, rise: 24);
    cpFloaty(p, t, const Offset(50, 40), 4.4, .8, rise: 24);
  });
}

/// She rides on his back, bouncing with each step.
void couplePiggyback(Canvas c, double t) {
  final step = cpWave(t, 2).abs();
  final sway = cpWave(t);
  cpSticker(c, (p) {
    p.at(Offset(0, -2 * step), () {
      // Her skirt and feet, tucked behind him.
      p.shape(cpOval(76, 69, 3.6, 3), cpFill(cpGirlHand), line: cpSkinLine);
      p.shape(
        Path()
          ..moveTo(50, 46)
          ..cubicTo(66, 42, 78, 50, 80, 64)
          ..quadraticBezierTo(74, 71, 62, 69)
          ..close(),
        _skirtFillLow,
        line: cpPinkLine,
      );
      if (p.ink) {
        c.drawPath(
          Path()
            ..moveTo(77.6, 63.4)
            ..quadraticBezierTo(72, 68, 63, 66.4),
          cpStroke(cpGold, 2),
        );
      }
      p.pad(cpOval(68, 48, 16, 12));
      cpPlait(p, const Offset(85, 40), sway * 1.4, links: 4);
      p.at(
        Offset(65, 28 - 1.4 * step),
        () {
          cpHead(
            p,
            girl: true,
            look: CpLook.happy,
            lips: CpLips.open,
            turn: -.4,
          );
        },
        turn: .12 + .04 * sway,
        sx: .8,
      );
    });
    p.at(Offset(42, 56 - step), () => cpBoyBody(p), sx: .8, turn: .03 * sway);
    p.at(Offset(0, -1.6 * step), () {
      cpArm(
        p,
        const Offset(50, 60),
        const Offset(58, 70),
        const Offset(67, 65),
        girl: false,
        w: 5.6,
      );
      cpArm(
        p,
        const Offset(35, 61),
        const Offset(24, 71),
        Offset(17, 66 - 2 * sway),
        girl: false,
        w: 5.6,
      );
      p.at(
        Offset(36, 41),
        () {
          cpHead(
            p,
            girl: false,
            look: CpLook.open,
            turn: -.3,
            blink: cpBlink(t, .4),
          );
        },
        turn: -.06 + .03 * sway,
        sx: .84,
      );
      cpArm(
        p,
        const Offset(57, 53),
        const Offset(53, 63),
        const Offset(41, 61),
        girl: true,
        w: 5.6,
      );
    });
    cpFloaty(p, t, const Offset(24, 16), 4.6, .5, rise: 7);
    cpFloaty(p, t, const Offset(35, 10), 3, .15, rise: 2);
  });
}

final _skirtFillLow = cpDown(
  44,
  70,
  const Color(0xFFFF7BA8),
  const Color(0xFFE23A78),
);

/// Foreheads together, eyes shut, hands joined.
void coupleForehead(Canvas c, double t) {
  final b = cpWave(t);
  cpSticker(c, (p) {
    p.pad(cpOval(50, 55, 22, 15));
    p.at(const Offset(69, 50), () => cpBoyBody(p), sx: .9);
    p.at(const Offset(31, 50), () => cpGirlBody(p), sx: .9);
    cpPlait(p, const Offset(12, 46), b, links: 4);
    p.at(
      Offset(71 - .5 * b, 33),
      () => _sideHead(p, girl: false, blush: 1.05 + .1 * b),
      turn: -.12 - .02 * b,
      sx: -.9,
      sy: .9,
    );
    p.at(
      Offset(29 + .5 * b, 34),
      () => _sideHead(p, girl: true, blush: 1.05 + .1 * b),
      turn: .12 + .02 * b,
      sx: .9,
    );
    cpArm(
      p,
      const Offset(62, 56),
      const Offset(60, 66),
      Offset(52, 62 + .5 * b),
      girl: false,
    );
    cpArm(
      p,
      const Offset(38, 56),
      const Offset(40, 66),
      Offset(47, 62 + .5 * b),
      girl: true,
    );
    cpHeart(p, Offset(50, 11 + .8 * b), 5.6 + .7 * cpWave(t, 2, .25));
  });
}

final _petalFill = cpGlow(
  const Offset(-5, -8),
  30,
  const [Color(0xFFFF6B84), Color(0xFFF0304F), Color(0xFFB9163C)],
  const [0, .5, 1],
);
final _roseCore = cpGlow(const Offset(-3, -5), 14, const [
  Color(0xFFFF8496),
  Color(0xFFDE2147),
]);

void _rose(CpPen p) {
  for (final s in [-1.0, 1.0]) {
    final leaf = Path()
      ..moveTo(4 * s, 13)
      ..quadraticBezierTo(10 * s, 24, 22 * s, 17)
      ..quadraticBezierTo(18 * s, 9, 4 * s, 13)
      ..close();
    p.shape(
      leaf,
      cpFill(const Color(0xFF45B86B)),
      line: const Color(0xFF1C6B3B),
    );
  }
  for (var i = 0; i < 5; i++) {
    final a = _tau * i / 5 + pi / 2;
    p.shape(
      cpOval(9 * cos(a), 8.4 * sin(a), 10.4, 9.8),
      _petalFill,
      line: cpRedLine,
    );
  }
  p.shape(cpOval(0, -.6, 11, 10.4), _roseCore, line: cpRedLine);
  if (!p.ink) return;
  p.c.drawPath(
    Path()
      ..moveTo(-7.6, 1)
      ..cubicTo(-6, 9, 8, 7, 6.6, -2)
      ..cubicTo(5, -9, -5.4, -7, -4, -.6)
      ..cubicTo(-3, 4, 4, 2.4, 2, -2),
    cpStroke(cpRedLine, 1.7),
  );
  p.c.drawOval(
    const Rect.fromLTWH(-15, -12, 6, 4),
    cpFill(const Color(0x80FFFFFF)),
  );
}

/// He is too shy to come out from behind the rose.
void coupleRose(Canvas c, double t) {
  final k = cpEase(t); // 1 when he peeks highest
  cpSticker(c, (p) {
    p.at(const Offset(28, 50), () => cpGirlBody(p), sx: .9);
    p.pad(cpOval(20, 58, 10, 10));
    cpPlait(p, const Offset(11, 46), cpWave(t), links: 4);
    p.at(
      Offset(27, 33 - k),
      () {
        cpHead(
          p,
          girl: true,
          lips: CpLips.open,
          turn: .7,
          gaze: const Offset(1, .2),
          blink: cpBlink(t, .45),
          blush: 1.15,
          flowers: -1,
        );
      },
      turn: .05 * cpWave(t),
      sx: .86,
    );
    cpArm(
      p,
      const Offset(22, 57),
      const Offset(16, 64),
      Offset(23, 53 - k),
      girl: true,
      w: 5.6,
    );
    cpArm(
      p,
      const Offset(34, 57),
      const Offset(42, 63),
      Offset(35, 53 - k),
      girl: true,
      w: 5.6,
    );
    p.at(const Offset(70, 52), () => cpBoyBody(p), sx: .88);
    p.at(
      Offset(70, 34 - 2.5 * k),
      () {
        cpHead(
          p,
          girl: false,
          turn: -.35,
          gaze: const Offset(-1, 0),
          blink: cpBlink(t, .7),
          blush: 1.3,
        );
      },
      turn: -.04 * cpWave(t),
      sx: .9,
    );
    p.at(
      Offset(70, 58 + .8 * k),
      () => _rose(p),
      sx: 1.0,
      turn: .05 * cpWave(t),
    );
    for (final s in [-1.0, 1.0]) {
      p.shape(
        cpOval(70 + 18.4 * s, 58 + .8 * k, 3.8, 4.2),
        cpFill(cpBoyHand),
        line: cpSkinLine,
      );
    }
    cpFloaty(p, t, const Offset(48, 20), 4.6, .5, rise: 8);
  });
}

/// He holds his ears; she is not having it.
void coupleSorry(Canvas c, double t) {
  final dip = cpEase(t, 2); // small sit-ups
  final huff = cpWave(t);
  cpSticker(c, (p) {
    p.at(const Offset(70, 50), () => cpGirlBody(p), sx: .9);
    p.pad(cpOval(82, 58, 9, 10));
    cpPlait(p, const Offset(88, 46), -huff, links: 4);
    p.at(
      Offset(71, 33),
      () {
        cpHead(
          p,
          girl: true,
          look: CpLook.cross,
          lips: CpLips.puff,
          turn: .75,
          blush: 1.35 + .1 * huff,
          gaze: const Offset(1, 0),
        );
      },
      turn: .07 + .03 * huff,
      sx: .88,
    );
    cpArm(
      p,
      const Offset(78, 57),
      const Offset(76, 65),
      const Offset(65, 62),
      girl: true,
      w: 5.6,
    );
    cpArm(
      p,
      const Offset(62, 57),
      const Offset(63, 66),
      const Offset(74, 63),
      girl: true,
      w: 5.6,
    );
    // Cross little puffs of steam.
    for (final (x, ph) in const [(52.0, 0.0), (58.0, .5)]) {
      final u = (t + ph + .3) % 1.0;
      final r = 3.4 * sin(pi * u);
      if (r > .5) {
        p.shape(
          cpOval(x + 1.5 * u - 1, 14 - 4 * u, r, r * .9),
          cpFill(const Color(0xFFFFD0D8)),
          line: const Color(0xFFD9546E),
          w: 1,
        );
      }
    }
    p.at(Offset(0, 1.6 * dip), () {
      p.at(
        const Offset(28, 50),
        () => cpBoyBody(p),
        sx: .88,
        sy: .88 * (1 - .05 * dip),
      );
      cpArm(
        p,
        const Offset(21, 57),
        const Offset(4, 58),
        const Offset(9.5, 43),
        girl: false,
        w: 5.6,
      );
      cpArm(
        p,
        const Offset(35, 57),
        const Offset(52, 58),
        const Offset(47, 43),
        girl: false,
        w: 5.6,
      );
      p.at(
        const Offset(28, 32),
        () {
          cpHead(
            p,
            girl: false,
            look: CpLook.puppy,
            lips: CpLips.wavy,
            turn: .35,
            gaze: const Offset(.8, -.2),
            blink: cpBlink(t, .5),
          );
        },
        turn: .05 * huff,
        sx: .86,
      );
      for (final x in [9.0, 47.0]) {
        p.shape(cpOval(x, 40.5, 3.6, 4), cpFill(cpBoyHand), line: cpSkinLine);
      }
    });
  });
}

final _moonPath = Path()
  ..moveTo(9, 45)
  ..cubicTo(6, 66, 24, 79, 50, 79)
  ..cubicTo(76, 79, 94, 66, 91, 45)
  ..cubicTo(84, 58, 70, 63, 50, 63)
  ..cubicTo(30, 63, 16, 58, 9, 45)
  ..close();
final _moonFill = cpDown(
  46,
  80,
  const Color(0xFFFFE999),
  const Color(0xFFFFB938),
);

final _starPath = () {
  final path = Path();
  for (var i = 0; i < 10; i++) {
    final a = -pi / 2 + i * pi / 5, r = i.isEven ? 1.0 : .55;
    i == 0
        ? path.moveTo(r * cos(a), r * sin(a))
        : path.lineTo(r * cos(a), r * sin(a));
  }
  return path..close();
}();

void cpStar(CpPen p, Offset o, double r, double turn) => p.at(
  o,
  () {
    p.shape(
      p.ink ? _starPath : _starPath.transform(cpScaleM(r)),
      cpFill(const Color(0xFFFFD75A)),
      line: cpGoldLine,
      w: 1.1 / r,
    );
  },
  sx: p.ink ? r : 1,
  turn: turn,
);

/// Asleep on his shoulder, rocked by a crescent moon.
void coupleSleep(Canvas c, double t) {
  final b = cpWave(t);
  cpSticker(c, (p) {
    c.save();
    c.translate(50, 79);
    c.rotate(.025 * b);
    c.translate(-50, -79);
    p.pad(cpOval(50, 58, 34, 14));
    p.at(const Offset(63, 50), () => cpBoyBody(p), sx: .88, sy: .7);
    p.at(const Offset(37, 53), () => cpGirlBody(p), sx: .88, sy: .6);
    p.at(
      Offset(67, 31 - .7 * b),
      () {
        cpHead(p, girl: false, look: CpLook.shut, lips: CpLips.tiny, turn: -.4);
      },
      turn: -.12,
      sx: .86,
      sy: .86 * (1 + .012 * b),
    );
    p.at(
      Offset(35, 37 + .5 * b),
      () {
        cpHead(p, girl: true, look: CpLook.shut, turn: .3, flowers: -1);
      },
      turn: .24,
      sx: .86,
      sy: .86 * (1 - .012 * b),
    );
    p.pad(cpOval(84, 52, 7, 8));
    p.shape(_moonPath, _moonFill, line: cpGoldLine);
    if (p.ink) {
      c.drawPath(
        Path()
          ..moveTo(15, 61)
          ..quadraticBezierTo(26, 72, 46, 74),
        cpStroke(const Color(0xB3FFF8D8), 2.6),
      );
    }
    cpPlait(p, const Offset(19, 55), .6 * b, links: 3);
    cpArm(
      p,
      const Offset(70, 56),
      const Offset(66, 66),
      const Offset(54, 63),
      girl: false,
      w: 5.6,
    );
    cpArm(
      p,
      const Offset(38, 60),
      const Offset(42, 65),
      const Offset(50, 64),
      girl: true,
      w: 5.6,
    );
    c.restore();
    cpStar(p, const Offset(14, 17), 5 + .8 * b, .2 * b);
    cpStar(p, const Offset(41, 9.5), 3 - .5 * b, -.2 * b);
    cpStar(p, const Offset(90.5, 54 - 40), 3.4 - .6 * b, .2 * b);
  });
}

final _phoneBody = Path()
  ..addRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(-18.5, -29, 37, 60),
      const Radius.circular(7),
    ),
  );
final _phoneScreen = Path()
  ..addRRect(
    RRect.fromRectAndRadius(
      const Rect.fromLTWH(-15.6, -25, 31.2, 52),
      const Radius.circular(4),
    ),
  );
final _duskFill = cpDown(
  -25,
  27,
  const Color(0xFF7C6BE0),
  const Color(0xFFFFA9C4),
);
final _dawnFill = cpDown(
  -25,
  27,
  const Color(0xFF63C7F5),
  const Color(0xFFFFE3A3),
);

/// Miles apart, one heart going back and forth.
void coupleFar(Canvas c, double t) {
  final b = cpWave(t);
  cpSticker(c, (p) {
    for (final girl in [true, false]) {
      final s = girl ? -1.0 : 1.0;
      p.at(Offset(50 + 24.5 * s, 46 + b * s * .8), () {
        p.shape(
          _phoneBody,
          cpFill(girl ? const Color(0xFFFF8FB4) : const Color(0xFF3AA0A8)),
          line: girl ? cpPinkLine : _tealLine,
        );
        if (p.ink) {
          c.drawPath(_phoneScreen, girl ? _duskFill : _dawnFill);
          c.save();
          c.clipPath(_phoneScreen);
          p.at(
            const Offset(0, 14),
            () => girl ? cpGirlBody(p) : cpBoyBody(p),
            sx: .8,
          );
          c.restore();
          c.drawLine(
            const Offset(-4, -26.6),
            const Offset(4, -26.6),
            cpStroke(const Color(0xB3FFFFFF), 1.5),
          );
          c.drawCircle(
            const Offset(0, 28.9),
            1.2,
            cpFill(const Color(0xB3FFFFFF)),
          );
        }
        p.at(
          Offset(0, -1 + .5 * b),
          () {
            cpHead(
              p,
              girl: girl,
              look: girl ? CpLook.open : CpLook.happy,
              lips: girl ? CpLips.smile : CpLips.open,
              turn: -.5 * s,
              gaze: Offset(-s, 0),
              blink: girl ? cpBlink(t) : 0,
              flowers: -1,
            );
          },
          turn: .05 * b,
          sx: .74,
        );
      }, turn: .07 * s);
    }
    // The heart hops across and back.
    final x = cpWave(t);
    cpHeart(
      p,
      Offset(50 + 6 * x, 66 - 4 * cpWave(t, 2).abs()),
      8 + .9 * cpEase(t, 2),
      turn: .15 * x,
    );
    cpFloaty(p, t, const Offset(50, 14), 3.4, .5, rise: 4);
  });
}

const coupleStickers = <Sticker>[
  Sticker.drawn('cp_kiss', 'உம்மா!', Color(0xFFF23B5C), [
    'umma',
    'kiss',
    'mwah',
    'உம்மா',
  ], coupleKiss),
  Sticker.drawn('cp_hug', 'TIGHT HUG', Color(0xFFF5548C), [
    'hug',
    'hugs',
    'tight',
    'cuddle',
  ], coupleHug),
  Sticker.drawn('cp_blanket', 'SO COZY', Color(0xFF8463DC), [
    'cozy',
    'cosy',
    'blanket',
    'cold',
    'snuggle',
  ], coupleBlanket),
  Sticker.drawn('cp_coffee', 'ஒரு காபி?', Color(0xFF9A5B32), [
    'coffee',
    'kaapi',
    'date',
    'காபி',
  ], coupleCoffee),
  Sticker.drawn('cp_piggyback', 'HOP ON!', Color(0xFF1FB0A2), [
    'ride',
    'piggyback',
    'fun',
    'carry',
  ], couplePiggyback),
  Sticker.drawn('cp_forehead', 'ONLY YOU', Color(0xFFF5548C), [
    'only',
    'mine',
    'always',
    'forever',
  ], coupleForehead),
  Sticker.drawn('cp_rose', 'FOR YOU', Color(0xFFF23B5C), [
    'rose',
    'gift',
    'flower',
    'propose',
    'shy',
  ], coupleRose),
  Sticker.drawn('cp_sorry', 'माफ़ कर दो', Color(0xFF1FB0A2), [
    'sorry',
    'maaf',
    'angry',
    'forgive',
    'माफ़',
  ], coupleSorry),
  Sticker.drawn('cp_sleep', 'GOOD NIGHT', Color(0xFFF7A62B), [
    'night',
    'goodnight',
    'gn',
    'sleep',
    'sleepy',
  ], coupleSleep),
  Sticker.drawn('cp_far', 'MISS YOU', Color(0xFF7C6BE0), [
    'miss',
    'missing',
    'far',
    'call',
  ], coupleFar),
];
