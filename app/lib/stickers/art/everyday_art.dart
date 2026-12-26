import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../sticker_data.dart';
import 'bunny_bear_art.dart';

/// Solo, large versions of the bunny and the bear for the Everyday and Moods
/// packs, by sticker id.
const everydayArt = <String, StickerArt>{
  'hello': evHello,
  'haha': evHaha,
  'yay': evYay,
  'thanks': evThanks,
  'cool': evCool,
  'ok': evOk,
  'coffee': evCoffee,
  'night': evNight,
  'sad': evSad,
  'angry': evAngry,
  'sorry': evSorry,
  'hungry': evHungry,
  'late': evLate,
  'bored': evBored,
};

const _steel = BbTone(
  Color(0xFFFFFFFF),
  Color(0xFFD9E0E8),
  Color(0xFFA3B0BF),
  Color(0xFF6E7C8C),
);
const _night = BbTone(
  Color(0xFFA9B2F8),
  Color(0xFF7F8AE6),
  Color(0xFF5F69C8),
  Color(0xFF474F9F),
);
const _puff = BbTone(
  Color(0xFFFFFFFF),
  Color(0xFFFFE9E4),
  Color(0xFFFFC2B8),
  Color(0xFFE88E84),
);
const _dust = BbTone(
  Color(0xFFFFFFFF),
  Color(0xFFF3E7DC),
  Color(0xFFDCC8B8),
  Color(0xFFB9A08E),
);
const _black = BbTone(
  Color(0xFF6A5A78),
  Color(0xFF3A2C45),
  Color(0xFF241A2E),
  Color(0xFF1C1324),
);

void _drop(BbPen p, double x, double y, double r, {double turn = 0}) {
  if (r < .15) return;
  p.at(
    x,
    y,
    () => p.shape(
      Path()
        ..moveTo(0, -1.3)
        ..cubicTo(.35, -.6, .85, -.15, .85, .4)
        ..cubicTo(.85, 1.35, -.85, 1.35, -.85, .4)
        ..cubicTo(-.85, -.15, -.35, -.6, 0, -1.3),
      bbRain,
      line: .9,
      edge: min(2.4, r),
    ),
    turn: turn,
    sx: r,
    sy: r,
  );
}

void _cloud(BbPen p, double x, double y, double r, BbTone tone, double side) {
  if (r < .8) return;
  p.at(
    x,
    y,
    () {
      var path = Path()..addOval(bbOval(0, 0, 1, .85));
      for (final o in [
        bbOval(side * .85, -.5, .72, .68),
        bbOval(side * .95, .4, .6, .5),
      ]) {
        path = Path.combine(PathOperation.union, path, Path()..addOval(o));
      }
      p.shape(path, tone, line: .9, edge: min(2.8, r * .7));
    },
    sx: r,
    sy: r,
  );
}

void _star(BbPen p, double x, double y, double r, BbTone tone, double turn) {
  final star = Path();
  for (var i = 0; i < 10; i++) {
    final a = -pi / 2 + i * pi / 5, d = i.isEven ? 1.0 : .52;
    final o = Offset(cos(a) * d, sin(a) * d);
    i == 0 ? star.moveTo(o.dx, o.dy) : star.lineTo(o.dx, o.dy);
  }
  star.close();
  p.at(
    x,
    y,
    () => p.shape(star, tone, line: .9, edge: 2.8),
    turn: turn,
    sx: r,
    sy: r,
  );
}

void _zed(BbPen p, double x, double y, double r) {
  if (r < .8) return;
  p.at(
    x,
    y,
    () => p.shape(
      Path()..addPolygon(const [
        Offset(-1, -1),
        Offset(1, -1),
        Offset(1, -.5),
        Offset(-.1, .5),
        Offset(1, .5),
        Offset(1, 1),
        Offset(-1, 1),
        Offset(-1, .5),
        Offset(.1, -.5),
        Offset(-1, -.5),
      ], true),
      _night,
      line: .9,
      edge: min(2.8, r),
    ),
    turn: -.15,
    sx: r,
    sy: r,
  );
}

