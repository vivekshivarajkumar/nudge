import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../sticker_data.dart';
import 'couple_art.dart';

part 'telugu_art.dart';

// The couple pack's girl and boy acting out Tamil and Hindi one-liners.

// --------------------------------------------------------------- wardrobe

final _leafGreen = CpOutfit(
  const Color(0xFF58CF86),
  const Color(0xFF1E9A5B),
  const Color(0xFF0F5B35),
  sleeve: const Color(0xFFE8436A),
  sleeveLine: const Color(0xFF8E1839),
  sash: const Color(0xFFFF8FA8),
);
final _crimson = CpOutfit(
  const Color(0xFFFF6B66),
  const Color(0xFFD42E45),
  const Color(0xFF8A1429),
  sleeve: const Color(0xFFF04E57),
  sleeveLine: const Color(0xFF8A1429),
);
final _orange = CpOutfit(
  const Color(0xFFFFB04A),
  const Color(0xFFF07A1E),
  const Color(0xFF9A4408),
  sleeve: const Color(0xFFFB9834),
  sleeveLine: const Color(0xFF9A4408),
);
final _violet = CpOutfit(
  const Color(0xFFB08CFF),
  const Color(0xFF7A50DB),
  const Color(0xFF462592),
  sleeve: const Color(0xFF9870F0),
  sleeveLine: const Color(0xFF462592),
  sash: const Color(0xFFFFD25E),
);
final _blue = CpOutfit(
  const Color(0xFF6DB9FF),
  const Color(0xFF2F79DB),
  const Color(0xFF17427F),
  sleeve: const Color(0xFF4E9BF0),
  sleeveLine: const Color(0xFF17427F),
  sash: const Color(0xFFBFE4FF),
);
final _sunny = CpOutfit(
  const Color(0xFFFFDB62),
  const Color(0xFFF5AE24),
  const Color(0xFF9A6208),
  sleeve: const Color(0xFFFDC741),
  sleeveLine: const Color(0xFF9A6208),
  sash: const Color(0xFFFF9BC0),
);
final _lime = CpOutfit(
  const Color(0xFF9BDB62),
  const Color(0xFF55A835),
  const Color(0xFF2C6316),
  sleeve: const Color(0xFF79C24C),
  sleeveLine: const Color(0xFF2C6316),
);
final _peacock = CpOutfit(
  const Color(0xFF3CCFC4),
  const Color(0xFF14898F),
  const Color(0xFF0A4F55),
  sleeve: const Color(0xFFFF8A3D),
  sleeveLine: const Color(0xFF9A4408),
  sash: const Color(0xFFFFC98A),
);

// ----------------------------------------------------------------- pieces

const _face = Offset(50, 34);
const _neck = Offset(50, 53.5);

/// Hands pressed together, fingertips up.
void _namaste(CpPen p, Offset o, {required bool girl}) {
  final skin = cpFill(girl ? cpGirlHand : cpBoyHand);
  p.at(o, () {
    p.shape(_palms, skin, line: cpSkinLine);
    if (p.ink) {
      p.c.drawLine(
        const Offset(0, -6),
        const Offset(0, 5.6),
        cpStroke(cpSkinLine, 1.1),
      );
    }
  });
}

final _palms = Path()
  ..moveTo(0, -10)
  ..cubicTo(3.4, -10, 5.4, -1, 5.6, 4)
  ..quadraticBezierTo(5, 8, 0, 8)
  ..quadraticBezierTo(-5, 8, -5.6, 4)
  ..cubicTo(-5.4, -1, -3.4, -10, 0, -10)
  ..close();

final _thumbPath = Path()
  ..moveTo(-3, -2)
  ..cubicTo(-1, -5, -2.6, -11, 1, -11.4)
  ..cubicTo(5, -11.4, 4.4, -5, 3.6, -3)
  ..lineTo(6, -3)
  ..cubicTo(9.6, -2.6, 9.4, 7.6, 5, 7.8)
  ..lineTo(-3, 7.8)
  ..cubicTo(-7.4, 7.6, -7, -1, -3, -2)
  ..close();

/// A big thumbs up.
void _thumb(
  CpPen p,
  Offset o, {
  required bool girl,
  double size = 1,
  double turn = 0,
  bool flip = false,
}) {
  p.at(
    o,
    () {
      p.shape(
        _thumbPath,
        cpFill(girl ? cpGirlHand : cpBoyHand),
        line: cpSkinLine,
      );
      if (!p.ink) return;
      for (final y in [.8, 4.2]) {
        p.c.drawLine(Offset(3.4, y), Offset(7.2, y), cpStroke(cpSkinLine, 1));
      }
    },
    sx: flip ? -size : size,
    sy: size,
    turn: turn,
  );
}

/// A scalloped badge behind the character, like an open marigold.
final _badge = () {
  final path = Path()..moveTo(35, 0);
  const n = 14;
  for (var i = 0; i < n; i++) {
    final m = 2 * pi * (i + .5) / n, e = 2 * pi * (i + 1) / n;
    path.quadraticBezierTo(
      42.5 * cos(m),
      42.5 * sin(m),
      35 * cos(e),
      35 * sin(e),
    );
  }
  return path..close();
}();

void _marigold(CpPen p, double t, List<Color> colors, Color line, Color ring) {
  p.at(const Offset(50, 42), () {
    p.shape(_badge, cpGlow(Offset.zero, 40, colors), line: line);
    if (p.ink) p.c.drawCircle(Offset.zero, 31, cpStroke(ring, 1.8));
  }, turn: 2 * pi / 14 * t);
}

final _sparkPath = Path()
  ..moveTo(0, -1)
  ..quadraticBezierTo(.14, -.14, 1, 0)
  ..quadraticBezierTo(.14, .14, 0, 1)
  ..quadraticBezierTo(-.14, .14, -1, 0)
  ..quadraticBezierTo(-.14, -.14, 0, -1)
  ..close();

