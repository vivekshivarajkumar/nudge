import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../sticker_data.dart';

/// Malli the cream bunny (one folded ear, marigold behind the other) and
/// Laddu the honey bear (heart muzzle, teal scarf). Original characters.
const bunnyBearStickers = <Sticker>[
  Sticker.drawn('bb_hug', 'BIG HUG', Color(0xFFFF7FA5), [
    'hug',
    'hugs',
    'cuddle',
    'squish',
  ], bbHug),
  Sticker.drawn('bb_kiss', 'NOSE KISS', Color(0xFFF4607F), [
    'kiss',
    'mwah',
    'muah',
    'mutham',
  ], bbKiss),
  Sticker.drawn('bb_lift', 'मेरी जान', Color(0xFFE8843C), [
    'jaan',
    'meri jaan',
    'baby',
    'darling',
  ], bbLift),
  Sticker.drawn('bb_throw', 'CATCH LOVE', Color(0xFFFF6B8E), [
    'love you',
    'love',
    'catch',
    'ily',
  ], bbThrow),
  Sticker.drawn('bb_umbrella', 'STAY CLOSE', Color(0xFF4FA3DC), [
    'rain',
    'umbrella',
    'mazhai',
    'together',
  ], bbUmbrella),
  Sticker.drawn('bb_peek', 'PEEKABOO', Color(0xFFE59A3C), [
    'peek',
    'peekaboo',
    'where',
    'boo',
  ], bbPeek),
  Sticker.drawn('bb_heart', 'FOR YOU', Color(0xFFF0506E), [
    'for you',
    'gift',
    'heart',
    'yours',
  ], bbHeart),
  Sticker.drawn('bb_sorry', 'मान जाओ', Color(0xFFA584E8), [
    'sorry',
    'please',
    'maaf',
    'angry',
    'maan jao',
  ], bbSorry),
  Sticker.drawn('bb_sleep', 'GOOD NIGHT', Color(0xFF7C86E0), [
    'night',
    'good night',
    'sleep',
    'gn',
  ], bbSleep),
  Sticker.drawn('bb_miss', 'MISS YOU', Color(0xFF6C8FE0), [
    'miss',
    'miss you',
    'missing',
    'lonely',
  ], bbMiss),
  Sticker.drawn('bb_dance', 'ஆடலாமா', Color(0xFF2FAE9F), [
    'dance',
    'party',
    'aadalaama',
    'happy',
  ], bbDance),
  Sticker.drawn('bb_sweet', 'EAT, BABY', Color(0xFFF08A24), [
    'laddu',
    'sweet',
    'eat',
    'saptiya',
    'khana',
  ], bbSweet),
];

// ---------------------------------------------------------------- palette

/// Light, base, shade and contour of one material.
class BbTone {
  final Color light, base, dark, line;
  const BbTone(this.light, this.base, this.dark, this.line);
}

const bbCream = BbTone(
  Color(0xFFFFFDF8),
  Color(0xFFFFF3E0),
  Color(0xFFF6D3B4),
  Color(0xFFC8946F),
);
const bbHoney = BbTone(
  Color(0xFFF5C489),
  Color(0xFFE2A05C),
  Color(0xFFC07B3C),
  Color(0xFF8A5227),
);
const bbTeal = BbTone(
  Color(0xFF6FDCCB),
  Color(0xFF35B5A6),
  Color(0xFF1E8C84),
  Color(0xFF14665F),
);
const bbRose = BbTone(
  Color(0xFFFF9DB2),
  Color(0xFFFB5777),
  Color(0xFFDD2F58),
  Color(0xFFAE1E44),
);
const bbBlush = BbTone(
  Color(0xFFFFD3DD),
  Color(0xFFFF9DB6),
  Color(0xFFF57A9B),
  Color(0xFFCB5277),
);
const bbSaffron = BbTone(
  Color(0xFFFFD36B),
  Color(0xFFFFA629),
  Color(0xFFEE7F12),
  Color(0xFFB9590B),
);
const bbMoon = BbTone(
  Color(0xFFFFF9D6),
  Color(0xFFFFE58C),
  Color(0xFFF8C553),
  Color(0xFFD79C33),
);
const bbRain = BbTone(
  Color(0xFFBFE6FF),
  Color(0xFF6CC0F5),
  Color(0xFF3F97DC),
  Color(0xFF2C74B4),
);
const bbInk = Color(0xFF43261F);
const bbPink = Color(0xFFFF8FA6);

// -------------------------------------------------------------------- pen

/// Draws a scene three times: soft shadow, white die-cut edge, then colour.
class BbPen {
  final Canvas c;
  final int pass;
  double _k = 1;
  BbPen(this.c, this.pass);

  static void sticker(Canvas c, void Function(BbPen) scene) {
    c.saveLayer(
      const Rect.fromLTWH(0, 0, 100, 100),
      Paint()
        ..color = const Color(0x40000000)
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: .9,
          sigmaY: .9,
          tileMode: TileMode.decal,
        ),
    );
    c.translate(0, 1.3);
    scene(BbPen(c, 0));
    c.restore();
    scene(BbPen(c, 1));
    scene(BbPen(c, 2));
  }

  /// Runs [draw] with the origin moved to ([x], [y]).
  void at(
    double x,
    double y,
    VoidCallback draw, {
    double turn = 0,
    double sx = 1,
    double sy = 1,
  }) {
    final k = _k;
    _k *= sqrt((sx * sy).abs());
    c.save();
    c.translate(x, y);
    if (turn != 0) c.rotate(turn);
    c.scale(sx, sy);
    draw();
    c.restore();
    _k = k;
  }

  /// One solid piece. [rim] is the contour if it differs from [path].
  void shape(
    Path path,
    BbTone tone, {
    Path? rim,
    double line = 1.15,
    double edge = 3.8,
    Shader? shader,
  }) {
    if (pass < 2) {
      final color = pass == 0 ? const Color(0xFF5A2A35) : Colors.white;
      c.drawPath(path, Paint()..color = color);
      c.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = edge * 2 / _k,
      );
      return;
    }
    final b = path.getBounds();
    c.drawPath(
      path,
      Paint()
        ..shader =
            shader ??
            ui.Gradient.radial(
              Offset(b.left + b.width * .36, b.top + b.height * .26),
              b.longestSide * .78,
              [tone.light, tone.base, tone.dark],
              const [0, .52, 1],
            ),
    );
    if (line > 0) {
      c.drawPath(rim ?? path, bbStroke(tone.line, line / _k));
    }
  }

  /// Surface detail, only in the colour pass.
  void detail(void Function(Canvas c) draw) {
    if (pass == 2) draw(c);
  }
}

Paint bbStroke(Color color, double w) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round
  ..strokeWidth = w;

Paint bbFill(Color color) => Paint()..color = color;

Rect bbOval(double x, double y, double rx, double ry) =>
    Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2);

