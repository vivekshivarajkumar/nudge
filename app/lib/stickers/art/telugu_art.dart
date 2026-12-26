part of 'lingo_art.dart';

// The same two, in Telugu.

final _panche = CpOutfit(
  const Color(0xFFFFFFFF),
  const Color(0xFFF3E3BE),
  const Color(0xFFA9812F),
  sleeve: const Color(0xFFFFFAEC),
  sleeveLine: const Color(0xFFA9812F),
);
final _rani = CpOutfit(
  const Color(0xFFFF5FA8),
  const Color(0xFFC81E78),
  const Color(0xFF7A0F48),
  sleeve: const Color(0xFF2FAF7A),
  sleeveLine: const Color(0xFF125A3B),
  sash: const Color(0xFFFFD25E),
);
final _denim = CpOutfit(
  const Color(0xFF7FA7E8),
  const Color(0xFF4468BE),
  const Color(0xFF243A78),
  sleeve: const Color(0xFF6A92DA),
  sleeveLine: const Color(0xFF243A78),
);

final _mangoLeaf = Path()
  ..moveTo(0, 0)
  ..cubicTo(4.6, 3, 4.4, 9, 0, 14)
  ..cubicTo(-4.4, 9, -4.6, 3, 0, 0)
  ..close();

/// Namaskaram, under a doorway of mango leaves.
void teHello(Canvas c, double t) {
  final w = cpWave(t), k = cpEase(t);
  cpSticker(c, (p) {
    _solo(
      p,
      t,
      girl: false,
      wear: _panche,
      shift: const Offset(0, 1),
      lips: CpLips.open,
      look: CpLook.happy,
      tilt: .04 * w,
      blush: 1.2,
    );
    for (final s in [-1.0, 1.0]) {
      cpArm(
        p,
        Offset(50 + 8 * s, 60),
        Offset(50 + 19 * s, 71),
        Offset(50 + 4 * s, 70),
        girl: false,
        wear: _panche,
      );
    }
    _namaste(p, Offset(50, 66 - k), girl: false);
    // The thoranam hangs from side to side, over everything.
    double sag(double x) => 10 - 5 * (x - 50) * (x - 50) / (44 * 44);
    for (final (i, x) in const [11.0, 22.0, 78.0, 89.0].indexed) {
      p.at(
        Offset(x, sag(x)),
        () {
          p.shape(
            _mangoLeaf,
            cpDown(0, 14, const Color(0xFF7ED957), const Color(0xFF2E9E4C)),
            line: const Color(0xFF17602C),
          );
          if (p.ink) {
            c.drawLine(
              const Offset(0, 2.5),
              const Offset(0, 11),
              cpStroke(const Color(0xFFC6F2A8), 1),
            );
          }
        },
        turn: .1 * cpWave(t, 1, i * .2),
        sx: 1.25,
      );
    }
    p.tube(
      Path()
        ..moveTo(7, 6)
        ..quadraticBezierTo(50, 15, 93, 6),
      2.6,
      const Color(0xFFE9A23B),
      cpGoldLine,
      1.1,
    );
    for (final x in [15.0, 85.0]) {
      p.shape(
        cpOval(x, sag(x) + 1, 4.4, 4.2),
        cpFill(const Color(0xFFFFA62B)),
        line: const Color(0xFF9A4408),
      );
      if (p.ink) {
        c.drawCircle(
          Offset(x, sag(x) + 1),
          1.8,
          cpFill(const Color(0xFFFFD96B)),
        );
      }
    }
  });
}

/// Adirindi! Shades on, arms up, sparks everywhere.
void teSuper(Canvas c, double t) {
  final hop = cpWave(t, 2).abs(), w = cpWave(t);
  cpSticker(c, (p) {
    for (var i = 0; i < 6; i++) {
      final a = -pi + pi * (i + .5) / 6;
      final u = (t * 2 + i / 6) % 1.0;
      _spark(
        p,
        const Offset(50, 42) + Offset(cos(a) * 40, sin(a) * 32),
        6.2 * sin(pi * u),
      );
    }
    c.save();
    c.translate(0, 1 - 3 * hop);
    _solo(
      p,
      t,
      girl: true,
      wear: _rani,
      lips: CpLips.open,
      tilt: .07 * w,
      blush: 1.2,
      onHead: () => _shades(p),
    );
    for (final s in [-1.0, 1.0]) {
      cpArm(
        p,
        Offset(50 + 9 * s, 60),
        Offset(50 + 31 * s, 66),
        Offset(50 + 33 * s, 47 - 2 * w * s),
        girl: true,
        wear: _rani,
      );
    }
    c.restore();
  });
}