void _spark(CpPen p, Offset o, double r) {
  if (r < 1) return;
  p.shape(
    _sparkPath.transform(cpScaleM(r)).shift(o),
    cpFill(const Color(0xFFFFD447)),
    line: cpGoldLine,
    w: 1,
  );
}

/// Three soft curls of steam above [o].
void _steam(CpPen p, double t, Offset o, {double gap = 8, int count = 3}) {
  for (var i = 0; i < count; i++) {
    final x = o.dx + (i - (count - 1) / 2) * gap;
    final u = 1.6 * cpWave(t, 1, i * .33);
    p.tube(
      Path()
        ..moveTo(x, o.dy)
        ..cubicTo(
          x - 3 - u,
          o.dy - 3,
          x + 3 + u,
          o.dy - 6,
          x + u * .4,
          o.dy - 9.5 - u * .5,
        ),
      2.8,
      const Color(0xFFFFFFFF),
      const Color(0xFFC09A80),
      1.6,
    );
  }
}

void _drop(CpPen p, Offset o, double r, double turn) {
  if (r < 2) return;
  p.at(o, () {
    p.shape(
      Path()
        ..moveTo(0, -1.7 * r)
        ..cubicTo(r * .5, -r * .7, r, -r * .2, r, r * .25)
        ..cubicTo(r, r * 1.3, -r, r * 1.3, -r, r * .25)
        ..cubicTo(-r, -r * .2, -r * .5, -r * .7, 0, -1.7 * r)
        ..close(),
      cpFill(const Color(0xFF7CCBFF)),
      line: const Color(0xFF2A74B8),
      w: 1,
    );
  }, turn: turn);
}

void _note(CpPen p, Offset o, double turn, Color color, Color line) {
  p.at(o, () {
    p.tube(
      Path()
        ..moveTo(2, 4)
        ..lineTo(2, -5)
        ..quadraticBezierTo(4, -3, 6, -2.6),
      3,
      color,
      line,
      1.2,
    );
    p.shape(cpOval(-.4, 4.4, 3.4, 2.7), cpFill(color), line: line, w: 1.1);
  }, turn: turn);
}

/// Sunglasses for a head centred on the origin.
void _shades(CpPen p) {
  if (!p.ink) return;
  final c = p.c;
  c.drawLine(
    const Offset(-21, 1),
    const Offset(21, 1),
    cpStroke(const Color(0xFF1B1420), 2),
  );
  for (final s in [-1.0, 1.0]) {
    final lens = Path()
      ..moveTo(1.6 * s, 0)
      ..lineTo(19.6 * s, -1.2)
      ..cubicTo(20.6 * s, 7, 17 * s, 11.6, 11 * s, 11.6)
      ..cubicTo(5 * s, 11.6, 2 * s, 8, 1.6 * s, 0)
      ..close();
    c.drawPath(lens, _lens);
    c.drawPath(lens, cpStroke(const Color(0xFF1B1420), 1.6));
    c.drawLine(
      Offset(10.4 * s - 3, 2.6),
      Offset(10.4 * s - 5, 7),
      cpStroke(const Color(0xB3FFFFFF), 1.8),
    );
  }
}

final _lens = cpDown(-1, 12, const Color(0xFF2A2036), const Color(0xFF7A55A8));

/// One of them alone, large, with room for the scene to add arms.
void _solo(
  CpPen p,
  double t, {
  required bool girl,
  CpOutfit? wear,
  Offset shift = Offset.zero,
  double tilt = 0,
  double squash = 0,
  CpLook look = CpLook.open,
  CpLips lips = CpLips.smile,
  double turn = 0,
  double blink = 0,
  Offset gaze = Offset.zero,
  double blush = 1,
  double flowers = 1,
  VoidCallback? behindHead,
  VoidCallback? onHead,
}) {
  p.at(
    _neck + shift,
    () => girl ? cpGirlBody(p, wear) : cpBoyBody(p, wear),
    sx: .95,
    sy: .95 * (1 - .4 * squash),
  );
  if (girl) {
    p.pad(cpOval(50 + shift.dx - 20 * flowers, 58, 10, 10));
    cpPlait(
      p,
      Offset(50 + shift.dx - 21 * flowers, 48 + shift.dy),
      cpWave(t),
      links: 4,
    );
  }
  behindHead?.call();
  // Tilts pivot at the neck, so the head never slides off the body.
  p.at(_neck + shift, () {
    p.at(
      _face - _neck,
      () {
        cpHead(
          p,
          girl: girl,
          look: look,
          lips: lips,
          turn: turn,
          blink: blink,
          gaze: gaze,
          blush: blush,
          flowers: flowers,
        );
        onHead?.call();
      },
      sx: 1.05 * (1 + squash * .5),
      sy: 1.05 * (1 - squash * .5),
    );
  }, turn: tilt);
}

// ------------------------------------------------------------------ Tamil

/// Vanakkam, palms together in front of a marigold.
void taHello(Canvas c, double t) {
  final k = cpEase(t);
  cpSticker(c, (p) {
    _marigold(
      p,
      t,
      const [Color(0xFFFFE27A), Color(0xFFFFC033)],
      cpGoldLine,
      const Color(0xFFFFF0B8),
    );
    _solo(
      p,
      t,
      girl: true,
      wear: _leafGreen,
      lips: CpLips.open,
      tilt: .05 * k,
      squash: .02 * k,
      blink: cpBlink(t),
      blush: 1.1,
    );
    cpArm(
      p,
      const Offset(42, 59),
      const Offset(32, 70),
      const Offset(46, 69),
      girl: true,
      wear: _leafGreen,
    );
    cpArm(
      p,
      const Offset(58, 59),
      const Offset(68, 70),
      const Offset(54, 69),
      girl: true,
      wear: _leafGreen,
    );
    _namaste(p, Offset(50, 65 - k), girl: true);
  });
}