/// A path mirrored in x = 0 from its right half, top to bottom.
Path bbMirror(double top, List<List<double>> cubics) {
  final p = Path()..moveTo(0, top);
  for (final q in cubics) {
    p.cubicTo(q[0], q[1], q[2], q[3], q[4], q[5]);
  }
  for (var i = cubics.length - 1; i >= 0; i--) {
    final q = cubics[i];
    final (ex, ey) = i == 0 ? (0.0, top) : (cubics[i - 1][4], cubics[i - 1][5]);
    p.cubicTo(-q[2], q[3], -q[0], q[1], -ex, ey);
  }
  return p..close();
}

final bbHeadPath = bbMirror(-52, [
  [13, -52, 21.5, -44, 23, -31.5],
  [24.3, -20, 14, -15.5, 0, -15.5],
]);
final _bodyPath = bbMirror(-27, [
  [10, -27, 16.5, -14, 16.5, -7.5],
  [16.5, -1, 10, 0, 0, 0],
]);
final bbHeartPath = bbMirror(-.45, [
  [.3, -1.05, 1.05, -.95, 1.05, -.3],
  [1.05, .25, .35, .62, 0, .95],
]);

/// Tapered tube along a curve. The rim leaves the root open so that limbs
/// melt into the body.
({Path fill, Path rim}) bbTube(
  Offset a,
  Offset ctrl,
  Offset b,
  double ra,
  double rb, {
  double bulge = 0,
}) {
  const n = 14;
  final left = <Offset>[], right = <Offset>[];
  for (var i = 0; i <= n; i++) {
    final u = i / n, v = 1 - u;
    final o = a * (v * v) + ctrl * (2 * u * v) + b * (u * u);
    var d = (ctrl - a) * v + (b - ctrl) * u;
    if (d.distance < .001) d = b - a;
    d = d / d.distance;
    final r = ra + (rb - ra) * u + bulge * sin(pi * u);
    final normal = Offset(-d.dy, d.dx) * r;
    left.add(o + normal);
    right.add(o - normal);
  }
  List<Offset> cap(Offset o, Offset from) => [
    for (var i = 1; i < 10; i++)
      o +
          Offset(
            from.dx * cos(-pi * i / 10) - from.dy * sin(-pi * i / 10),
            from.dx * sin(-pi * i / 10) + from.dy * cos(-pi * i / 10),
          ),
  ];
  final open = [...left, ...cap(b, left.last - b), ...right.reversed];
  return (
    fill: Path()..addPolygon([...open, ...cap(a, right.first - a)], true),
    rim: Path()..addPolygon(open.sublist(2, open.length - 2), false),
  );
}

// ------------------------------------------------------------- characters

enum BbEye { open, bored, happy, closed, wink, puppy, love, squeeze, cross }

enum BbLips { cat, big, yum, flat, laugh, kiss, pout, sad, sleep, chew }

enum BbFeet { stand, sit, dangle, none }

typedef BbReach = (Offset shoulder, Offset elbow, Offset hand);

double bbBlink(double t, [double at = .55]) =>
    exp(-pow((t - at) / .035, 2).toDouble());

void bbLimb(
  BbPen p,
  BbTone tone,
  Offset a,
  Offset ctrl,
  Offset b, {
  double r = 4.6,
}) {
  final tube = bbTube(a, ctrl, b, r, r * .98);
  p.shape(
    tube.fill,
    tone,
    rim: tube.rim,
    shader: ui.Gradient.linear(
      a,
      b,
      [tone.base.withValues(alpha: 0), tone.base, tone.light],
      const [.02, .17, 1],
    ),
  );
}

void bbFlower(BbPen p, double x, double y, double r, double spin) {
  p.at(
    x,
    y,
    () {
      final ring = Path();
      for (var i = 0; i < 9; i++) {
        final a = i * 2 * pi / 9;
        final d = Path()..addOval(bbOval(cos(a) * .72, sin(a) * .72, .4, .4));
        ring.addPath(d, Offset.zero);
      }
      p.shape(
        Path()..addOval(bbOval(0, 0, .95, .95)),
        bbSaffron,
        line: 0,
        edge: 3,
      );
      p.detail((c) {
        c.drawPath(ring, bbStroke(bbSaffron.line, .28));
        c.drawPath(ring, bbFill(bbSaffron.base));
        c.drawCircle(Offset.zero, .68, bbFill(bbSaffron.dark));
        for (var i = 0; i < 7; i++) {
          final a = i * 2 * pi / 7 + .3;
          c.drawCircle(
            Offset(cos(a) * .4, sin(a) * .4),
            .27,
            bbFill(bbSaffron.light),
          );
        }
        c.drawCircle(Offset.zero, .28, bbFill(bbSaffron.base));
      });
    },
    turn: spin,
    sx: r,
    sy: r,
  );
}