void evHello(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), wag = bbWave(t, 2);
  bbPal(
    p,
    45,
    78.5,
    bear: false,
    s: 1.03,
    squash: .01 - bbBeat(t, 2) * .02,
    lean: .02 * w,
    tilt: .07 + w * .03,
    turn: .1,
    lips: BbLips.big,
    blink: bbBlink(t),
    flop: -.9 + w * .5,
    arms: [
      (const Offset(-11, -14), const Offset(-14.5, -7), const Offset(-10, -6)),
      (
        const Offset(12, -14),
        const Offset(25, -14),
        Offset(28 + wag * 2.5, -28 + wag.abs()),
      ),
    ],
  );
  // Little motion marks around the waving paw.
  for (final (a, r) in [(-.95, 11.0), (-.35, 11.0)]) {
    final o = Offset(76 + wag * 2.8, 47);
    final d = Offset(cos(a), sin(a));
    final m = bbTube(o + d * r, o + d * (r + 2), o + d * (r + 4), 1.3, 1.3);
    p.shape(m.fill, bbSaffron, line: 0, edge: 2.4);
  }
});

void evHaha(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final q = bbBeat(t, 4), w = bbWave(t);
  bbPal(
    p,
    50,
    78.5,
    bear: true,
    s: 1.28,
    squash: q * .035,
    tilt: -.1 + w * .05,
    nod: -.5,
    eyes: BbEye.squeeze,
    lips: BbLips.big,
    flop: w,
    under: [
      (const Offset(-12, -13), const Offset(-14, -5), Offset(-4.5, -6 - q)),
      (const Offset(12, -13), const Offset(14, -5), Offset(4.5, -6 - q)),
    ],
  );
  // Tears of laughter spring out on both sides.
  for (final side in [-1.0, 1.0]) {
    for (final phase in [.35, .85]) {
      final u = (t * 2 + phase) % 1, k = pow(sin(pi * u), .6).toDouble();
      _drop(
        p,
        50 + side * (32 + 9 * u),
        32 - 12 * u + 20 * u * u + (phase > .5 ? 9 : 0),
        4 * k,
        turn: side * (.9 - u * .6),
      );
    }
  }
});

void evYay(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), hop = bbBeat(t, 2);
  for (final (i, (x, y)) in [
    (12.0, 26.0),
    (86.0, 20.0),
    (89.0, 68.0),
    (11.0, 66.0),
  ].indexed) {
    final tone = [bbSaffron, bbRose, bbSaffron, _night][i];
    final r = 5 * (1 + .18 * bbWave(t, 1, i / 5));
    _star(p, x, y + bbWave(t, 1, i / 3), r, tone, .2 * bbWave(t, 1, i / 4));
  }
  bbPal(
    p,
    49,
    79 - hop * 5,
    bear: false,
    s: .95,
    squash: .03 - hop * .06,
    tilt: w * .06,
    eyes: BbEye.happy,
    lips: BbLips.big,
    kick: w * .8,
    flop: -.7 + w * .6,
    arms: [
      (
        const Offset(-12, -14),
        const Offset(-24, -14),
        Offset(-27, -28 - hop * 3),
      ),
      (const Offset(12, -14), const Offset(24, -14), Offset(27, -28 - hop * 3)),
    ],
  );
});

void evThanks(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final q = bbBeat(t), w = bbWave(t);
  // A small bow with folded hands: namaste.
  bbPal(
    p,
    50,
    78.5,
    bear: true,
    s: 1.28,
    squash: q * .02,
    head: Offset(0, q * 1.5),
    tilt: w * .03,
    nod: q * .6,
    eyes: BbEye.happy,
    flop: w * .5,
    under: [
      for (final side in [-1.0, 1.0])
        (Offset(side * 12, -14), Offset(side * 13.5, -5), Offset(side * 3, -7)),
    ],
  );
  p.at(50, 65.5 + q, () {
    for (final side in [-1.0, 1.0]) {
      final palm = bbTube(
        Offset(side * 3.4, 8),
        Offset(side * 3.6, 0),
        Offset(side * 1.8, -7),
        4,
        2.6,
      );
      p.shape(palm.fill, bbHoney);
    }
  });
  for (final (i, (x, y)) in [(13.0, 22.0), (87.0, 24.0)].indexed) {
    bbFlower(p, x, y + 2 * bbWave(t, 1, i / 2), 6, .3 * w);
  }
  bbFloating(p, t, [(11, 56, .5, 4), (89, 56, .1, 4)], rise: 8);
});