/// Tinnava? A ball of hot rice, held out for you.
void teAte(Canvas c, double t) {
  final k = cpEase(t);
  const steelLine = Color(0xFF56657A);
  cpSticker(c, (p) {
    _solo(
      p,
      t,
      girl: true,
      wear: _rani,
      shift: const Offset(-8, -1),
      tilt: .05 * k,
      turn: .25,
      gaze: const Offset(.8, .2),
      lips: CpLips.open,
      blink: cpBlink(t),
      flowers: 1,
    );
    // Plate with rice, pappu, a red pickle and a papad.
    p.shape(cpOval(40, 73, 31, 8), cpSteel, line: steelLine);
    if (p.ink) {
      c.drawOval(
        const Rect.fromLTWH(14, 67.6, 52, 10),
        cpStroke(const Color(0x8056657A), 1),
      );
    }
    p.shape(
      cpOval(24, 67, 9.5, 8),
      cpFill(const Color(0xFFFFD98A)),
      line: cpGoldLine,
      w: 1.1,
    );
    p.shape(
      Path()
        ..moveTo(28, 72)
        ..cubicTo(29, 60, 53, 60, 54, 72)
        ..quadraticBezierTo(41, 76, 28, 72)
        ..close(),
      cpFill(Colors.white),
      line: cpCreamLine,
    );
    p.shape(
      cpOval(41, 64.6, 6.4, 3),
      cpFill(const Color(0xFFFFC23D)),
      line: cpGoldLine,
      w: 1,
    );
    p.shape(
      cpOval(60, 70, 5.4, 3.6),
      cpFill(const Color(0xFFE23B2E)),
      line: const Color(0xFF8A1429),
      w: 1.1,
    );
    if (p.ink) {
      for (final (x, y) in const [(33.0, 69.0), (38.0, 71.0), (49.0, 69.6)]) {
        c.drawLine(
          Offset(x, y),
          Offset(x + 2, y - .8),
          cpStroke(cpCreamLine, 1),
        );
      }
      c.drawCircle(
        const Offset(58.4, 69),
        1.1,
        cpFill(const Color(0xFFFFB199)),
      );
    }
    // The bite on its way to you.
    final hand = Offset(78 + 2 * k, 50 - 2 * k);
    cpArm(
      p,
      const Offset(50, 60),
      const Offset(72, 66),
      hand + const Offset(-1, 4),
      girl: true,
      wear: _rani,
    );
    p.shape(
      cpOval(hand.dx + 1, hand.dy - 4, 7, 6.4),
      cpFill(const Color(0xFFFFF3D0)),
      line: cpCreamLine,
    );
    if (p.ink) {
      for (final (dx, dy, col) in const [
        (-2.0, -5.6, Color(0xFFFFC23D)),
        (3.0, -3.0, Color(0xFFE8642B)),
        (.6, -7.4, Color(0xFFFFFFFF)),
      ]) {
        c.drawCircle(hand + Offset(dx, dy), 1.2, cpFill(col));
      }
    }
    _steam(p, t, hand + const Offset(1, -13), gap: 7, count: 2);
  });
}

/// Sare, with a thumb and a wink.
void teOk(Canvas c, double t) {
  final k = cpEase(t);
  cpSticker(c, (p) {
    _solo(
      p,
      t,
      girl: false,
      wear: _denim,
      shift: const Offset(-8, 0),
      look: k > .3 ? CpLook.wink : CpLook.open,
      lips: CpLips.open,
      tilt: .1 * k,
      turn: .15,
    );
    cpArm(
      p,
      const Offset(33, 60),
      const Offset(20, 68),
      const Offset(32, 72),
      girl: false,
      wear: _denim,
    );
    final hand = Offset(80, 54 - 3 * k);
    cpArm(
      p,
      const Offset(51, 60),
      const Offset(72, 78),
      hand + const Offset(0, 4),
      girl: false,
      wear: _denim,
    );
    _thumb(p, hand, girl: false, size: 1.5, turn: .1 * k, flip: true);
    _spark(p, const Offset(88, 26), 3 + 3.4 * k);
    _spark(p, const Offset(76, 18), 5 - 3 * k);
  });
}