/// Semma! Shades on, veshti crisp, two thumbs of approval.
void taSemma(Canvas c, double t) {
  final k = cpEase(t, 2);
  cpSticker(c, (p) {
    _solo(
      p,
      t,
      girl: false,
      wear: _crimson,
      tilt: .07 * cpWave(t),
      lips: CpLips.open,
      onHead: () => _shades(p),
      behindHead: () {
        p.at(_neck, () {
          p.shape(_veshti, cpFill(cpCream), line: cpCreamLine);
          if (p.ink) {
            c.drawLine(
              const Offset(2, 14),
              const Offset(4, 25),
              cpStroke(cpGold, 2),
            );
            c.drawPath(
              Path()
                ..moveTo(-11, 24.4)
                ..quadraticBezierTo(0, 27.6, 11, 24.4),
              cpStroke(cpGold, 1.6),
            );
          }
        }, sx: .95);
      },
    );
    for (final s in [-1.0, 1.0]) {
      final hand = Offset(50 + 31 * s, 58 - 3 * k);
      cpArm(
        p,
        Offset(50 + 9 * s, 60),
        Offset(50 + 22 * s, 74),
        hand,
        girl: false,
        wear: _crimson,
      );
      _thumb(p, hand, girl: false, size: 1.15, turn: .12 * s, flip: s > 0);
    }
    _spark(p, const Offset(14, 24), 6.5 - 2.5 * k);
    _spark(p, const Offset(87, 19), 4 + 3 * k);
    _spark(p, const Offset(91, 36), 4 - 2 * k);
  });
}

final _veshti = Path()
  ..moveTo(-10.6, 13)
  ..cubicTo(-12, 18, -12.6, 22, -12.4, 26)
  ..quadraticBezierTo(0, 30, 12.4, 26)
  ..cubicTo(12.6, 22, 12, 18, 10.6, 13)
  ..close();

final _leaf = Path()
  ..moveTo(7, 68)
  ..cubicTo(14, 56, 32, 55, 52, 55.5)
  ..cubicTo(76, 56, 90, 60, 94, 67)
  ..cubicTo(86, 78, 70, 81, 48, 81)
  ..cubicTo(28, 81, 14, 78, 7, 68)
  ..close();
final _leafFill = cpDown(
  55,
  82,
  const Color(0xFF7FDB74),
  const Color(0xFF2E9E4C),
);

/// Saptiya? A full banana-leaf meal, held out to you.
void taAte(Canvas c, double t) {
  final b = cpWave(t);
  const line = Color(0xFF17602C);
  cpSticker(c, (p) {
    _solo(
      p,
      t,
      girl: true,
      wear: _blue,
      shift: const Offset(0, -1),
      tilt: .09 * cpEase(t) - .01,
      lips: CpLips.open,
      gaze: const Offset(0, .5),
      blink: cpBlink(t),
    );
    c.save();
    c.translate(0, .8 * b);
    p.shape(_leaf, _leafFill, line: line);
    if (p.ink) {
      c.drawPath(
        Path()
          ..moveTo(9, 68)
          ..quadraticBezierTo(50, 75, 92, 67.4),
        cpStroke(const Color(0xFFC6F2A8), 2),
      );
      for (final x in [22.0, 36.0, 64.0, 78.0]) {
        c.drawLine(
          Offset(x, 72),
          Offset(x + 3, 77.4),
          cpStroke(const Color(0x66175F2C), 1.3),
        );
      }
    }
    // Rice with a pool of sambar.
    p.shape(
      Path()
        ..moveTo(33, 69)
        ..cubicTo(34, 57, 42, 53, 50, 53)
        ..cubicTo(58, 53, 66, 57, 67, 69)
        ..quadraticBezierTo(50, 73.6, 33, 69)
        ..close(),
      cpDown(53, 72, Colors.white, const Color(0xFFF0E3D0)),
      line: cpCreamLine,
    );
    if (p.ink) {
      c.drawPath(
        Path()
          ..moveTo(41, 57)
          ..cubicTo(44, 52.6, 56, 52.6, 59, 57)
          ..cubicTo(61, 60, 58, 63.6, 55, 61)
          ..cubicTo(53, 60, 52, 66, 49, 64.4)
          ..cubicTo(47, 61, 40, 62, 41, 57)
          ..close(),
        cpFill(const Color(0xFFE8842B)),
      );
      c.drawOval(
        const Rect.fromLTWH(45, 55.4, 5, 2.4),
        cpFill(const Color(0xB3FFD08A)),
      );
    }
    p.shape(
      cpOval(24.5, 66, 6.4, 4.8),
      cpFill(const Color(0xFFD9863A)),
      line: const Color(0xFF7C4112),
    );
    if (p.ink) {
      c.drawPath(cpOval(24.5, 65.4, 2, 1.4), cpFill(const Color(0xFF8A4A18)));
    }
    p.shape(
      cpOval(75, 66, 5.6, 4),
      cpFill(const Color(0xFFE8455A)),
      line: const Color(0xFF8E1839),
    );
    for (final s in [-1.0, 1.0]) {
      p.shape(
        cpOval(50 + 40 * s, 70.6, 4.4, 4.2),
        cpFill(cpGirlHand),
        line: cpSkinLine,
      );
    }
    c.restore();
    _steam(p, t, const Offset(83, 50), gap: 7, count: 2);
  });
}

/// Seri, with the head wobble that settles everything.
void taOk(Canvas c, double t) {
  final w = cos(2 * pi * t);
  cpSticker(c, (p) {
    _solo(
      p,
      t,
      girl: false,
      wear: _sunny,
      tilt: .2 * w,
      look: CpLook.happy,
      blush: 1.15,
      behindHead: () {
        cpArm(
          p,
          const Offset(41, 60),
          const Offset(27, 62),
          Offset(31, 73 + w),
          girl: false,
          wear: _sunny,
        );
        cpArm(
          p,
          const Offset(59, 60),
          const Offset(73, 62),
          Offset(69, 73 - w),
          girl: false,
          wear: _sunny,
        );
      },
    );
    // Wobble marks.
    for (final s in [-1.0, 1.0]) {
      final x = 50 + (36.5 + 1.5 * w * s) * s;
      p.tube(
        Path()
          ..moveTo(x - 2 * s, 16)
          ..quadraticBezierTo(x + 4 * s, 23, x + 2 * s, 32),
        3.6,
        const Color(0xFF4EB4F2),
        const Color(0xFF1F6AA8),
      );
    }
  });
}