void evCool(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), q = bbBeat(t, 2);
  bbPal(
    p,
    48,
    78.5,
    bear: true,
    s: 1.28,
    squash: q * .015,
    lean: w * .03,
    tilt: .08 - w * .05,
    lips: BbLips.laugh,
    flop: w,
    under: [
      (const Offset(-11, -13), const Offset(-14.5, -6), const Offset(-9, -5)),
    ],
    over: () {
      final slide = -1.2 * q;
      p.at(0, slide, () {
        final glasses = Path()
          ..moveTo(-20, -35.5)
          ..quadraticBezierTo(0, -37.5, 20, -35.5)
          ..cubicTo(20.5, -25, 15, -24, 11, -24)
          ..cubicTo(5, -24, 3.4, -28, 2, -31)
          ..quadraticBezierTo(0, -32, -2, -31)
          ..cubicTo(-3.4, -28, -5, -24, -11, -24)
          ..cubicTo(-15, -24, -20.5, -25, -20, -35.5)
          ..close();
        p.shape(glasses, _black, line: 1);
        p.detail((c) {
          c.save();
          c.clipPath(glasses);
          // A glint sweeps across the lenses.
          final x = -30 + ((t + .32) % 1) * 62;
          for (final (dx, a) in [(0.0, .75), (6.0, .45)]) {
            c.drawLine(
              Offset(x + dx + 4, -38),
              Offset(x + dx - 3, -23),
              bbStroke(Colors.white.withValues(alpha: a), dx == 0 ? 3 : 1.5),
            );
          }
          c.restore();
        });
      });
    },
  );
  _thumbsUp(p, bbHoney, 80, 60 - q * 2, const Offset(62, 65), .08 * w);
  _star(p, 88, 27, 5.4 + q, bbSaffron, w * .3);
});

/// A fat paw with its thumb up, on an arm from [shoulder].
void _thumbsUp(
  BbPen p,
  BbTone tone,
  double x,
  double y,
  Offset shoulder,
  double turn,
) {
  bbLimb(
    p,
    tone,
    shoulder,
    Offset((shoulder.dx + x) / 2 + 2, y + 13),
    Offset(x, y + 4),
    r: 5.6,
  );
  p.at(x, y, () {
    final thumb = bbTube(
      const Offset(-2, 0),
      const Offset(-3.4, -7),
      const Offset(-1.6, -12),
      3.8,
      3.3,
    );
    p.shape(thumb.fill, tone);
    p.shape(Path()..addOval(bbOval(.5, 2.4, 8, 7)), tone);
    p.detail((c) {
      final root = bbTube(
        const Offset(-2, 0),
        const Offset(-3, -3),
        const Offset(-3, -5),
        2.9,
        2.9,
      );
      c.drawPath(root.fill, bbFill(tone.base));
      for (final dy in [0.0, 3.4]) {
        c.drawLine(
          Offset(3.6, dy + .8),
          Offset(7, dy + .6),
          bbStroke(tone.line, 1),
        );
      }
    });
  }, turn: turn);
}

void evOk(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), q = bbBeat(t, 2);
  bbPal(
    p,
    43,
    78.5,
    bear: false,
    s: 1.04,
    squash: q * .015,
    tilt: .08 + w * .03,
    turn: .1,
    eyes: BbEye.wink,
    lips: BbLips.laugh,
    flop: -.9 + w * .5,
    arms: [
      (const Offset(-11, -14), const Offset(-14.5, -7), const Offset(-9, -5)),
    ],
  );
  _thumbsUp(p, bbCream, 78, 58 - q * 3, const Offset(56, 65), .08 * w);
  _star(p, 86, 30, 5 + q, bbSaffron, w * .3);
});