/// Draws one of the pair standing at ([x], [y]). Local space: feet at y = 0,
/// top of the head at y = -52.
void bbPal(
  BbPen p,
  double x,
  double y, {
  required bool bear,
  double s = 1,
  double lean = 0,
  double squash = 0,
  double tilt = 0,
  Offset head = Offset.zero,
  double turn = 0,
  double nod = 0,
  BbEye eyes = BbEye.open,
  BbLips lips = BbLips.cat,
  double blink = 0,
  double puff = 0,
  double profile = 0,
  BbFeet feet = BbFeet.stand,
  double kick = 0,
  double flop = 0,
  List<BbReach> under = const [],
  List<BbReach> arms = const [],

  /// Drawn over the head, in the head's own space (glasses, tears).
  VoidCallback? over,
}) {
  final tone = bear ? bbHoney : bbCream;
  p.at(
    x,
    y,
    () {
      // Tail, body and feet.
      if (feet != BbFeet.none) {
        if (!bear) {
          p.shape(Path()..addOval(bbOval(-15.5, -7, 4.4, 4.2)), tone);
        }
        void foot(double side) {
          final up = max(0.0, kick * side);
          switch (feet) {
            case BbFeet.stand:
              p.shape(
                Path()..addOval(
                  bbOval(side * (8 + up * 5), -2.4 - up * 5, 6.2, 4.2),
                ),
                tone,
              );
            case BbFeet.dangle:
              p.at(side * 7, -3, () {
                p.shape(Path()..addOval(bbOval(0, 3.4, 4.8, 6)), tone);
              }, turn: -side * .12 + kick * .35);
            case BbFeet.sit:
              p.at(side * 11.5, -4, () {
                p.shape(Path()..addOval(bbOval(0, 0, 5.6, 5.4)), tone);
                p.detail((c) {
                  final pad = bbFill(bear ? const Color(0xFFFFE2BE) : bbPink);
                  c.drawOval(bbOval(0, 1.2, 2.5, 2), pad);
                  for (final dx in [-2.4, 0.0, 2.4]) {
                    c.drawCircle(Offset(dx, -2 - (dx == 0 ? .6 : 0)), .9, pad);
                  }
                });
              }, turn: side * (.25 + kick * .12));
            case BbFeet.none:
          }
        }

        if (feet != BbFeet.sit) {
          foot(-1);
          foot(1);
        }
        p.shape(_bodyPath, tone);
        p.detail(
          (c) => c.drawOval(
            bbOval(0, -7, 9.5, 6.4),
            bbFill(
              (bear ? const Color(0xFFFFE6C4) : Colors.white).withValues(
                alpha: .75,
              ),
            ),
          ),
        );
        if (feet == BbFeet.sit) {
          foot(-1);
          foot(1);
        }
        for (final (a, e, h) in under) {
          bbLimb(p, tone, a, e, h);
        }
        if (bear) _scarf(p, flop);
      }

      // Head, turning around the neck.
      p.at(head.dx, -18 + head.dy, () {
        p.at(0, 18, () {
          if (bear) {
            for (final side in [-1.0, 1.0]) {
              p.at(side * 15.5, -46.5, () {
                p.shape(Path()..addOval(bbOval(0, 0, 6.6, 6.4)), tone);
                p.detail(
                  (c) => c.drawOval(
                    bbOval(-side * .4, .8, 3.7, 3.5),
                    bbFill(const Color(0xFFFFB79A)),
                  ),
                );
              }, turn: side * flop * .2);
            }
          } else {
            _bunnyEars(p, flop);
          }
          final skull = profile == 0
              ? bbHeadPath
              : Path.combine(
                  PathOperation.union,
                  bbHeadPath,
                  Path()..addOval(bbOval(profile * 20.5, -26, 6.6, 5.6)),
                );
          p.shape(skull, tone);
          p.detail((c) {
            // Gloss on the forehead.
            c.save();
            c.translate(-11.5, -45);
            c.rotate(-.55);
            c.drawOval(
              bbOval(0, 0, 4.6, 2.1),
              bbFill(Colors.white.withValues(alpha: bear ? .5 : .95)),
            );
            c.restore();
            c.save();
            c.clipPath(skull);
            if (profile == 0) {
              _face(c, bear, eyes, lips, turn, nod, blink, puff);
            } else {
              _sideFace(c, bear, profile, eyes, blink);
            }
            c.restore();
            if (profile != 0) {
              c.drawOval(
                bbOval(profile * 25.6, -28.4, 2.3, 2),
                bbFill(bear ? bbInk : const Color(0xFFF2688A)),
              );
            }
          });
          if (!bear) bbFlower(p, -13.5, -46.5, 5, flop * .4);
          over?.call();
        });
      }, turn: tilt);
      for (final (a, e, h) in arms) {
        bbLimb(p, tone, a, e, h);
      }
    },
    turn: lean,
    sx: s * (1 + squash),
    sy: s * (1 - squash),
  );
}

void _bunnyEars(BbPen p, double flop) {
  // Upright ear with a soft bend.
  p.at(-8.5, -46, () {
    final ear = bbTube(
      const Offset(0, 3),
      const Offset(-1, -12),
      const Offset(-5, -18),
      4.6,
      4.4,
      bulge: 1.5,
    );
    p.shape(ear.fill, bbCream);
    p.detail((c) {
      final inner = bbTube(
        const Offset(0, 0),
        const Offset(-1, -11),
        const Offset(-4.6, -16.5),
        2,
        1.8,
        bulge: 1,
      );
      c.drawPath(inner.fill, bbFill(const Color(0xFFFFB9C6)));
    });
  }, turn: -.08 + flop * .16);
  // Folded ear: a short stem and a flap tumbling over it.
  p.at(9.5, -46, () {
    final stem = bbTube(
      const Offset(0, 3),
      const Offset(1, -6),
      const Offset(3, -10),
      4.6,
      5.2,
    );
    p.shape(stem.fill, bbCream);
    p.detail((c) {
      final inner = bbTube(
        const Offset(0, 0),
        const Offset(.6, -4),
        const Offset(1.4, -7),
        2.2,
        2.4,
      );
      c.drawPath(inner.fill, bbFill(const Color(0xFFFFB9C6)));
    });
    p.at(3.4, -10.6, () {
      final flap = bbTube(
        Offset.zero,
        const Offset(8, -2),
        const Offset(11.5, 7.5),
        4.8,
        4.4,
        bulge: 1.2,
      );
      p.shape(flap.fill, bbCream);
    }, turn: flop * .3);
  }, turn: .1 + flop * .1);
}

void _scarf(BbPen p, double flop) {
  p.at(8, -13.5, () {
    final end = bbTube(
      Offset.zero,
      const Offset(1, 4),
      const Offset(2, 8.5),
      2.6,
      3.4,
    );
    p.shape(end.fill, bbTeal);
    p.detail(
      (c) => c.drawLine(
        const Offset(-1, 7.4),
        const Offset(4.6, 6.8),
        bbStroke(const Color(0xFFFFF0C9), 1.3),
      ),
    );
  }, turn: -.1 + flop * .25);
  final band = bbTube(
    const Offset(-13.5, -18),
    const Offset(0, -8.5),
    const Offset(13.5, -18),
    3.4,
    3.4,
  );
  p.shape(band.fill, bbTeal);
}