/// Aiyo! Hands to cheeks, everything is ruined.
void taAiyo(Canvas c, double t) {
  final sh = cpWave(t, 3);
  cpSticker(c, (p) {
    final x = 1.2 * sh;
    _solo(
      p,
      t,
      girl: true,
      wear: _violet,
      shift: Offset(x, 0),
      tilt: .02 * sh,
      look: CpLook.puppy,
      lips: CpLips.oh,
      blush: .8,
    );
    for (final s in [-1.0, 1.0]) {
      cpArm(
        p,
        Offset(50 + 8 * s + x, 60),
        Offset(50 + 25 * s, 72),
        Offset(50 + 18.5 * s + x, 51),
        girl: true,
        wear: _violet,
      );
    }
    for (final (dx, y, ph) in const [
      (37.0, 26.0, .4),
      (-38.0, 28.0, .9),
      (31.0, 14.0, .15),
      (-31.0, 14.0, .65),
    ]) {
      final u = (t + ph) % 1.0;
      _drop(
        p,
        Offset(50 + dx + dx.sign * 4 * u, y + 2 - 5 * sin(pi * u)),
        4 * sin(pi * u),
        .5 * dx.sign,
      );
    }
  });
}

/// Nandri, his whole heart in his hands.
void taThanks(Canvas c, double t) {
  final k = cpEase(t, 2);
  cpSticker(c, (p) {
    _solo(
      p,
      t,
      girl: false,
      look: CpLook.happy,
      tilt: -.06 + .02 * cpWave(t),
      squash: .03 * k,
      blush: 1.25,
    );
    cpHeart(p, const Offset(50, 65), 13.5 + 1.2 * k);
    cpArm(
      p,
      const Offset(41, 59),
      const Offset(28, 66),
      const Offset(36.5, 68),
      girl: false,
    );
    cpArm(
      p,
      const Offset(59, 59),
      const Offset(72, 66),
      const Offset(63.5, 68),
      girl: false,
    );
    cpFloaty(p, t, const Offset(84, 34), 4.6, .5, rise: 12);
    cpFloaty(p, t, const Offset(15, 32), 3.8, .85, rise: 12);
  });
}

void _tumbler(CpPen p) {
  const line = Color(0xFF56657A);
  p.shape(
    Path()
      ..moveTo(-7.4, -7)
      ..lineTo(-5.6, 8)
      ..quadraticBezierTo(0, 10, 5.6, 8)
      ..lineTo(7.4, -7)
      ..close(),
    cpSteel,
    line: line,
  );
  p.shape(cpOval(0, -7, 7.8, 2.8), cpFill(const Color(0xFF9A5B32)), line: line);
}

/// Kaapi, pulled a full arm's length the proper way.
void taKaapi(Canvas c, double t) {
  final k = cpEase(t);
  const line = Color(0xFF56657A);
  cpSticker(c, (p) {
    final top = Offset(71, 18 + 4 * (1 - k)),
        low = Offset(84, 65 - 2 * (1 - k));
    p.pad(cpOval(70, 52, 20, 22));
    _solo(
      p,
      t,
      girl: false,
      wear: _crimson,
      shift: const Offset(-17, 0),
      turn: .6,
      gaze: const Offset(1, 0),
      blink: cpBlink(t),
      tilt: -.03 + .03 * k,
      lips: CpLips.open,
    );
    // The stream.
    final from = top + const Offset(12.5, 1);
    p.tube(
      Path()
        ..moveTo(from.dx - 2, from.dy - 1)
        ..cubicTo(
          from.dx + 3,
          from.dy + 2,
          low.dx + cpWave(t, 2),
          from.dy + 14,
          low.dx,
          low.dy - 2,
        ),
      4.2,
      const Color(0xFFB87443),
      const Color(0xFF6B3817),
    );
    p.at(low, () {
      p.shape(
        Path()
          ..moveTo(-11.5, -3)
          ..lineTo(11.5, -3)
          ..quadraticBezierTo(11, 6, 6, 7)
          ..lineTo(-6, 7)
          ..quadraticBezierTo(-11, 6, -11.5, -3)
          ..close(),
        cpSteel,
        line: line,
      );
      if (p.ink) {
        for (final x in [-5.0, 0.0, 5.0]) {
          c.drawCircle(Offset(x, -3.4), 2.8, cpFill(const Color(0xFFF1CFA4)));
        }
      }
    });
    p.at(top + const Offset(6, 0), () => _tumbler(p), turn: 1.15);
    cpArm(
      p,
      const Offset(42, 60),
      const Offset(66, 58),
      top + const Offset(1, 3),
      girl: false,
      wear: _crimson,
    );
    cpArm(
      p,
      const Offset(26, 61),
      const Offset(48, 80),
      low + const Offset(-11.5, 1),
      girl: false,
      wear: _crimson,
    );
  });
}

void _wheel(CpPen p, Offset o, double r, double spin) {
  p.shape(
    cpOval(o.dx, o.dy, r, r),
    cpFill(const Color(0xFF3A3340)),
    line: const Color(0xFF1B1420),
  );
  if (!p.ink) return;
  p.c.drawCircle(o, r * .52, cpFill(const Color(0xFFDDE3EA)));
  p.at(o, () {
    for (var i = 0; i < 3; i++) {
      final a = pi * i / 3;
      final d = Offset(cos(a), sin(a)) * r * .46;
      p.c.drawLine(-d, d, cpStroke(const Color(0xFF8590A0), 1.2));
    }
  }, turn: spin);
}