void evCoffee(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), q = bbBeat(t);
  bbPal(
    p,
    50,
    78.5,
    bear: true,
    s: 1.24,
    squash: q * .015,
    tilt: -.05 + w * .04,
    nod: -.6,
    eyes: BbEye.happy,
    flop: w * .6,
    under: [
      for (final side in [-1.0, 1.0])
        (Offset(side * 12, -14), Offset(side * 14, -4), Offset(side * 9, -5)),
    ],
  );
  // Filter coffee in a steel tumbler and davara.
  p.at(50, 77 - q, () {
    final cup = Path()
      ..moveTo(-8.5, -18)
      ..lineTo(8.5, -18)
      ..lineTo(6.6, -3)
      ..lineTo(-6.6, -3)
      ..close();
    p.shape(cup, _steel);
    p.shape(Path()..addOval(bbOval(0, -18, 9.4, 2.8)), _steel);
    p.detail((c) {
      c.drawOval(bbOval(0, -17.8, 7.6, 1.9), bbFill(const Color(0xFF8A5230)));
      c.drawOval(bbOval(-1, -18, 5, 1.1), bbFill(const Color(0xFFE9C49A)));
    });
    p.shape(
      Path()
        ..moveTo(-12, -7.5)
        ..lineTo(12, -7.5)
        ..quadraticBezierTo(11, 1.5, 6, 1.5)
        ..lineTo(-6, 1.5)
        ..quadraticBezierTo(-11, 1.5, -12, -7.5)
        ..close(),
      _steel,
    );
    p.detail(
      (c) => c.drawLine(
        const Offset(-7, -4.6),
        const Offset(-5, -1),
        bbStroke(Colors.white, 1.6),
      ),
    );
  });
  for (final side in [-1.0, 1.0]) {
    p.at(50 + side * 10.5, 71 - q, () {
      p.shape(Path()..addOval(bbOval(0, 0, 5.8, 5.6)), bbHoney);
      p.detail((c) {
        for (final dy in [-1.6, 1.6]) {
          c.drawLine(
            Offset(side * -4.4, dy),
            Offset(side * -2, dy),
            bbStroke(bbHoney.line, 1),
          );
        }
      });
    });
  }
  bbFloating(p, t, [(88, 38, .5, 5), (12, 40, .2, 4.4)], rise: 12);
});

void evNight(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final q = bbBeat(t), w = bbWave(t);
  // Pillow, sleepy bunny, quilt.
  p.shape(
    Path()..addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTRB(9, 42, 91, 76),
        const Radius.circular(13),
      ),
    ),
    const BbTone(
      Color(0xFFFFFFFF),
      Color(0xFFE6E9FF),
      Color(0xFFBCC4F4),
      Color(0xFF8790D6),
    ),
  );
  bbPal(
    p,
    45,
    86 - q * .8,
    bear: false,
    s: 1.14,
    tilt: .1 + w * .015,
    eyes: BbEye.closed,
    lips: BbLips.sleep,
    feet: BbFeet.none,
    flop: w * .3,
  );
  final quilt = Path()
    ..moveTo(9, 70)
    ..quadraticBezierTo(50, 61 - q * 2.5, 91, 70)
    ..quadraticBezierTo(95, 79, 88, 80)
    ..lineTo(12, 80)
    ..quadraticBezierTo(5, 79, 9, 70)
    ..close();
  p.shape(quilt, _night);
  p.detail((c) {
    c.save();
    c.clipPath(quilt);
    for (final (x, y) in [
      (20.0, 74.5),
      (35.0, 72.0),
      (50.0, 74.5),
      (65.0, 72.0),
      (80.0, 74.5),
    ]) {
      c.save();
      c.translate(x, y - q);
      c.scale(2.4);
      c.drawPath(bbHeartPath, bbFill(const Color(0xFFFFD9E6)));
      c.restore();
    }
    c.restore();
  });
  for (final side in [-1.0, 1.0]) {
    p.shape(
      Path()..addOval(bbOval(45 + side * 14, 67.5 - q * 1.6, 5.6, 4.4)),
      bbCream,
    );
  }
  for (final phase in [.5, .17, .84]) {
    final u = (t + phase) % 1;
    _zed(p, 81 + 10 * u, 38 - 27 * u, (2.4 + 2.6 * u) * pow(sin(pi * u), .6));
  }
});