/// Ayyo! Both hands on his head.
void teAyyo(Canvas c, double t) {
  final sh = cpWave(t, 3);
  cpSticker(c, (p) {
    final x = 1.1 * sh;
    _solo(
      p,
      t,
      girl: false,
      wear: _sunny,
      shift: Offset(x, 2),
      tilt: .025 * sh,
      look: CpLook.puppy,
      lips: CpLips.oh,
      blush: .8,
    );
    for (final s in [-1.0, 1.0]) {
      cpArm(
        p,
        Offset(50 + 9 * s + x, 62),
        Offset(50 + 45 * s, 52),
        Offset(50 + 16 * s + x, 17),
        girl: false,
        wear: _sunny,
      );
      for (final dy in [0.0, 4.0]) {
        final u = (t * 2 + dy / 8) % 1.0;
        _drop(
          p,
          Offset(50 + (37 + 4 * u) * s, 18 + dy * 3 - 6 * u),
          3.8 * sin(pi * u),
          .6 * s,
        );
      }
    }
  });
}

/// Dhanyavadalu, hands on her heart.
void teThanks(Canvas c, double t) {
  final k = cpEase(t);
  cpSticker(c, (p) {
    _marigold(
      p,
      t,
      const [Color(0xFFFFC4DC), Color(0xFFFF8FB8)],
      cpPinkLine,
      const Color(0xFFFFE6F0),
    );
    _solo(
      p,
      t,
      girl: true,
      wear: _peacock,
      look: CpLook.happy,
      tilt: -.08 + .04 * k,
      squash: .02 * k,
      blush: 1.35,
    );
    for (final s in [-1.0, 1.0]) {
      cpArm(
        p,
        Offset(50 + 8 * s, 60),
        Offset(50 + 20 * s, 73),
        Offset(50 + 2.6 * s, 65 + s),
        girl: true,
        wear: _peacock,
      );
    }
    cpFloaty(p, t, const Offset(83, 44), 5, .1, rise: 16);
    cpFloaty(p, t, const Offset(17, 42), 4.2, .6, rise: 16);
  });
}

/// Nuvvante ishtam. The two of them, one heart held between them.
void teLove(Canvas c, double t) {
  final b = cpWave(t), beat = cpEase(t, 2);
  cpSticker(c, (p) {
    p.pad(cpOval(50, 56, 20, 16));
    for (final girl in [false, true]) {
      final s = girl ? -1.0 : 1.0;
      final wear = girl ? _rani : _panche;
      p.at(Offset(50 + 20 * s, 79), () {
        p.at(
          const Offset(0, -25),
          () => girl ? cpGirlBody(p, wear) : cpBoyBody(p, wear),
          sx: .82,
        );
        if (girl) cpPlait(p, const Offset(-15, -31), b, links: 3);
        p.at(
          const Offset(0, -42),
          () => cpHead(
            p,
            girl: girl,
            look: girl ? CpLook.shut : CpLook.happy,
            turn: -.45 * s,
            blush: 1.35,
            flowers: -1,
          ),
          turn: (-.12 - .02 * b) * s,
          sx: .8,
        );
      });
    }
    cpHeart(p, Offset(50, 66), 12.5 + 1.4 * beat);
    for (final girl in [false, true]) {
      final s = girl ? -1.0 : 1.0;
      cpArm(
        p,
        Offset(50 + 24 * s, 60),
        Offset(50 + 27 * s, 73),
        Offset(50 + 11 * s, 71),
        girl: girl,
        wear: girl ? _rani : _panche,
        w: 5.6,
      );
    }
    cpFloaty(p, t, const Offset(50, 24), 5, .2, rise: 12);
    cpFloaty(p, t, const Offset(12, 20), 3.4, .7, rise: 9);
    cpFloaty(p, t, const Offset(88, 20), 3.4, .45, rise: 9);
  });
}

final _cloud = Path()
  ..moveTo(-15, 9)
  ..cubicTo(-25, 9, -25, -4, -16, -5)
  ..cubicTo(-16, -16, -3, -19, 2, -12)
  ..cubicTo(9, -18, 20, -12, 17, -4)
  ..cubicTo(25, -2, 24, 9, 15, 9)
  ..cubicTo(9, 14, -8, 14, -15, 9)
  ..close();