/// Varen! On her way, plait flying.
void taComing(Canvas c, double t) {
  final hop = cpWave(t, 2).abs();
  const line = Color(0xFF0A4F55);
  final paint = cpDown(
    44,
    74,
    const Color(0xFF5FE0D2),
    const Color(0xFF17A39B),
  );
  cpSticker(c, (p) {
    // Speed lines and exhaust.
    for (final (y, ph) in const [(31.0, 0.0), (41.0, .5)]) {
      final u = (t + ph) % 1.0;
      final x = 13 - 5 * u;
      p.tube(
        Path()
          ..moveTo(x, y)
          ..lineTo(x + 7, y),
        3.2,
        const Color(0xFFFFC23D),
        cpGoldLine,
      );
    }
    c.save();
    c.translate(0, -1.4 * hop);
    // Her plait streams out behind.
    p.at(
      const Offset(32, 42),
      () => cpPlait(p, Offset.zero, 1.4 * cpWave(t), links: 4),
      turn: 1.05 + .1 * cpWave(t),
    );
    // Handlebar column.
    p.tube(
      Path()
        ..moveTo(78, 68)
        ..lineTo(70, 42),
      6.4,
      const Color(0xFF45CFC4),
      line,
    );
    p.pad(cpOval(58, 54, 14, 12));
    // Scooter body.
    p.shape(
      Path()
        ..moveTo(13, 66)
        ..cubicTo(13, 55, 22, 53, 34, 54)
        ..cubicTo(45, 55, 46, 64, 52, 65)
        ..lineTo(64, 65)
        ..cubicTo(69, 60, 66, 52, 67, 46)
        ..cubicTo(74, 46, 82, 58, 82, 70)
        ..quadraticBezierTo(74, 73, 66, 72)
        ..lineTo(24, 74)
        ..quadraticBezierTo(13, 74, 13, 66)
        ..close(),
      paint,
      line: line,
    );
    // Seated half-saree.
    p.shape(cpOval(61, 66, 4.4, 2.6), cpFill(cpGirlHand), line: cpSkinLine);
    p.shape(
      Path()
        ..moveTo(33, 45)
        ..cubicTo(29, 52, 28, 57, 31, 60)
        ..cubicTo(42, 63, 50, 64, 57, 66)
        ..cubicTo(63, 64, 63, 57, 58, 54)
        ..cubicTo(52, 52, 49, 51, 48, 45)
        ..close(),
      cpDown(44, 66, const Color(0xFFFF7BA8), const Color(0xFFE23A78)),
      line: cpPinkLine,
    );
    if (p.ink) {
      c.drawLine(
        const Offset(58, 56.4),
        const Offset(56.2, 63.6),
        cpStroke(cpGold, 2),
      );
      c.drawOval(
        const Rect.fromLTWH(18, 57.6, 9, 4),
        cpFill(const Color(0x80FFFFFF)),
      );
    }
    // Headlamp and grip.
    p.shape(
      cpOval(77, 45, 4.6, 4.4),
      cpFill(const Color(0xFFFFF0A8)),
      line: line,
    );
    p.tube(
      Path()
        ..moveTo(65, 41)
        ..lineTo(73, 40),
      4,
      const Color(0xFF4A4152),
      const Color(0xFF1B1420),
    );
    p.at(
      Offset(44, 29.5 - .4 * hop),
      () {
        cpHead(
          p,
          girl: true,
          lips: CpLips.open,
          turn: .85,
          gaze: const Offset(1, 0),
          blink: cpBlink(t),
          flowers: -1,
        );
      },
      sx: .96,
      turn: .05 + .03 * cpWave(t),
    );
    cpArm(
      p,
      const Offset(45, 51),
      const Offset(54, 54),
      const Offset(66, 42.4),
      girl: true,
    );
    c.restore();
    _wheel(p, const Offset(26, 73.4), 8, 2 * pi * t);
    _wheel(p, const Offset(76, 73.4), 8, 2 * pi * t);
  });
}

// ------------------------------------------------------------------ Hindi

/// Namaste, from him, against a festival-blue badge.
void hiHello(Canvas c, double t) {
  final k = cpEase(t);
  cpSticker(c, (p) {
    _marigold(
      p,
      t,
      const [Color(0xFF8ED8FF), Color(0xFF3F9DEB)],
      const Color(0xFF1C5795),
      const Color(0xFFCBEDFF),
    );
    _solo(
      p,
      t,
      girl: false,
      wear: _orange,
      look: CpLook.happy,
      lips: CpLips.open,
      tilt: -.06 * k,
      squash: .02 * k,
      blush: 1.15,
    );
    cpArm(
      p,
      const Offset(41, 59),
      const Offset(30, 71),
      const Offset(46, 69),
      girl: false,
      wear: _orange,
    );
    cpArm(
      p,
      const Offset(59, 59),
      const Offset(70, 71),
      const Offset(54, 69),
      girl: false,
      wear: _orange,
    );
    _namaste(p, Offset(50, 65 - k), girl: false);
  });
}