void _face(
  Canvas c,
  bool bear,
  BbEye eyes,
  BbLips lips,
  double turn,
  double nod,
  double blink,
  double puff,
) {
  double fx(double x) => x * (1 - .14 * turn.abs()) + turn * 8.5;
  final y = nod * 3;
  final line = bbStroke(bbInk, 1.55);

  for (final side in [-1.0, 1.0]) {
    c.drawOval(
      bbOval(fx(side * 15.8), -23.6 + y, 4.3 + puff, 2.9 + puff),
      Paint()
        ..shader = ui.Gradient.radial(
          Offset(fx(side * 15.8), -23.6 + y),
          4.6 + puff,
          [
            bear ? const Color(0xFFFF7468) : const Color(0xFFFF8BA0),
            (bear ? const Color(0xFFFF7468) : const Color(0xFFFF8BA0))
                .withValues(alpha: .25),
          ],
        ),
    );
  }

  if (bear) {
    c.save();
    c.translate(fx(0) + turn, -22.8 + y);
    c.scale(9.2, 7);
    c.drawPath(
      bbHeartPath,
      Paint()
        ..shader = ui.Gradient.radial(const Offset(-.2, -.4), 1.5, const [
          Color(0xFFFFFAEE),
          Color(0xFFFFE2BD),
        ]),
    );
    c.restore();
  }

  for (final side in [-1.0, 1.0]) {
    _drawEye(c, fx(side * 11), -29.6 + y, side, eyes, blink, line);
  }

  // Nose and mouth.
  final mx = fx(0) + turn * 1.4, ny = (bear ? -26.4 : -26.2) + y;
  if (bear) {
    c.drawOval(bbOval(mx, ny, 2.9, 2.1), bbFill(bbInk));
    c.drawOval(bbOval(mx - .8, ny - .8, .9, .5), bbFill(Colors.white70));
  } else {
    c.drawPath(
      Path()
        ..moveTo(mx - 1.9, ny - .9)
        ..quadraticBezierTo(mx, ny - 1.9, mx + 1.9, ny - .9)
        ..quadraticBezierTo(mx + 1.6, ny + 1, mx, ny + 1.4)
        ..quadraticBezierTo(mx - 1.6, ny + 1, mx - 1.9, ny - .9),
      bbFill(const Color(0xFFF2688A)),
    );
  }
  final my = ny + (bear ? 2.1 : 1.6);
  switch (lips) {
    case BbLips.cat:
      c.drawPath(
        Path()
          ..moveTo(mx - 3.6, my + .5)
          ..quadraticBezierTo(mx - 2.2, my + 3, mx, my + .7)
          ..quadraticBezierTo(mx + 2.2, my + 3, mx + 3.6, my + .5),
        line..strokeWidth = 1.35,
      );
    case BbLips.laugh:
    case BbLips.chew:
      final h = lips == BbLips.laugh ? 6.2 : 4.6;
      final m = Path()
        ..moveTo(mx - 4.1, my + .3)
        ..quadraticBezierTo(mx, my + 1.7, mx + 4.1, my + .3)
        ..cubicTo(mx + 4.4, my + h, mx - 4.4, my + h, mx - 4.1, my + .3)
        ..close();
      c.drawPath(m, bbFill(const Color(0xFF8E2A3A)));
      c.save();
      c.clipPath(m);
      c.drawOval(bbOval(mx, my + h * .8, 2.8, 1.9), bbFill(bbPink));
      c.restore();
      c.drawPath(m, line..strokeWidth = 1.1);
    case BbLips.big:
      final m = Path()
        ..moveTo(mx - 6.4, my + .2)
        ..quadraticBezierTo(mx, my + 1.8, mx + 6.4, my + .2)
        ..cubicTo(mx + 6.4, my + 9.4, mx - 6.4, my + 9.4, mx - 6.4, my + .2)
        ..close();
      c.drawPath(m, bbFill(const Color(0xFF8E2A3A)));
      c.save();
      c.clipPath(m);
      c.drawOval(bbOval(mx, my + 6.6, 4.4, 2.6), bbFill(bbPink));
      c.restore();
      c.drawPath(m, line..strokeWidth = 1.1);
    case BbLips.yum:
      c.drawPath(
        Path()
          ..moveTo(mx - 5, my + .4)
          ..quadraticBezierTo(mx, my + 5, mx + 5, my + .4),
        line..strokeWidth = 1.5,
      );
      c.drawPath(
        Path()
          ..moveTo(mx + .4, my + 2.7)
          ..cubicTo(mx + .6, my + 8, mx + 5.6, my + 6.6, mx + 4.3, my + 1.2)
          ..quadraticBezierTo(mx + 2.6, my + 2.8, mx + .4, my + 2.7),
        bbFill(const Color(0xFFFF6F8C)),
      );
    case BbLips.flat:
      c.drawLine(
        Offset(mx - 3, my + 2.2),
        Offset(mx + 3, my + 1.7),
        line..strokeWidth = 1.5,
      );
    case BbLips.kiss:
      c.drawPath(
        Path()
          ..moveTo(mx - .7, my + .6)
          ..quadraticBezierTo(mx + 2.4, my + 1, mx + .2, my + 2.2)
          ..quadraticBezierTo(mx + 2.4, my + 3.2, mx - .7, my + 3.8),
        line..strokeWidth = 1.35,
      );
    case BbLips.pout:
      c.drawPath(
        Path()
          ..moveTo(mx - 2.6, my + 2.8)
          ..quadraticBezierTo(mx, my + .2, mx + 2.6, my + 2.8),
        line..strokeWidth = 1.5,
      );
    case BbLips.sad:
      c.drawPath(
        Path()
          ..moveTo(mx - 3, my + 2.4)
          ..quadraticBezierTo(mx - 1.6, my + .4, mx, my + 1.9)
          ..quadraticBezierTo(mx + 1.6, my + .4, mx + 3, my + 2.4),
        line..strokeWidth = 1.4,
      );
    case BbLips.sleep:
      c.drawOval(
        bbOval(mx, my + 2.1, 1.5, 1.7),
        bbFill(const Color(0xFF9B3B48)),
      );
  }
}

/// The face seen from the side, looking towards [dir].
void _sideFace(Canvas c, bool bear, double dir, BbEye eyes, double blink) {
  final cheek = bear ? const Color(0xFFFF7468) : const Color(0xFFFF8BA0);
  if (bear) {
    c.save();
    c.translate(dir * 21, -23.5);
    c.rotate(dir * -.12);
    c.scale(8.6, 7.4);
    c.drawPath(bbHeartPath, bbFill(const Color(0xFFFFEFD6)));
    c.restore();
  }
  c.drawOval(
    bbOval(dir * 7, -23.4, 5.2, 3.6),
    Paint()
      ..shader = ui.Gradient.radial(Offset(dir * 7, -23.4), 5.4, [
        cheek,
        cheek.withValues(alpha: .25),
      ]),
  );
  _drawEye(c, dir * 11.5, -30.6, dir, eyes, blink, bbStroke(bbInk, 1.8));
  c.drawPath(
    Path()
      ..moveTo(dir * 23.4, -23.6)
      ..quadraticBezierTo(dir * 21, -21.6, dir * 18.6, -23.4),
    bbStroke(bbInk, 1.4),
  );
}