/// Gurtostunnav. He is on her mind, in a cloud of his own.
void teMiss(Canvas c, double t) {
  final b = cpWave(t);
  const line = Color(0xFF7D8FC4);
  cpSticker(c, (p) {
    _solo(
      p,
      t,
      girl: true,
      wear: _violet,
      shift: const Offset(-15, 2),
      look: CpLook.puppy,
      lips: CpLips.tiny,
      tilt: -.07 + .02 * b,
      turn: .3,
      gaze: const Offset(.8, -.9),
      blink: cpBlink(t),
      blush: 1.2,
      flowers: 1,
    );
    // Chin on her hand.
    cpArm(
      p,
      const Offset(43, 62),
      const Offset(57, 74),
      const Offset(47, 54),
      girl: true,
      wear: _violet,
    );
    cpArm(
      p,
      const Offset(27, 62),
      const Offset(24, 74),
      const Offset(40, 73),
      girl: true,
      wear: _violet,
    );
    for (final (x, y, r) in const [(62.0, 45.0, 2.4), (67.0, 39.0, 3.4)]) {
      p.shape(cpOval(x, y, r, r), cpFill(Colors.white), line: line);
    }
    p.at(Offset(73, 22 + .9 * b), () {
      p.shape(_cloud, cpFill(Colors.white), line: line, w: 1);
      p.at(
        const Offset(0, -.6),
        () => cpHead(p, girl: false, look: CpLook.happy, blush: 1.3),
        sx: .42,
        turn: .06 * b,
      );
    }, sx: 1.02);
    cpFloaty(p, t, const Offset(80, 60), 4.6, .3, rise: 12);
  });
}

final _busRed = cpDown(
  28,
  72,
  const Color(0xFFFF6A55),
  const Color(0xFFD3262E),
);

/// Vastunna! Hanging out of the bus, waving.
void teComing(Canvas c, double t) {
  final hop = cpWave(t, 2).abs(), w = cpWave(t, 2);
  const line = Color(0xFF7A0F1C);
  cpSticker(c, (p) {
    for (final (y, ph) in const [(46.0, 0.0), (58.0, .5)]) {
      final u = (t * 2 + ph) % 1.0;
      p.tube(
        Path()
          ..moveTo(9 - 4 * u, y)
          ..lineTo(15 - 4 * u, y),
        3,
        const Color(0xFFFFC23D),
        cpGoldLine,
      );
    }
    c.save();
    c.translate(0, -1.3 * hop);
    // Him, out of the window up to the shoulders.
    p.at(
      const Offset(43, 52),
      () => cpBoyBody(p, _sunny),
      sx: .8,
      sy: .5, // the rest is inside
    );
    p.shape(
      Path()..addRRect(
        RRect.fromRectAndCorners(
          const Rect.fromLTWH(17, 50, 76, 23),
          topLeft: const Radius.circular(4),
          topRight: const Radius.circular(9),
          bottomLeft: const Radius.circular(6),
          bottomRight: const Radius.circular(7),
        ),
      ),
      _busRed,
      line: line,
    );
    // Roof, posts and windscreen.
    p.shape(
      Path()
        ..moveTo(60, 50)
        ..lineTo(60, 27)
        ..lineTo(86, 27)
        ..cubicTo(91, 32, 93, 42, 93, 50)
        ..close(),
      cpFill(const Color(0xFFBFE9F7)),
      line: line,
    );
    p.shape(
      Path()..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(58, 21, 32, 8),
          const Radius.circular(3.4),
        ),
      ),
      _busRed,
      line: line,
    );
    if (p.ink) {
      c.drawLine(
        const Offset(68, 32),
        const Offset(65, 43),
        cpStroke(const Color(0xB3FFFFFF), 2.4),
      );
      c.drawLine(
        const Offset(78, 29),
        const Offset(79, 50),
        cpStroke(line, 1.6),
      );
      c.drawLine(
        const Offset(19, 60),
        const Offset(91, 60),
        cpStroke(const Color(0xFFFFF0D0), 3.4),
      );
      c.drawLine(
        const Offset(24, 67),
        const Offset(70, 67),
        cpStroke(const Color(0x55FFFFFF), 1.4),
      );
    }
    p.shape(
      cpOval(90, 66, 3, 3),
      cpFill(const Color(0xFFFFE36B)),
      line: cpGoldLine,
      w: 1,
    );
    p.at(
      Offset(43, 32),
      () => cpHead(
        p,
        girl: false,
        look: CpLook.happy,
        lips: CpLips.open,
        turn: .3,
        blush: 1.2,
      ),
      sx: .86,
      turn: .05 * w,
    );
    cpArm(
      p,
      const Offset(35, 54),
      const Offset(17, 53),
      Offset(14 + 2 * w, 32),
      girl: false,
      wear: _sunny,
      w: 5.6,
    );
    p.shape(cpOval(52, 51, 3.6, 3), cpFill(cpBoyHand), line: cpSkinLine);
    c.restore();
    _wheel(p, const Offset(33, 74), 7, 2 * pi * t);
    _wheel(p, const Offset(76, 74), 7, 2 * pi * t);
  });
}