/// Mast! Both of them mid-dance.
void hiMast(Canvas c, double t) {
  final w = cos(2 * pi * t), hop = cpWave(t, 2).abs();
  cpSticker(c, (p) {
    p.pad(cpOval(50, 56, 16, 12));
    for (final girl in [false, true]) {
      final s = girl ? -1.0 : 1.0;
      final wear = girl ? _sunny : _violet;
      p.at(Offset(50 + 20 * s, 78 - 3 * hop), () {
        // Local origin at the feet.
        p.at(
          const Offset(0, -25),
          () => girl ? cpGirlBody(p, wear) : cpBoyBody(p, wear),
          sx: .82,
        );
        if (girl) cpPlait(p, const Offset(-14, -30), 1.6 * w, links: 3);
        cpArm(
          p,
          Offset(7.5 * -s, -20),
          Offset(17 * -s, -14),
          Offset(11 * -s, -9 - 2 * w),
          girl: girl,
          wear: wear,
          w: 5.4,
        );
        cpArm(
          p,
          Offset(7.5 * s, -20),
          Offset(25 * s, -26),
          Offset(20 * s, -51 - 3 * w * s),
          girl: girl,
          wear: wear,
          w: 5.4,
        );
        p.at(
          Offset(0, -41),
          () {
            cpHead(
              p,
              girl: girl,
              look: girl ? CpLook.happy : CpLook.wink,
              lips: CpLips.open,
              turn: -.4 * s,
              flowers: -1,
            );
          },
          turn: .1 * w,
          sx: .78,
        );
      }, turn: .055 * w * s);
    }
    _note(
      p,
      Offset(50, 13 - 2 * w),
      .2 * w,
      const Color(0xFFFF5F93),
      const Color(0xFF9C1D4F),
    );
  });
}

final _handi = Path()
  ..moveTo(26, 62)
  ..cubicTo(18, 74, 28, 82, 50, 82)
  ..cubicTo(72, 82, 82, 74, 74, 62)
  ..close();
final _clay = Paint()
  ..shader = ui.Gradient.linear(
    const Offset(22, 0),
    const Offset(78, 0),
    const [Color(0xFFD9743F), Color(0xFFF39A62), Color(0xFFB9552A)],
    const [0, .35, 1],
  );

/// Khana khaya? He started on the biryani without you.
void hiAte(Canvas c, double t) {
  final chew = cpWave(t, 3);
  const line = Color(0xFF7A3212);
  cpSticker(c, (p) {
    _solo(
      p,
      t,
      girl: false,
      wear: _lime,
      shift: Offset.zero,
      look: CpLook.happy,
      squash: .02 * chew,
      blush: 1.35,
      tilt: .03 * cpWave(t),
      onHead: () {
        if (!p.ink) return;
        // A grain that missed.
        p.at(
          const Offset(6.8, 14.4),
          () => c.drawPath(cpOval(0, 0, 1.7, 1), cpFill(Colors.white)),
          turn: -.5,
        );
      },
    );
    // Rice heaped over the rim.
    p.shape(
      Path()
        ..moveTo(28, 63)
        ..cubicTo(30, 54, 40, 50, 50, 50.5)
        ..cubicTo(60, 50, 70, 54, 72, 63)
        ..close(),
      cpDown(50, 64, const Color(0xFFFFE08A), const Color(0xFFF5AE3C)),
      line: const Color(0xFFA0640F),
    );
    if (p.ink) {
      for (final (x, y, a, col) in const [
        (38.0, 57.0, .4, Color(0xFFFFFBEA)),
        (45.0, 54.0, -.5, Color(0xFFFFFBEA)),
        (55.0, 54.4, .6, Color(0xFFFFFBEA)),
        (62.0, 57.6, -.3, Color(0xFFFFFBEA)),
        (50.0, 58.0, .1, Color(0xFFE8642B)),
        (43.0, 59.0, .9, Color(0xFF4DB04A)),
        (58.0, 59.4, -.8, Color(0xFF4DB04A)),
      ]) {
        p.at(
          Offset(x, y),
          () => c.drawPath(cpOval(0, 0, 2.7, 1.25), cpFill(col)),
          turn: a,
        );
      }
    }
    p.shape(_handi, _clay, line: line);
    p.tube(
      Path()
        ..moveTo(26, 63)
        ..quadraticBezierTo(50, 67, 74, 63),
      5,
      const Color(0xFFF2A06A),
      line,
    );
    if (p.ink) {
      c.drawPath(
        Path()
          ..moveTo(26, 72)
          ..quadraticBezierTo(50, 78, 74, 72),
        cpStroke(const Color(0xFFFFE3B0), 2),
      );
    }
    // A loaded spoon, on its way up.
    final lift = 2.4 * cpWave(t);
    p.at(Offset(84, 48 + lift), () {
      p.tube(
        Path()
          ..moveTo(0, 14)
          ..lineTo(0, -4),
        3.4,
        const Color(0xFFDDE3EA),
        const Color(0xFF56657A),
      );
      p.shape(
        cpOval(0, -8, 5.6, 5),
        cpFill(const Color(0xFFFFD36E)),
        line: const Color(0xFFA0640F),
      );
      if (p.ink) {
        c.drawPath(cpOval(-1.4, -9, 2, 1), cpFill(Colors.white));
        c.drawPath(cpOval(1.8, -6.8, 1.8, 1), cpFill(const Color(0xFF4DB04A)));
      }
    });
    cpArm(
      p,
      const Offset(60, 57),
      const Offset(78, 68),
      Offset(84, 58 + lift),
      girl: false,
      wear: _lime,
    );
    p.shape(cpOval(23, 67, 4.4, 4.4), cpFill(cpBoyHand), line: cpSkinLine);
    _steam(p, t, const Offset(14, 54), gap: 7, count: 2);
  });
}

/// Theek hai, sealed with a wink and an OK sign.
void hiOk(Canvas c, double t) {
  final k = cpEase(t);
  cpSticker(c, (p) {
    _solo(
      p,
      t,
      girl: true,
      wear: _violet,
      shift: const Offset(-10, 0),
      look: k > .3 ? CpLook.wink : CpLook.open,
      lips: CpLips.open,
      tilt: .09 * k,
      turn: .2,
      flowers: -1,
    );
    cpArm(
      p,
      const Offset(32, 60),
      const Offset(19, 68),
      const Offset(32, 71),
      girl: true,
      wear: _violet,
    );
    final hand = Offset(80, 50 - 2.5 * k);
    cpArm(
      p,
      const Offset(49, 60),
      const Offset(74, 76),
      hand + const Offset(0, 5),
      girl: true,
      wear: _violet,
    );
    p.at(
      hand,
      () {
        for (final (x, y, a) in const [
          (7.0, -8.0, .5),
          (3.6, -11.0, .18),
          (-.6, -11.0, -.12),
        ]) {
          p.tube(
            Path()
              ..moveTo(2.4, 1)
              ..lineTo(x + a * 2, y),
            5,
            cpGirlHand,
            cpSkinLine,
          );
        }
        p.shape(cpOval(3, 3.4, 5, 4.6), cpFill(cpGirlHand), line: cpSkinLine);
        p.shape(cpOval(-4, -.6, 6, 5.8), cpFill(cpGirlHand), line: cpSkinLine);
        if (p.ink) {
          c.drawOval(
            const Rect.fromLTWH(-6.6, -3, 5.2, 5),
            cpFill(Colors.white),
          );
          c.drawOval(
            const Rect.fromLTWH(-6.6, -3, 5.2, 5),
            cpStroke(cpSkinLine, 1.1),
          );
        }
      },
      sx: 1.1,
      turn: .08 * k,
    );
    _spark(p, Offset(88, 25), 3 + 3 * k);
  });
}