void _drawEye(
  Canvas c,
  double x,
  double y,
  double side,
  BbEye eyes,
  double blink,
  Paint line,
) {
  void arc(double lift) => c.drawPath(
    Path()
      ..moveTo(x - 3.5, y + 1)
      ..quadraticBezierTo(x, y + 1 - lift, x + 3.5, y + 1),
    line..strokeWidth = 1.8,
  );
  void glossy(double rx, double ry) {
    if (blink > .6) return arc(-3.4);
    c.save();
    c.translate(x, y);
    c.scale(1, 1 - blink);
    c.drawOval(
      bbOval(0, 0, rx, ry),
      Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, -ry),
          Offset(0, ry),
          const [Color(0xFF2E1713), Color(0xFF3A1E18), Color(0xFF8A5140)],
          const [0, .55, 1],
        ),
    );
    c.drawCircle(Offset(-rx * .28, -ry * .36), rx * .43, bbFill(Colors.white));
    c.drawCircle(Offset(rx * .36, ry * .34), rx * .2, bbFill(Colors.white));
    c.restore();
  }

  switch (eyes) {
    case BbEye.open:
      glossy(3.4, 4.2);
    case BbEye.bored:
      glossy(3.6, 4.2);
      if (blink > .6) return;
      c.save();
      c.clipPath(Path()..addOval(bbOval(x, y, 3.9, 4.5)));
      c.drawRect(
        Rect.fromLTRB(x - 5, y - 6, x + 5, y - .6),
        bbFill(const Color(0xFFD9944F)),
      );
      c.restore();
      c.drawLine(
        Offset(x - 4.2, y - .6),
        Offset(x + 4.2, y - .6),
        line..strokeWidth = 1.7,
      );
    case BbEye.happy:
      arc(6.4);
    case BbEye.closed:
      arc(-4.6);
    case BbEye.wink:
      side < 0 ? glossy(3.4, 4.2) : arc(6.4);
    case BbEye.puppy:
      glossy(4.3, 5);
      c.drawPath(
        Path()
          ..moveTo(x - side * 2.4, y - 9)
          ..quadraticBezierTo(x + side * .6, y - 8.8, x + side * 3, y - 6.6),
        line..strokeWidth = 1.4,
      );
    case BbEye.love:
      c.save();
      c.translate(x, y);
      final k = 4.4 * (1 - blink * .25);
      c.scale(k);
      c.drawPath(bbHeartPath, bbFill(const Color(0xFFF23B64)));
      c.drawOval(bbOval(-.45, -.4, .22, .17), bbFill(Colors.white));
      c.restore();
    case BbEye.squeeze:
      c.drawPath(
        Path()
          ..moveTo(x + side * 2.6, y - 2.4)
          ..lineTo(x - side * 2.4, y + .4)
          ..lineTo(x + side * 2.6, y + 2.8),
        line..strokeWidth = 1.8,
      );
    case BbEye.cross:
      glossy(3.3, 3.9);
      c.drawLine(
        Offset(x + side * 3.4, y - 7),
        Offset(x - side * 2.6, y - 5.2),
        line..strokeWidth = 1.7,
      );
  }
}

// ------------------------------------------------------------------ props

void bbHeartShape(
  BbPen p,
  double x,
  double y,
  double r, {
  double turn = 0,
  BbTone tone = bbRose,
  double edge = 3,
  double line = .9,
}) {
  if (r < .4) return;
  p.at(
    x,
    y,
    () {
      p.shape(bbHeartPath, tone, line: line, edge: edge);
      p.detail((c) {
        c.save();
        c.translate(-.52, -.42);
        c.rotate(-.6);
        c.drawOval(
          bbOval(0, 0, .26, .15),
          bbFill(Colors.white.withValues(alpha: .85)),
        );
        c.restore();
      });
    },
    turn: turn,
    sx: r,
    sy: r,
  );
}

/// Hearts that swell, drift up and vanish. Each is (x, y, phase, radius).
void bbFloating(
  BbPen p,
  double t,
  List<(double, double, double, double)> hearts, {
  double rise = 9,
}) {
  for (final (i, (x, y, phase, r)) in hearts.indexed) {
    final u = (t + phase) % 1;
    final k = pow(sin(pi * u), .6).toDouble();
    bbHeartShape(
      p,
      x + sin(u * 2 * pi) * 1.2,
      y - rise * (u - .5),
      r * k,
      turn: sin(u * 2 * pi + i) * .2,
      tone: i.isEven ? bbRose : bbBlush,
      edge: 2.8 * k,
    );
  }
}

double bbWave(double t, [double n = 1, double shift = 0]) =>
    sin(2 * pi * (n * t + shift));

/// 0 at t = 0, 1 in the middle of each of [n] beats.
double bbBeat(double t, [int n = 1]) => (1 - cos(2 * pi * n * t)) / 2;

// ----------------------------------------------------------------- scenes

void bbHug(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final q = bbBeat(t, 2), w = bbWave(t);
  bbPal(
    p,
    68 - q * 1.6,
    78,
    bear: true,
    s: .94,
    squash: q * .035,
    lean: -.05,
    tilt: -.12 - q * .03,
    turn: .05,
    eyes: BbEye.happy,
    lips: BbLips.laugh,
    flop: w * .6,
  );
  bbPal(
    p,
    31 + q * 1.6,
    78,
    bear: false,
    s: .9,
    squash: q * .035,
    lean: .06,
    tilt: .14 + q * .03,
    turn: .15,
    eyes: BbEye.happy,
    flop: w,
  );
  bbLimb(
    p,
    bbCream,
    Offset(38 + q, 64),
    Offset(48, 71 - q),
    Offset(61 - q, 65),
  );
  bbLimb(
    p,
    bbHoney,
    Offset(62 - q, 70),
    Offset(46, 78),
    Offset(28 + q, 70.5),
    r: 4.8,
  );
  bbHeartShape(p, 51, 17 - q * 1.5, 7.4 + q * 1.4, turn: w * .12);
  bbFloating(p, t, [(85, 21, .5, 4.2), (68, 17, .15, 3)], rise: 7);
});

void bbKiss(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  // Noses rub softly from side to side.
  final q = bbBeat(t, 2), w = bbWave(t);
  bbPal(
    p,
    73.4,
    78,
    bear: true,
    s: .84,
    squash: q * .015,
    lean: -.03 + w * .015,
    tilt: w * .05,
    profile: -1,
    eyes: BbEye.closed,
    flop: w * .6,
  );
  bbPal(
    p,
    26.6,
    78,
    bear: false,
    s: .84,
    squash: q * .015,
    lean: .03 + w * .015,
    tilt: w * .05,
    profile: 1,
    eyes: BbEye.closed,
    flop: w,
  );
  bbLimb(
    p,
    bbCream,
    const Offset(33, 67),
    Offset(41, 71 + q),
    Offset(49, 68 - q),
  );
  bbLimb(
    p,
    bbHoney,
    const Offset(67, 67),
    Offset(60, 72 + q),
    Offset(52, 69 - q),
  );
  bbHeartShape(p, 50, 36 - q * 1.5, 7.6 + q * 1.4, turn: w * .12);
  bbFloating(p, t, [(50, 17, .5, 4.6), (62, 20, .1, 3.4)], rise: 9);
});