final _pinPath = Path()
  ..moveTo(0, 0)
  ..cubicTo(-3, -7, -10.5, -11, -10.5, -19)
  ..cubicTo(-10.5, -25.4, -5.8, -30, 0, -30)
  ..cubicTo(5.8, -30, 10.5, -25.4, 10.5, -19)
  ..cubicTo(10.5, -11, 3, -7, 0, 0)
  ..close();

/// Ekkadunnav? Hand to her brow, looking for your pin.
void teWhere(Canvas c, double t) {
  final w = cpWave(t), hop = cpWave(t, 2).abs();
  cpSticker(c, (p) {
    _solo(
      p,
      t,
      girl: true,
      wear: _orange,
      shift: const Offset(-13, 0),
      turn: .35 + .15 * w,
      gaze: Offset(.7 + .3 * w, 0),
      lips: CpLips.oh,
      tilt: .03 * w,
      flowers: 1,
    );
    cpArm(
      p,
      const Offset(28, 60),
      const Offset(15, 68),
      const Offset(28, 72),
      girl: true,
      wear: _orange,
    );
    cpArm(
      p,
      const Offset(46, 60),
      const Offset(72, 52),
      const Offset(53, 23),
      girl: true,
      wear: _orange,
    );
    // The hand lies flat over her eyes.
    p.at(const Offset(49, 21.5), () {
      p.shape(cpOval(0, 0, 9, 3.7), cpFill(cpGirlHand), line: cpSkinLine);
    }, turn: .2);
    p.shape(cpOval(82, 74, 8 - 2 * hop, 2.6), cpFill(const Color(0xFFD9B8C6)));
    p.at(Offset(82, 73 - 7 * hop), () {
      p.shape(
        _pinPath,
        cpGlow(
          const Offset(-3, -22),
          22,
          const [Color(0xFFFF8FA9), Color(0xFFF23B5C), Color(0xFFD41F4A)],
          const [0, .5, 1],
        ),
        line: cpRedLine,
      );
      if (p.ink) c.drawCircle(const Offset(0, -19), 5.6, cpFill(Colors.white));
      if (p.ink) cpHeart(p, const Offset(0, -18.6), 3.6);
    }, sx: 1.12);
  });
}

final _nightMoon = Path()
  ..moveTo(4, -15)
  ..cubicTo(-9, -14, -15, -4, -13, 5)
  ..cubicTo(-10, 16, 5, 18, 12, 9)
  ..cubicTo(1, 11, -5, 0, 4, -15)
  ..close();