/// Arre yaar! One long-suffering facepalm.
void hiYaar(Canvas c, double t) {
  final w = cpWave(t);
  cpSticker(c, (p) {
    _solo(
      p,
      t,
      girl: false,
      wear: _blue,
      look: CpLook.cross,
      lips: CpLips.wavy,
      tilt: -.09 + .035 * w,
      turn: -.1,
      blush: 1.1,
      gaze: const Offset(-.6, .4),
    );
    cpArm(
      p,
      const Offset(41, 60),
      const Offset(26, 66),
      const Offset(38, 71),
      girl: false,
      wear: _blue,
    );
    // The palm, fingers spread over his brow.
    p.at(Offset(60 + w * .6, 34.5 - w * .4), () {
      cpArm(
        p,
        const Offset(0, 27),
        const Offset(27, 26),
        const Offset(7, 7),
        girl: false,
        wear: _blue,
        w: 6.4,
      );
      for (final (x, y) in const [(-13.5, 1.0), (-13.0, -5.0), (-9.0, -10.4)]) {
        p.tube(
          Path()
            ..moveTo(1, 3)
            ..lineTo(x, y),
          6.4,
          cpBoyHand,
          cpSkinLine,
        );
      }
      p.shape(cpOval(2, 2.6, 8.8, 8), cpFill(cpBoyHand), line: cpSkinLine);
      if (p.ink) p.c.drawCircle(const Offset(.6, 2), 7, cpFill(cpBoyHand));
    });
    // Steam from the ears.
    for (final s in [-1.0, 1.0]) {
      for (final ph in [.25, .75]) {
        final u = (t + ph) % 1.0;
        final r = 4.4 * sin(pi * u);
        if (r > 1) {
          p.shape(
            cpOval(50 + (33 + 7 * u) * s, 22 - 8 * u, r, r * .9),
            cpFill(const Color(0xFFFFC9CF)),
            line: const Color(0xFFD9546E),
            w: 1.1,
          );
        }
      }
    }
  });
}

/// Shukriya, with an old-fashioned adaab.
void hiThanks(Canvas c, double t) {
  final k = cpEase(t);
  cpSticker(c, (p) {
    _solo(
      p,
      t,
      girl: true,
      wear: _peacock,
      look: CpLook.shut,
      tilt: .05 + .07 * k,
      squash: .025 * k,
      blush: 1.3,
      flowers: -1,
    );
    cpArm(
      p,
      const Offset(42, 60),
      const Offset(30, 69),
      const Offset(47, 68),
      girl: true,
      wear: _peacock,
    );
    p.at(Offset(65.5 + 2 * k, 27 + 2 * k), () {
      cpArm(
        p,
        const Offset(-7, 32),
        const Offset(27, 34),
        const Offset(8, 7),
        girl: true,
        wear: _peacock,
      );
      p.at(Offset.zero, () {
        p.shape(_salute, cpFill(cpGirlHand), line: cpSkinLine);
      }, turn: -.75);
    });
    cpFloaty(p, t, const Offset(15, 30), 5, .5, rise: 12);
    cpFloaty(p, t, const Offset(88, 26), 4, .8, rise: 10);
  });
}

final _salute = Path()
  ..moveTo(-3, 10)
  ..cubicTo(-6, 4, -5, -6, -2, -10)
  ..cubicTo(0, -12.6, 4, -11, 4.6, -6)
  ..cubicTo(5.4, 0, 6, 5, 4.6, 10)
  ..quadraticBezierTo(1, 13, -3, 10)
  ..close();

final _chaiFill = cpDown(
  52,
  80,
  const Color(0xFFE9A45C),
  const Color(0xFFB9682A),
);

/// Chai? A cutting glass big enough for two hands.
void hiChai(Canvas c, double t) {
  final b = cpWave(t);
  const line = Color(0xFF6B4A3A);
  cpSticker(c, (p) {
    _solo(
      p,
      t,
      girl: true,
      wear: _crimson,
      shift: const Offset(0, -1),
      look: CpLook.shut,
      tilt: .04 * b,
      squash: .02 * b,
      blush: 1.3,
      flowers: 1,
    );
    p.at(Offset(50, 66 - b), () {
      final glass = Path()
        ..moveTo(-13, -12)
        ..lineTo(-10, 13)
        ..quadraticBezierTo(0, 16, 10, 13)
        ..lineTo(13, -12)
        ..close();
      p.shape(glass, cpFill(const Color(0xFFEAF6FA)), line: line);
      if (p.ink) {
        c.save();
        c.translate(0, -66);
        c.drawPath(
          Path()
            ..moveTo(-11.2, 60)
            ..lineTo(-9, 77.4)
            ..quadraticBezierTo(0, 80, 9, 77.4)
            ..lineTo(11.2, 60)
            ..close(),
          _chaiFill,
        );
        c.restore();
        c.drawOval(
          const Rect.fromLTWH(-11.4, -8.6, 22.8, 5),
          cpFill(const Color(0xFFF6CD98)),
        );
        for (final x in [-4.6, 0.0, 4.6]) {
          c.drawLine(
            Offset(x * 1.1, -1),
            Offset(x * .9, 11.6),
            cpStroke(const Color(0x59FFFFFF), 1.8),
          );
        }
      }
      p.shape(
        cpOval(0, -12, 13, 3),
        cpFill(const Color(0xCCF7FCFF)),
        line: line,
      );
    });
    cpArm(
      p,
      const Offset(42, 58),
      const Offset(26, 66),
      Offset(38.5, 68 - b),
      girl: true,
      wear: _crimson,
    );
    cpArm(
      p,
      const Offset(58, 58),
      const Offset(74, 66),
      Offset(61.5, 68 - b),
      girl: true,
      wear: _crimson,
    );
    _steam(p, t, const Offset(87, 40), gap: 8, count: 2);
    _steam(p, t, const Offset(13, 32), gap: 8, count: 2);
  });
}