void evSad(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), sob = bbBeat(t, 2);
  bbPal(
    p,
    50,
    78,
    bear: false,
    s: 1.12,
    squash: .01 + sob * .025,
    tilt: -.06 + w * .025,
    eyes: BbEye.puppy,
    lips: BbLips.sad,
    feet: BbFeet.sit,
    flop: -1.2 + sob * .3,
    arms: [
      (const Offset(-12, -14), const Offset(-15, -5), const Offset(-4, -8)),
      (const Offset(12, -14), const Offset(15, -5), const Offset(4, -8)),
    ],
    over: () {
      // Wobbling pools under the eyes, then drops rolling down the cheeks.
      p.detail((c) {
        for (final side in [-1.0, 1.0]) {
          c.drawOval(
            bbOval(side * 11.4, -25, 3.8, 1.5 + sob * .3),
            bbFill(const Color(0xFF9ED8FF)),
          );
          c.drawOval(
            bbOval(side * 11.4 - 1, -25.4, 1.3, .5),
            bbFill(Colors.white),
          );
        }
      });
      for (final (side, phase) in [(-1.0, .4), (1.0, .7)]) {
        final u = (t + phase) % 1;
        _drop(
          p,
          side * (13.5 + 5 * u),
          -24 + 15 * u * u,
          3.4 * min(1.0, min(u / .2, (1 - u) / .15)),
        );
      }
    },
  );
});

void evAngry(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final shake = bbWave(t, 6), q = bbBeat(t, 2);
  for (final side in [-1.0, 1.0]) {
    for (final phase in [.4, .9]) {
      final u = (t * 2 + phase) % 1;
      _cloud(
        p,
        50 + side * (31 + 7 * u),
        25 - 10 * u,
        6.4 * sin(pi * u),
        _puff,
        side,
      );
    }
  }
  bbPal(
    p,
    50 + shake * .8,
    78.5,
    bear: true,
    s: 1.26,
    squash: q * .03,
    nod: .2,
    eyes: BbEye.cross,
    lips: BbLips.pout,
    puff: 1.6 + q * .6,
    flop: shake * .3,
    arms: [
      (const Offset(-12, -14), const Offset(-22, -12), Offset(-17, -4 + q)),
      (const Offset(12, -14), const Offset(22, -12), Offset(17, -4 + q)),
    ],
    over: () => p.detail((c) {
      // Heat rising up the forehead.
      c.save();
      c.clipPath(bbHeadPath);
      c.drawRect(
        const Rect.fromLTRB(-25, -53, 25, -34),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, -52),
            const Offset(0, -35),
            [
              const Color(0xFFF0402F).withValues(alpha: .5 + q * .25),
              const Color(0x00F0402F),
            ],
          ),
      );
      c.restore();
    }),
  );
});

void evSorry(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final q = bbBeat(t, 2), w = bbWave(t);
  // Holding both ears, the way it is done at home.
  bbPal(
    p,
    50,
    78 + q * .6,
    bear: true,
    s: 1.2,
    squash: q * .03,
    tilt: w * .04,
    eyes: BbEye.puppy,
    lips: BbLips.sad,
    blink: bbBlink(t),
    flop: bbWave(t, 2) * .5,
    under: [
      for (final side in [-1.0, 1.0])
        (Offset(side * 5, -10), Offset(side * 37, -17), Offset(side * 23, -42)),
    ],
    over: () {
      for (final side in [-1.0, 1.0]) {
        p.at(side * 20.5, -44 + q * .5, () {
          p.shape(Path()..addOval(bbOval(0, 0, 5.6, 5.2)), bbHoney);
          p.detail((c) {
            for (final dy in [-1.5, 1.5]) {
              c.drawLine(
                Offset(side * -4.2, dy),
                Offset(side * -2, dy),
                bbStroke(bbHoney.line, .9),
              );
            }
          });
        }, turn: side * .5);
      }
    },
  );
  _drop(p, 91, 20 + 3 * q, 4.4);
});