void bbLift(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  // A bouncy princess carry: the bunny lies across the bear's two arms.
  final q = bbBeat(t, 2), w = bbWave(t);
  bbPal(
    p,
    64,
    78,
    bear: true,
    s: .88,
    squash: .02 - q * .04,
    head: Offset(0, -9.5 - q),
    tilt: -.1 + w * .03,
    turn: -.3,
    eyes: BbEye.happy,
    lips: BbLips.laugh,
    flop: w * .6,
  );
  p.at(0, -q * 3, () {
    // Two short plump arms reach under her.
    for (final side in [-1.0, 1.0]) {
      bbLimb(
        p,
        bbHoney,
        Offset(61 + side * 7, 72),
        Offset(61 + side * 13, 78),
        Offset(60.5 + side * 17, 72),
        r: 5.2,
      );
    }
    // Legs kicking over the far arm, then the body.
    for (final (x, y, kick) in [(87.0, 58.0, w), (84.0, 68.0, -w)]) {
      final leg = bbTube(
        const Offset(68, 64),
        Offset(x - 8, y + 1),
        Offset(x, y + kick * 2),
        5.6,
        5,
      );
      p.shape(leg.fill, bbCream, rim: leg.rim);
    }
    final body = bbTube(
      const Offset(34, 59),
      const Offset(52, 71),
      const Offset(68, 63.5),
      8,
      8,
      bulge: 1,
    );
    p.shape(body.fill, bbCream);
    bbPal(
      p,
      29,
      69,
      bear: false,
      s: .78,
      tilt: .1 - w * .03,
      turn: .25,
      lips: BbLips.laugh,
      blink: bbBlink(t),
      feet: BbFeet.none,
      flop: w * 1.2,
    );
    bbLimb(
      p,
      bbCream,
      const Offset(33, 62),
      const Offset(20, 70),
      Offset(11.5, 58 - w * 2),
      r: 4,
    );
    // Paws curl over the bunny's back and knees.
    for (final (x, y, lean) in [(43.0, 69.5, .35), (77.5, 67.5, -.35)]) {
      p.at(x, y, () {
        p.shape(Path()..addOval(bbOval(0, 0, 5.4, 6)), bbHoney);
        p.detail((c) {
          for (final dx in [-1.6, 1.6]) {
            c.drawLine(
              Offset(dx, -4.6),
              Offset(dx, -2.2),
              bbStroke(bbHoney.line, .9),
            );
          }
        });
      }, turn: lean);
    }
  });
  bbFloating(p, t, [(50, 18, .5, 5), (87, 22, .1, 3.8)], rise: 8);
});

void bbThrow(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), q = bbBeat(t, 2);
  bbPal(
    p,
    72,
    78,
    bear: true,
    s: .84,
    squash: q * .03,
    lean: .02 + q * .03,
    turn: -.3,
    eyes: BbEye.love,
    lips: BbLips.laugh,
    blink: q,
    flop: w * .6,
    arms: [
      (const Offset(-12, -14), const Offset(-18, -13), Offset(-21, -19 - q)),
      (const Offset(12, -14), const Offset(18, -13), Offset(20, -19 - q)),
    ],
  );
  bbPal(
    p,
    28,
    78,
    bear: false,
    s: .86,
    lean: -.01 + q * .06,
    squash: -q * .02,
    tilt: .04,
    turn: .5,
    eyes: BbEye.wink,
    lips: BbLips.laugh,
    flop: w,
    arms: [
      (const Offset(-11, -14), const Offset(-15, -9), const Offset(-13, -4)),
      (const Offset(12, -15), const Offset(19, -15), Offset(22, -22 + q * 6)),
    ],
  );
  for (var i = 0; i < 3; i++) {
    final u = (t + .12 + i / 3) % 1;
    final k = min(1.0, min(u / .14, (1 - u) / .12));
    bbHeartShape(
      p,
      43 + 36 * u,
      46 - 12 * u - 92 * u * (1 - u),
      (4 + i * .6) * k,
      turn: -.3 + u * .8,
      tone: i == 1 ? bbBlush : bbRose,
      edge: 2.8 * k,
    );
  }
});

void bbUmbrella(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), q = bbBeat(t, 2);
  p.at(
    50,
    78.5,
    () {
      // Handle behind the pair.
      final pole = bbTube(
        const Offset(0, -60),
        const Offset(0, -30),
        const Offset(0, -8),
        1.3,
        1.3,
      );
      p.shape(pole.fill, bbSaffron, line: .9);
      bbPal(
        p,
        20.5,
        0,
        bear: true,
        s: .82,
        squash: q * .025,
        tilt: -.1,
        turn: -.1,
        eyes: BbEye.happy,
        flop: w * .6,
      );
      bbPal(
        p,
        -19.5,
        0,
        bear: false,
        s: .8,
        squash: .025 - q * .025,
        tilt: .1,
        turn: .4,
        blink: bbBlink(t),
        flop: w * .7,
        arms: [
          (const Offset(11, -13), const Offset(15, -8), const Offset(20, -9)),
        ],
      );
      bbLimb(
        p,
        bbHoney,
        const Offset(10, -11),
        const Offset(6, -7),
        const Offset(0, -12),
        r: 4,
      );
      // Canopy in front, hiding the ear tips.
      final dome = Path()
        ..moveTo(-43, -44)
        ..cubicTo(-41, -62, -22, -71, 0, -71)
        ..cubicTo(22, -71, 41, -62, 43, -44);
      for (var i = 0; i < 4; i++) {
        final x = 43 - 21.5 * i;
        dome.quadraticBezierTo(x - 10.75, -51, x - 21.5, -44);
      }
      dome.close();
      p.shape(Path()..addOval(bbOval(0, -71.5, 1.8, 2)), bbSaffron);
      p.shape(dome, bbRose);
      p.detail((c) {
        c.save();
        c.clipPath(dome);
        final band = bbFill(const Color(0x55FFE3E8));
        c.drawPath(
          Path()
            ..moveTo(0, -71)
            ..quadraticBezierTo(-20, -62, -21.5, -44)
            ..lineTo(0, -44)
            ..close(),
          band,
        );
        c.drawPath(
          Path()
            ..moveTo(0, -71)
            ..quadraticBezierTo(38, -66, 43, -44)
            ..lineTo(21.5, -44)
            ..quadraticBezierTo(20, -62, 0, -71),
          band,
        );
        c.restore();
        c.save();
        c.translate(-27, -59);
        c.rotate(-.5);
        c.drawOval(bbOval(0, 0, 5, 1.6), bbFill(Colors.white70));
        c.restore();
      });
    },
    turn: w * .02,
    sx: .97,
    sy: .97,
  );
  for (final (x, y, phase) in [
    (7.5, 52.0, 0.35),
    (92.5, 50.0, 0.0),
    (8.0, 62.0, 0.85),
    (92.0, 64.0, 0.6),
  ]) {
    final u = (t + phase) % 1, k = pow(sin(pi * u), .5).toDouble();
    if (k < .1) continue;
    p.at(
      x,
      y - 6 + 14 * u,
      () {
        p.shape(
          Path()
            ..moveTo(0, -3.8)
            ..cubicTo(1, -1.6, 2.4, -.4, 2.4, 1.2)
            ..cubicTo(2.4, 4, -2.4, 4, -2.4, 1.2)
            ..cubicTo(-2.4, -.4, -1, -1.6, 0, -3.8),
          bbRain,
          line: .8,
          edge: 2 * k,
        );
      },
      sx: k,
      sy: k,
    );
  }
});