/// Subharatri, tucked in to the chin.
void teNight(Canvas c, double t) {
  final b = cpWave(t);
  const quilt = Color(0xFF3E3A94);
  cpSticker(c, (p) {
    // Pillow.
    p.shape(
      Path()..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(12, 34, 70, 34),
          const Radius.circular(14),
        ),
      ),
      cpDown(34, 68, Colors.white, const Color(0xFFDDE2FF)),
      line: const Color(0xFF7D8FC4),
    );
    p.at(
      Offset(47, 43 + .4 * b),
      () => cpHead(
        p,
        girl: true,
        look: CpLook.shut,
        lips: CpLips.smile,
        blush: 1.3,
        flowers: -1,
      ),
      sx: 1.02,
      sy: 1.02 * (1 + .012 * b),
      turn: -.05,
    );
    p.shape(
      Path()
        ..moveTo(7, 63)
        ..cubicTo(20, 56 - b, 36, 60 - b, 47, 61 - b)
        ..cubicTo(60, 60 - b, 76, 56 - b, 88, 63)
        ..cubicTo(92, 72, 91, 80, 86, 82)
        ..lineTo(10, 82)
        ..cubicTo(4, 80, 4, 70, 7, 63)
        ..close(),
      cpDown(58, 82, const Color(0xFF8E86F2), const Color(0xFF5A50C8)),
      line: quilt,
    );
    if (p.ink) {
      c.drawPath(
        Path()
          ..moveTo(9, 68)
          ..cubicTo(24, 62 - b, 36, 66 - b, 47, 66.4 - b)
          ..cubicTo(60, 66 - b, 74, 62 - b, 87, 68),
        cpStroke(const Color(0xFFFFE28A), 2),
      );
      for (final (x, y) in const [(20.0, 74.0), (38.0, 76.0), (72.0, 74.0)]) {
        c.drawCircle(Offset(x, y), 1.7, cpFill(const Color(0xFFBFB9FF)));
      }
    }
    for (final x in [36.0, 58.0]) {
      p.shape(
        cpOval(x, 61.4 - b, 4, 3.3),
        cpFill(cpGirlHand),
        line: cpSkinLine,
      );
    }
    p.at(
      const Offset(82, 19),
      () => p.shape(
        _nightMoon,
        cpDown(-15, 16, const Color(0xFFFFF0A8), const Color(0xFFFFBE3D)),
        line: cpGoldLine,
      ),
      turn: .12 * b,
      sx: .84,
    );
    cpStar(p, const Offset(17, 18), 5 + .8 * b, .2 * b);
    cpStar(p, const Offset(61, 9.5), 3.2 - .6 * b, -.2 * b);
  });
}

/// Tea tagudama? Irani chai, with a biscuit going in.
void teTea(Canvas c, double t) {
  final dip = cpEase(t);
  const line = Color(0xFF7A4A2A);
  cpSticker(c, (p) {
    _solo(
      p,
      t,
      girl: false,
      wear: _crimson,
      shift: const Offset(0, .4),
      look: CpLook.happy,
      lips: CpLips.open,
      tilt: .05 * cpWave(t),
      blush: 1.3,
    );
    // Saucer and cup.
    p.shape(cpOval(44, 79, 20, 3.6), cpFill(cpCream), line: cpCreamLine);
    p.tube(
      Path()
        ..moveTo(29, 64)
        ..cubicTo(19, 63, 20, 74, 31, 73),
      3.6,
      cpCream,
      cpCreamLine,
    );
    p.shape(
      Path()
        ..moveTo(28, 60)
        ..cubicTo(28, 72, 33, 78, 44, 78)
        ..cubicTo(55, 78, 60, 72, 60, 60)
        ..close(),
      cpDown(60, 78, Colors.white, const Color(0xFFF1DDBB)),
      line: cpCreamLine,
    );
    p.shape(cpOval(44, 60, 16, 4), cpFill(const Color(0xFFC98148)), line: line);
    if (p.ink) {
      c.drawOval(
        const Rect.fromLTWH(33, 57.8, 13, 2.6),
        cpFill(const Color(0xFFE7B07A)),
      );
      c.drawPath(
        Path()
          ..moveTo(31.6, 68)
          ..quadraticBezierTo(44, 73, 56.4, 68),
        cpStroke(const Color(0xFFE8436A), 1.8),
      );
    }
    // The biscuit.
    final bite = Offset(60, 53 + 4 * dip);
    p.shape(
      cpOval(bite.dx - 5, bite.dy, 7, 6),
      cpFill(const Color(0xFFF0B45E)),
      line: const Color(0xFF9A5A16),
    );
    if (p.ink) {
      for (final (dx, dy) in const [(-8.0, -1.4), (-4.6, 1.8), (-4.0, -2.6)]) {
        c.drawCircle(
          bite + Offset(dx, dy),
          .8,
          cpFill(const Color(0xFFB87222)),
        );
      }
    }
    cpArm(
      p,
      const Offset(60, 60),
      const Offset(80, 68),
      bite + const Offset(3, 1),
      girl: false,
      wear: _crimson,
    );
    cpArm(
      p,
      const Offset(40, 60),
      const Offset(20, 62),
      const Offset(25, 70),
      girl: false,
      wear: _crimson,
    );
    _steam(p, t, const Offset(15, 56), gap: 7, count: 2);
  });
}