void evHungry(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), q = bbBeat(t, 2);
  bbPal(
    p,
    50,
    78,
    bear: true,
    s: 1.2,
    squash: q * .02,
    tilt: w * .05,
    nod: -.6,
    lips: BbLips.yum,
    blink: bbBlink(t, .8),
    flop: w,
  );
  // A heaped plate of biryani.
  p.at(50, 79, () {
    final rice = Path()
      ..moveTo(-20, -6)
      ..cubicTo(-17, -17, -8, -19, 0, -19)
      ..cubicTo(8, -19, 17, -17, 20, -6)
      ..close();
    p.shape(rice, bbSaffron);
    p.detail((c) {
      for (var i = 0; i < 24; i++) {
        final x = -15 + (i * 7.3) % 30, y = -7.5 - (i * 3.7) % 8;
        if (y < -17 + x.abs() * .45) continue;
        final d = Offset(cos(i * 1.9), sin(i * 1.9)) * 1.2;
        c.drawLine(
          Offset(x, y) - d,
          Offset(x, y) + d,
          bbStroke(
            i % 3 == 0 ? const Color(0xFFFFFBEA) : const Color(0xFFFFE08A),
            1.1,
          ),
        );
      }
    });
    // Half an egg and a mint leaf.
    p.shape(Path()..addOval(bbOval(-3, -15.5, 5.6, 4.4)), bbCream, line: .8);
    p.detail(
      (c) => c.drawOval(
        bbOval(-3, -15.3, 2.7, 2.3),
        bbFill(const Color(0xFFFFB01F)),
      ),
    );
    p.shape(
      Path()
        ..moveTo(4, -15)
        ..quadraticBezierTo(8, -22, 13, -17)
        ..quadraticBezierTo(10, -12.5, 4, -15),
      const BbTone(
        Color(0xFF9BE07A),
        Color(0xFF5CB84E),
        Color(0xFF3B9440),
        Color(0xFF2C7034),
      ),
      line: .8,
    );
    p.shape(
      Path()
        ..moveTo(-25, -7)
        ..lineTo(25, -7)
        ..quadraticBezierTo(20, 1, 10, 1)
        ..lineTo(-10, 1)
        ..quadraticBezierTo(-20, 1, -25, -7)
        ..close(),
      _steel,
    );
  });
  for (final side in [-1.0, 1.0]) {
    bbLimb(
      p,
      bbHoney,
      Offset(50 + side * 15, 62),
      Offset(50 + side * 29, 64),
      Offset(50 + side * 24, 73),
      r: 5.2,
    );
  }
  bbFloating(p, t, [(88, 46, .5, 5), (12, 46, .2, 4.4)], rise: 12);
});