void bbPeek(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), q = bbBeat(t);
  // The bunny ducks behind the bear and pops out again.
  bbPal(
    p,
    37.7 + q * 1.5,
    77,
    bear: false,
    s: .86,
    squash: q * .07,
    lean: -.2 + q * .06,
    tilt: -.1 + q * .06,
    turn: -.5,
    lips: BbLips.laugh,
    blink: bbBlink(t, .3),
    flop: w,
  );
  bbPal(
    p,
    69,
    78,
    bear: true,
    s: .98,
    squash: bbWave(t, 2) * .012,
    tilt: .05 - q * .08,
    turn: -.5 + q * .8,
    lips: BbLips.sleep,
    blink: bbBlink(t, .82),
    flop: w * .6,
    arms: [
      (const Offset(12, -13), const Offset(13.5, -6), Offset(5, -7 + w * .6)),
      (
        const Offset(-12, -13),
        const Offset(-13.5, -6),
        Offset(-5, -7 + w * .6),
      ),
    ],
  );
  p.at(50.5 + q * 1.2, 60, () {
    p.shape(Path()..addOval(bbOval(0, 0, 5, 4)), bbCream);
    p.detail((c) {
      for (final dy in [-1.2, 1.2]) {
        c.drawLine(Offset(2, dy), Offset(4.2, dy), bbStroke(bbCream.line, .8));
      }
    });
  });
  bbFloating(p, t, [(50, 13, .5, 4.6)], rise: 6);
});

void bbHeart(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), q = bbBeat(t, 2);
  bbPal(
    p,
    26.5,
    78,
    bear: false,
    s: .84,
    squash: q * .02,
    lean: -.02,
    tilt: .06 + w * .03,
    turn: -.2,
    eyes: BbEye.puppy,
    lips: BbLips.laugh,
    blink: bbBlink(t),
    flop: w,
    arms: [
      (const Offset(-12, -13), const Offset(-19, -12), const Offset(-17, -19)),
      (const Offset(12, -13), const Offset(19, -12), const Offset(17, -19)),
    ],
  );
  bbPal(
    p,
    73.5,
    78,
    bear: true,
    s: .88,
    squash: q * .02,
    tilt: -.05 + w * .03,
    turn: .1,
    eyes: BbEye.happy,
    flop: w * .6,
  );
  bbHeartShape(
    p,
    50.5,
    63 - q,
    14.6 + q * 1.2,
    turn: -.08 + w * .04,
    line: 1.2,
  );
  bbLimb(
    p,
    bbHoney,
    const Offset(80, 66),
    const Offset(76, 75),
    Offset(63, 68 - q),
  );
  bbLimb(
    p,
    bbHoney,
    const Offset(66, 73),
    const Offset(61, 78),
    Offset(53, 75.5 - q),
    r: 4,
  );
  bbFloating(p, t, [(50, 20, .5, 5), (56, 10, .05, 3.4)], rise: 9);
});

void bbSorry(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), q = bbBeat(t, 2);
  bbPal(
    p,
    29,
    78,
    bear: false,
    s: .9,
    lean: -.02,
    tilt: -.06 - q * .02,
    turn: -.75,
    eyes: BbEye.cross,
    lips: BbLips.pout,
    blink: bbBlink(t, .4),
    puff: 1.3 + q * .5,
    flop: w * .7 + q * .4,
    arms: [
      (const Offset(13, -14), const Offset(12, -6), const Offset(-4, -9)),
      (const Offset(-13, -14), const Offset(-12, -5), const Offset(5, -7)),
    ],
  );
  bbPal(
    p,
    73,
    78,
    bear: true,
    s: .86,
    lean: -.08 + bbWave(t, 2) * .02,
    tilt: -.1,
    turn: -.45,
    nod: -.3,
    eyes: BbEye.puppy,
    lips: BbLips.sad,
    blink: bbBlink(t, .75),
    flop: w * .6,
    arms: [
      (const Offset(12, -13), const Offset(11, -2), Offset(1.6, -13 - q)),
      (const Offset(-12, -13), const Offset(-15, -2), Offset(-4.4, -13 - q)),
    ],
  );
  // A cartoon cross mark throbbing beside the bunny's ear.
  p.at(
    57,
    20,
    () {
      for (var i = 0; i < 4; i++) {
        p.at(0, 0, () {
          final vein = bbTube(
            const Offset(1.4, 5.6),
            const Offset(1.6, 1.6),
            const Offset(5.6, 1.4),
            1.15,
            1.15,
          );
          p.shape(vein.fill, bbRose, line: 0, edge: 2.6);
        }, turn: i * pi / 2);
      }
    },
    turn: .2 + w * .1,
    sx: 1 + q * .18,
    sy: 1 + q * .18,
  );
});

void bbSleep(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final q = bbBeat(t), w = bbWave(t);
  // The bear is a warm hill, breathing.
  p.at(
    62,
    78,
    () {
      p.shape(
        bbMirror(-38, [
          [18, -38, 30, -22, 30, -10],
          [30, -1, 20, 0, 0, 0],
        ]),
        bbHoney,
      );
      p.shape(Path()..addOval(bbOval(25, -4, 7, 4.6)), bbHoney);
    },
    sy: 1 + q * .05,
    sx: 1 - q * .012,
  );
  final top = 78 - 36 * (1 + q * .05);
  bbLimb(
    p,
    bbCream,
    Offset(73, top + 8),
    Offset(81, top + 10),
    Offset(83, top + 17),
    r: 4.4,
  );
  bbLimb(
    p,
    bbCream,
    Offset(63, top + 9),
    Offset(55, top + 16),
    Offset(53, top + 21),
    r: 4,
  );
  p.at(67, top + 25, () {
    bbPal(
      p,
      0,
      0,
      bear: false,
      s: .74,
      tilt: .1 + w * .02,
      turn: -.1,
      eyes: BbEye.closed,
      lips: BbLips.cat,
      feet: BbFeet.none,
      flop: w * .3,
    );
  }, turn: .1);
  bbPal(
    p,
    30,
    93 - q * .6,
    bear: true,
    s: .96,
    tilt: -.06,
    turn: .05,
    eyes: BbEye.closed,
    lips: BbLips.sleep,
    feet: BbFeet.none,
    flop: w * .2,
  );
  for (final phase in [.5, .17, .84]) {
    final u = (t + phase) % 1, k = pow(sin(pi * u), .6).toDouble();
    if (k < .15) continue;
    final r = (2.4 + 3 * u) * k;
    p.at(
      47 - 32 * u,
      34 - 24 * u,
      () {
        final z = Path()
          ..moveTo(-1, -1)
          ..lineTo(1, -1)
          ..lineTo(1, -.5)
          ..lineTo(-.1, .5)
          ..lineTo(1, .5)
          ..lineTo(1, 1)
          ..lineTo(-1, 1)
          ..lineTo(-1, .5)
          ..lineTo(.1, -.5)
          ..lineTo(-1, -.5)
          ..close();
        p.shape(
          z,
          const BbTone(
            Color(0xFF9AA6F5),
            Color(0xFF7C86E0),
            Color(0xFF6A72CF),
            Color(0xFF6A72CF),
          ),
          line: .9,
          edge: 2.4 * k,
        );
      },
      turn: -.15,
      sx: r,
      sy: r,
    );
  }
});