final _autoBody = Path()
  ..moveTo(17, 53)
  ..lineTo(83, 53)
  ..cubicTo(87, 60, 88, 67, 86, 74)
  ..quadraticBezierTo(68, 78, 50, 78)
  ..quadraticBezierTo(32, 78, 14, 74)
  ..cubicTo(12, 67, 13, 60, 17, 53)
  ..close();
final _autoTop = Path()
  ..moveTo(15, 56)
  ..cubicTo(14, 30, 18, 9, 30, 7.6)
  ..quadraticBezierTo(50, 4, 70, 7)
  ..cubicTo(82, 9, 86, 30, 85, 56)
  ..close();
final _autoWindow = Path()
  ..moveTo(21, 56)
  ..cubicTo(20, 34, 23, 18, 32, 16)
  ..quadraticBezierTo(50, 13.6, 68, 16)
  ..cubicTo(77, 18, 80, 34, 79, 56)
  ..close();
final _autoYellow = cpDown(
  5,
  50,
  const Color(0xFFFFE16B),
  const Color(0xFFFFB51F),
);
final _autoGreen = cpDown(
  48,
  78,
  const Color(0xFF4CCB78),
  const Color(0xFF1B8A4C),
);

/// Chalo! Squeezed into one auto and off.
void hiChalo(Canvas c, double t) {
  final hop = cpWave(t, 2).abs(), w = cpWave(t);
  const line = Color(0xFF12522E);
  cpSticker(c, (p) {
    for (final s in [-1.0, 1.0]) {
      _wheel(p, Offset(50 + 27 * s, 75.5), 6, 0);
    }
    p.at(Offset(50, 78 - 2 * hop), () {
      c.translate(-50, -78);
      p.shape(_autoTop, _autoYellow, line: cpGoldLine);
      if (p.ink) {
        c.drawPath(_autoWindow, cpFill(const Color(0xFF6C4A9C)));
        c.drawLine(
          const Offset(30, 10.6),
          const Offset(48, 9.4),
          cpStroke(const Color(0xB3FFFFFF), 2),
        );
      }
      p.at(
        Offset(66, 35.6 - hop),
        () {
          cpHead(
            p,
            girl: false,
            look: CpLook.happy,
            lips: CpLips.open,
            turn: -.2,
          );
        },
        sx: .67,
        turn: .05 * w,
      );
      p.at(
        Offset(34.6, 36.4 + hop),
        () {
          cpHead(
            p,
            girl: true,
            lips: CpLips.open,
            turn: .2,
            blink: cpBlink(t),
            flowers: -1,
          );
        },
        sx: .67,
        turn: .05 * w,
      );
      p.shape(_autoBody, _autoGreen, line: line);
      if (p.ink) {
        c.drawPath(
          Path()
            ..moveTo(16.6, 58.4)
            ..quadraticBezierTo(50, 61, 83.4, 58.4),
          cpStroke(const Color(0xFFFFD447), 3.4),
        );
        for (final s in [-1.0, 1.0]) {
          c.drawCircle(
            Offset(50 + 25 * s, 67),
            3.2,
            cpFill(const Color(0xFFFF9A3D)),
          );
          c.drawCircle(Offset(50 + 25 * s, 67), 3.2, cpStroke(line, 1.1));
        }
      }
      p.shape(
        cpOval(50, 68, 6.8, 6.6),
        cpGlow(const Offset(48, 66), 9, const [
          Colors.white,
          Color(0xFFFFE68A),
        ]),
        line: line,
      );
      for (final (x, girl) in const [(21.5, true), (78.5, false)]) {
        p.shape(
          cpOval(x, 53.4, 4, 3.6),
          cpFill(girl ? cpGirlHand : cpBoyHand),
          line: cpSkinLine,
        );
      }
    }, turn: .035 * w);
    cpFloaty(p, t, const Offset(88, 20), 4, .5, rise: 8);
  });
}

/// Art for every sticker in the Tamil, Hindi and Telugu packs, by sticker id.
const lingoArt = <String, StickerArt>{
  'ta_hello': taHello,
  'ta_semma': taSemma,
  'ta_ate': taAte,
  'ta_ok': taOk,
  'ta_aiyo': taAiyo,
  'ta_thanks': taThanks,
  'ta_kaapi': taKaapi,
  'ta_coming': taComing,
  'hi_hello': hiHello,
  'hi_mast': hiMast,
  'hi_ate': hiAte,
  'hi_ok': hiOk,
  'hi_yaar': hiYaar,
  'hi_thanks': hiThanks,
  'hi_chai': hiChai,
  'hi_chalo': hiChalo,
  'te_hello': teHello,
  'te_super': teSuper,
  'te_ate': teAte,
  'te_ok': teOk,
  'te_ayyo': teAyyo,
  'te_thanks': teThanks,
  'te_love': teLove,
  'te_miss': teMiss,
  'te_coming': teComing,
  'te_where': teWhere,
  'te_night': teNight,
  'te_tea': teTea,
};