void evLate(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final w = bbWave(t), jolt = bbBeat(t, 4);
  for (final phase in [.3, .8]) {
    final u = (t * 2 + phase) % 1;
    _cloud(p, 18 - 7 * u, 74 - 7 * u, 5.4 * sin(pi * u), _dust, -1);
  }
  for (final (y, phase) in [(38.0, .5), (50.0, .0), (60.0, .3)]) {
    final u = (t * 2 + phase) % 1, k = sin(pi * u);
    if (k < .1) continue;
    final x = 19 - 5 * u;
    final dash = bbTube(
      Offset(x, y),
      Offset(x - 4, y),
      Offset(x - 8 * k, y),
      1.3 * k,
      .9 * k,
    );
    p.shape(dash.fill, bbTeal, line: 0, edge: 2.2 * k);
  }
  void wheel(double x) => p.at(x, 73, () {
    p.shape(Path()..addOval(bbOval(0, 0, 6.6, 6.6)), _black);
    p.detail((c) {
      c.drawCircle(Offset.zero, 3.4, bbFill(_steel.base));
      final d = Offset(cos(2 * pi * t * 2), sin(2 * pi * t * 2)) * 3;
      c.drawLine(-d, d, bbStroke(_steel.line, 1));
    });
  });
  final y = -jolt * 1.2;
  // Rider behind the scooter's front shield.
  bbPal(
    p,
    46,
    71 + y,
    bear: false,
    s: .92,
    lean: .06,
    tilt: .03 + w * .03,
    turn: .5,
    eyes: BbEye.open,
    lips: BbLips.laugh,
    blink: bbBlink(t),
    flop: -1 + bbWave(t, 2) * .5,
  );
  p.at(0, y, () {
    final body = Path()
      ..moveTo(22, 60)
      ..quadraticBezierTo(22, 56, 28, 56)
      ..lineTo(48, 57)
      ..quadraticBezierTo(53, 58, 54, 65)
      ..quadraticBezierTo(62, 69, 68, 64)
      ..lineTo(71, 53)
      ..quadraticBezierTo(74, 48, 79, 52)
      ..quadraticBezierTo(80, 64, 88, 70)
      ..quadraticBezierTo(80, 68, 74, 72)
      ..quadraticBezierTo(68, 77, 60, 76)
      ..lineTo(42, 76)
      ..quadraticBezierTo(38, 66, 30, 68)
      ..quadraticBezierTo(21, 70, 20, 72)
      ..quadraticBezierTo(18, 66, 22, 60)
      ..close();
    p.shape(body, bbRose);
    p.detail((c) {
      c.drawPath(
        Path()
          ..moveTo(28, 59.5)
          ..quadraticBezierTo(38, 58.5, 46, 60.5),
        bbStroke(Colors.white70, 1.8),
      );
    });
    final bar = bbTube(
      const Offset(75, 53),
      const Offset(74, 47),
      const Offset(70, 46),
      1.9,
      1.9,
    );
    p.shape(bar.fill, _steel);
    p.shape(Path()..addOval(bbOval(78, 50.5, 4, 3.8)), bbMoon);
  });
  wheel(31);
  wheel(82);
  bbLimb(
    p,
    bbCream,
    Offset(57, 58 + y),
    Offset(62, 58 + y),
    Offset(69, 48 + y),
    r: 4.3,
  );
});

void evBored(Canvas canvas, double t) => BbPen.sticker(canvas, (p) {
  final q = bbBeat(t), w = bbWave(t);
  // Melted flat on the floor, bottom in the air behind.
  p.at(57, 78, () {
    p.shape(
      bbMirror(-46, [
        [16, -46, 31, -30, 33, -12],
        [33, -1, 20, 0, 0, 0],
      ]),
      bbHoney,
    );
  }, sy: 1 + q * .04);
  bbPal(
    p,
    45,
    98 - q * .5,
    bear: true,
    s: 1.28,
    squash: .02 + q * .02,
    tilt: -.05,
    turn: .5 * w,
    eyes: BbEye.bored,
    lips: BbLips.flat,
    blink: bbBlink(t, .62),
    feet: BbFeet.none,
    flop: w * .3,
  );
  for (final (x, tap) in [(17.0, 0.0), (76.0, bbBeat(t, 4))]) {
    p.at(x, 74 - tap * 1.6, () {
      p.shape(Path()..addOval(bbOval(0, 0, 8.4, 5)), bbHoney);
      p.detail((c) {
        for (final dx in [-2.4, 1.6]) {
          c.drawLine(Offset(dx, 1), Offset(dx, 3.8), bbStroke(bbHoney.line, 1));
        }
      });
    });
  }
  // A long sigh.
  final u = (t + .45) % 1;
  _cloud(p, 17 - 4 * u, 34 - 10 * u, 6.4 * sin(pi * u), _dust, -1);
});