void bbMiss(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), q = bbBeat(t);
  p.shape(Path()..addOval(bbOval(50, 42, 34, 34)), bbMoon, line: 1);
  p.detail((c) {
    final crater = bbFill(const Color(0x40E0A23A));
    c.drawOval(bbOval(27, 32, 4.5, 4), crater);
    c.drawOval(bbOval(75, 36, 5, 4.4), crater);
    c.drawOval(bbOval(62, 14, 3.4, 2.6), crater);
    c.drawOval(bbOval(38, 15, 2.2, 1.8), crater);
  });
  bbPal(
    p,
    50,
    77,
    bear: true,
    s: 1.06,
    squash: -.01 + q * .02,
    tilt: -.06 + w * .05,
    turn: -.1,
    nod: -1.1,
    eyes: BbEye.puppy,
    lips: BbLips.sad,
    blink: bbBlink(t),
    flop: w * .5,
    feet: BbFeet.sit,
  );
  // A bunny plushie, held tight.
  p.at(50, 81, () {
    bbPal(
      p,
      0,
      0,
      bear: false,
      s: .45,
      tilt: .1 - w * .06,
      eyes: BbEye.open,
      flop: w * .4,
    );
  }, turn: w * .04);
  bbLimb(
    p,
    bbHoney,
    const Offset(37, 64),
    const Offset(35, 73),
    Offset(44, 75 - q * .6),
  );
  bbLimb(
    p,
    bbHoney,
    const Offset(63, 64),
    const Offset(65, 73),
    Offset(56, 75 - q * .6),
  );
  for (final (x, y, r, phase) in [
    (10.0, 20.0, 4.6, 0.0),
    (90.0, 16.0, 3.8, 0.4),
    (91.0, 62.0, 3.4, 0.7),
  ]) {
    final k = r * (1 + .18 * bbWave(t, 1, phase));
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final a = -pi / 2 + i * pi / 5, d = i.isEven ? 1.0 : .52;
      i == 0
          ? star.moveTo(cos(a) * d, sin(a) * d)
          : star.lineTo(cos(a) * d, sin(a) * d);
    }
    star.close();
    p.at(x, y, () => p.shape(star, bbMoon, line: .9, edge: 2.6), sx: k, sy: k);
  }
});

void bbDance(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), q = bbBeat(t, 2);
  final hop = q * 4;
  // At rest they already lean apart, mid-step.
  final sway = cos(2 * pi * t);
  bbPal(
    p,
    71.5,
    78 - hop,
    bear: true,
    s: .84,
    squash: .03 - q * .05,
    lean: sway * .075,
    tilt: sway * -.1,
    turn: -.4,
    eyes: BbEye.happy,
    lips: BbLips.laugh,
    kick: sway,
    flop: w,
    arms: [
      (const Offset(12, -15), const Offset(20, -14), Offset(20, -23 + 3 * w)),
    ],
  );
  bbPal(
    p,
    28.5,
    78 - hop,
    bear: false,
    s: .84,
    squash: .03 - q * .05,
    lean: sway * .075,
    tilt: sway * -.1,
    turn: .4,
    eyes: BbEye.happy,
    lips: BbLips.laugh,
    kick: sway,
    flop: w * 1.3,
    arms: [
      (
        const Offset(-12, -15),
        const Offset(-20, -14),
        Offset(-20, -23 - 3 * w),
      ),
    ],
  );
  final hold = Offset(50 + sway, 64 - hop - q * 2);
  bbLimb(p, bbCream, Offset(38, 66 - hop), Offset(44, 69 - hop), hold);
  bbLimb(
    p,
    bbHoney,
    Offset(62, 66 - hop),
    Offset(57, 69 - hop),
    hold + const Offset(2, 0),
  );
  _note(p, 48 + w, 15.5 - .8 * w, 1, .1 * w);
  bbFloating(p, t, [(66, 17, .3, 4)], rise: 6);
});

void _note(BbPen p, double x, double y, double s, double turn) {
  p.at(
    x,
    y,
    () {
      final note = Path()
        ..fillType = PathFillType.nonZero
        ..addOval(bbOval(-4, 5, 3, 2.4))
        ..addOval(bbOval(4.4, 3.6, 3, 2.4))
        ..addPolygon(const [
          Offset(-2.6, 5),
          Offset(-2.6, -6),
          Offset(7.2, -7.6),
          Offset(7.2, 3.6),
          Offset(5.4, 3.6),
          Offset(5.4, -3.4),
          Offset(-1, -2.4),
          Offset(-1, 5),
        ], true);
      p.shape(note, bbTeal, line: 0, edge: 3);
    },
    turn: turn,
    sx: s,
    sy: s,
  );
}

void bbSweet(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), q = bbBeat(t), chew = bbBeat(t, 3);
  bbPal(
    p,
    74,
    78,
    bear: true,
    s: .86,
    squash: chew * .015,
    lean: -.04,
    tilt: -.08,
    turn: -.25,
    eyes: BbEye.happy,
    lips: BbLips.laugh,
    puff: chew * .8,
    flop: w * .6,
    arms: [(const Offset(12, -14), const Offset(18, -10), Offset(14, -5 + w))],
  );
  bbPal(
    p,
    26,
    78,
    bear: false,
    s: .86,
    lean: .04,
    tilt: .06,
    turn: .1,
    blink: bbBlink(t),
    flop: w,
    arms: [
      (const Offset(-12, -14), const Offset(-17, -9), const Offset(-12, -4)),
    ],
  );
  final hand = Offset(49 + q * 2.4, 69.5 - q);
  bbLimb(p, bbCream, const Offset(32, 67), const Offset(41, 74), hand);
  p.at(hand.dx + 2, hand.dy - 9.4, () {
    p.shape(Path()..addOval(bbOval(0, 0, 7.4, 7.2)), bbSaffron);
    p.detail((c) {
      for (var i = 0; i < 11; i++) {
        final a = i * 2.4, r = 1.75 * sqrt(i);
        c.drawCircle(
          Offset(cos(a) * r, sin(a) * r),
          1,
          bbFill(i.isEven ? const Color(0xAAFFE08A) : const Color(0x99E06A0A)),
        );
      }
    });
  });
  bbFloating(p, t, [(50, 18, .5, 5), (60, 12, .05, 3.2)], rise: 8);
});
