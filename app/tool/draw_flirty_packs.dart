// Draws the five flirty Kylo packs into ../sticker-packs. In app/:
//   RUBIK=/path/to/Rubik-Bold.ttf flutter test tool/draw_flirty_packs.dart
// It writes PNGs into build/flirty and needs cwebp to turn them into WebP.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/widgets/nudge_orb.dart';

const _side = 512.0;

enum Prop {
  horns,
  halo,
  shades,
  nightcap,
  crown,
  moon,
  phone,
  flames,
  chilli,
  rose,
  hearts,
  bigHearts,
  sparkles,
  sweat,
  zzz,
  fang,
  sun,
  kiss,
  question,
}

typedef Look = (String words, OrbMood mood, double tilt, Set<Prop> props);

class Pack {
  final String id, name;
  final List<String> tags;
  final Orb orb;
  final Color ink, tint;
  final List<Look> looks;
  const Pack(
    this.id,
    this.name,
    this.tags,
    this.orb,
    this.ink,
    this.tint,
    this.looks,
  );
}

const packs = [
  Pack(
    'after-hours',
    'After Hours',
    ['Flirty', 'English', 'Kylo', 'night'],
    Orb.blue,
    Color(0xFF1E1263),
    Color(0xFFBFEFFF),
    [
      ('You up?', OrbMood.surprised, -.05, {Prop.phone, Prop.moon}),
      ('Bite me', OrbMood.wink, .08, {Prop.fang, Prop.hearts}),
      ('Miss me?', OrbMood.love, -.07, {Prop.hearts}),
      ("That's what\nshe said", OrbMood.laugh, .05, {Prop.sparkles}),
      ('Dream of me', OrbMood.sleepy, .1, {Prop.nightcap, Prop.zzz}),
      ('Make me', OrbMood.calm, -.06, {Prop.shades}),
      ('Bad ideas?', OrbMood.wink, -.08, {Prop.horns, Prop.sparkles}),
      ('Behave?\nNah.', OrbMood.laugh, .07, {Prop.halo, Prop.horns}),
      ('Come over', OrbMood.happy, -.05, {Prop.moon, Prop.hearts}),
    ],
  ),
  Pack(
    'bad-influence',
    'Bad Influence',
    ['Flirty', 'English', 'Kylo', 'dare'],
    Orb.ember,
    Color(0xFF5A0A2E),
    Color(0xFFFFE3B8),
    [
      ('Kiss first', OrbMood.wink, .07, {Prop.horns, Prop.kiss}),
      ('Nice try', OrbMood.calm, -.06, {Prop.horns, Prop.shades}),
      ('I dare you', OrbMood.angry, .06, {Prop.horns, Prop.sparkles}),
      ('Caught you', OrbMood.surprised, -.07, {Prop.horns, Prop.question}),
      ('Yes please', OrbMood.love, .05, {Prop.horns, Prop.sparkles}),
      ('Trouble?', OrbMood.wink, -.08, {Prop.horns, Prop.halo}),
      ('Too hot', OrbMood.laugh, .04, {Prop.horns, Prop.flames}),
      ('Find out', OrbMood.happy, -.06, {Prop.horns, Prop.fang}),
      ('Your move', OrbMood.calm, .07, {Prop.crown, Prop.sparkles}),
    ],
  ),
  Pack(
    'besharam',
    'Besharam',
    ['Flirty', 'Hindi', 'Hinglish', 'Kylo'],
    Orb.sunset,
    Color(0xFF4A0D63),
    Color(0xFFFFF0A8),
    [
      ('Haye garmi', OrbMood.surprised, -.06, {Prop.sun, Prop.sweat}),
      ('Paas aa', OrbMood.love, .07, {Prop.hearts}),
      ('Kya iraade?', OrbMood.wink, -.07, {Prop.question}),
      ('Sharam kar', OrbMood.angry, .05, {Prop.sweat}),
      ('Dil mange\nmore', OrbMood.love, -.05, {Prop.bigHearts}),
      ('Aaj raat?', OrbMood.wink, .06, {Prop.moon}),
      ('Kiss chahiye', OrbMood.happy, -.07, {Prop.kiss}),
      ('Haaye jaan', OrbMood.love, .1, {Prop.rose}),
      ('Besharam!', OrbMood.laugh, -.05, {Prop.horns}),
    ],
  ),
  Pack(
    'konjam-hot',
    'Konjam Hot',
    ['Flirty', 'Tamil', 'Tanglish', 'Kylo'],
    Orb.rose,
    Color(0xFF6A0838),
    Color(0xFFFFE0EC),
    [
      ('Umma!', OrbMood.wink, -.07, {Prop.kiss, Prop.hearts}),
      ('Kitta vaa', OrbMood.love, .07, {Prop.hearts}),
      ('Enna plan?', OrbMood.calm, -.06, {Prop.question}),
      ('Chellam', OrbMood.love, .05, {Prop.rose}),
      ('Romba hot', OrbMood.surprised, -.05, {Prop.chilli, Prop.flames}),
      ('Vaa da', OrbMood.calm, .07, {Prop.shades}),
      ('Oru kiss?', OrbMood.happy, -.08, {Prop.kiss}),
      ('Thoongala?', OrbMood.sleepy, .08, {Prop.nightcap, Prop.moon}),
      ('Podhuma?', OrbMood.laugh, -.05, {Prop.bigHearts}),
    ],
  ),
  Pack(
    'hey-bangaram',
    'Hey Bangaram',
    ['Flirty', 'Telugu', 'Kylo', 'gold'],
    Orb.gold,
    Color(0xFF5B2500),
    Color(0xFFFFF6C9),
    [
      ('Bangaram', OrbMood.happy, -.05, {Prop.crown, Prop.sparkles}),
      ('Muddu ivvu', OrbMood.wink, .07, {Prop.kiss}),
      ('Raa baby', OrbMood.calm, -.07, {Prop.shades}),
      ('Siggu leda?', OrbMood.surprised, .06, {Prop.sweat}),
      ('Em plan?', OrbMood.wink, -.06, {Prop.question}),
      ('Inka kavali', OrbMood.love, .05, {Prop.bigHearts}),
      ('Abba hot!', OrbMood.laugh, -.04, {Prop.flames}),
      ('Nuvve\nkavali', OrbMood.love, .07, {Prop.rose}),
      ('Daggaraki\nraa', OrbMood.happy, -.06, {Prop.hearts}),
    ],
  ),
];

Paint _fill(Color c) => Paint()..color = c;
Paint _line(Color c, double w) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = w
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;
Paint _shade(Rect box, List<Color> colors) => Paint()
  ..shader = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: colors,
  ).createShader(box);

void _at(
  Canvas c,
  double x,
  double y,
  double turn,
  double size,
  void Function() draw,
) {
  c.save();
  c.translate(x, y);
  c.rotate(turn);
  c.scale(size);
  draw();
  c.restore();
}

/// About 24 units wide around the origin.
void _heart(Canvas c, double x, double y, double turn, double size) =>
    _at(c, x, y, turn, size, () {
      final path = Path()
        ..moveTo(0, 11)
        ..cubicTo(-20, -2, -12, -15, 0, -6)
        ..cubicTo(12, -15, 20, -2, 0, 11)
        ..close();
      c.drawPath(
        path,
        _shade(const Rect.fromLTRB(-13, -12, 13, 11), const [
          Color(0xFFFF7DA6),
          Color(0xFFF01C5C),
        ]),
      );
      c.drawOval(
        const Rect.fromLTWH(-8.5, -7.5, 5, 3.6),
        _fill(const Color(0xCCFFFFFF)),
      );
    });

void _sparkle(Canvas c, double x, double y, double size) =>
    _at(c, x, y, 0, size, () {
      final path = Path()..moveTo(0, -10);
      for (var i = 1; i <= 4; i++) {
        final a = -pi / 2 + i * pi / 2;
        path.quadraticBezierTo(0, 0, 10 * cos(a), 10 * sin(a));
      }
      c.drawPath(path..close(), _fill(const Color(0xFFFFC928)));
    });

/// What stands behind Kylo, in Kylo's own units: the body is 100 across.
void _behind(Canvas c, Prop p) {
  switch (p) {
    case Prop.flames:
      for (final (x, y, turn, size) in const [
        (-48.0, -24.0, -.55, 1.05),
        (-27.0, -46.0, -.3, 1.2),
        (0.0, -50.0, .03, 1.45),
        (28.0, -46.0, .3, 1.2),
        (49.0, -22.0, .6, 1.0),
      ]) {
        _at(c, x, y, turn, size, () {
          Path flame(double k) => Path()
            ..moveTo(0, 22 * k)
            ..cubicTo(-20 * k, 14 * k, -10 * k, -6 * k, -1 * k, -26 * k)
            ..cubicTo(3 * k, -12 * k, 19 * k, 2 * k, 0, 22 * k)
            ..close();
          c.drawPath(flame(1), _fill(const Color(0xFFFF5A1F)));
          c.translate(0, 4);
          c.drawPath(flame(.62), _fill(const Color(0xFFFFC928)));
        });
      }
    case Prop.sun:
      _at(c, 40, -40, 0, 1, () {
        for (var i = 0; i < 10; i++) {
          final a = i * pi / 5;
          c.drawLine(
            Offset(cos(a), sin(a)) * 19,
            Offset(cos(a), sin(a)) * 25,
            _line(const Color(0xFFFFB21E), 4.5),
          );
        }
        c.drawCircle(Offset.zero, 14, _fill(const Color(0xFFFFC928)));
      });
    case Prop.moon:
      _at(c, 55, -34, .35, 1.05, () {
        final moon = Path.combine(
          PathOperation.difference,
          Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: 17)),
          Path()..addOval(
            Rect.fromCircle(center: const Offset(-8, -5), radius: 14),
          ),
        );
        c.drawPath(moon, _fill(const Color(0xFFFFD34D)));
      });
      _sparkle(c, -57, 4, .7);
    default:
  }
}

/// What Kylo wears. Turns with the body.
void _worn(Canvas c, Prop p) {
  switch (p) {
    case Prop.horns:
      for (final side in [-1.0, 1.0]) {
        c.save();
        c.scale(side, 1);
        final horn = Path()
          ..moveTo(15, -43)
          ..cubicTo(18, -53, 24, -59, 36, -64)
          ..cubicTo(38, -53, 38, -45, 33, -37)
          ..quadraticBezierTo(24, -45, 15, -43)
          ..close();
        c.drawPath(
          horn,
          _shade(const Rect.fromLTRB(15, -64, 38, -37), const [
            Color(0xFFFF5470),
            Color(0xFFA80F3C),
          ]),
        );
        c.restore();
      }
    case Prop.halo:
      _at(c, 2, -57, .16, 1, () {
        const ring = Rect.fromLTRB(-23, -7, 23, 7);
        c.drawOval(ring, _line(const Color(0xFFE89A00), 7));
        c.drawOval(ring, _line(const Color(0xFFFFDC5C), 4.6));
      });
    case Prop.crown:
      _at(c, 0, -46, 0, 1, () {
        final crown = Path()
          ..moveTo(-23, 6)
          ..lineTo(-28, -18)
          ..lineTo(-13, -7)
          ..lineTo(0, -25)
          ..lineTo(13, -7)
          ..lineTo(28, -18)
          ..lineTo(23, 6)
          ..quadraticBezierTo(0, 11, -23, 6)
          ..close();
        const gold = Color(0xFFE88A00);
        c.drawPath(crown, _line(gold, 4));
        c.drawPath(
          crown,
          _shade(const Rect.fromLTRB(-28, -25, 28, 9), const [
            Color(0xFFFFF0A0),
            Color(0xFFFFB31A),
          ]),
        );
        for (final (x, y) in const [
          (-28.0, -19.0),
          (0.0, -26.0),
          (28.0, -19.0),
        ]) {
          c.drawCircle(Offset(x, y), 4, _fill(const Color(0xFFFF4F7E)));
        }
      });
    case Prop.nightcap:
      final cap = Path()
        ..moveTo(-38, -30)
        ..cubicTo(-34, -62, 2, -76, 30, -62)
        ..cubicTo(46, -54, 58, -36, 58, -14)
        ..cubicTo(50, -26, 44, -32, 36, -34)
        ..quadraticBezierTo(0, -48, -38, -30)
        ..close();
      c.drawPath(
        cap,
        _shade(const Rect.fromLTRB(-38, -72, 58, -14), const [
          Color(0xFFA796FF),
          Color(0xFF5A3BDB),
        ]),
      );
      c.drawPath(
        Path()
          ..moveTo(31, -58)
          ..quadraticBezierTo(43, -48, 47, -33),
        _line(const Color(0x4014102B), 2.2),
      );
      const rim = Color(0xFFD9D2FF), snow = Color(0xFFFFFFFF);
      final band = Path()
        ..moveTo(-37, -29)
        ..quadraticBezierTo(0, -46, 36, -32);
      c.drawPath(band, _line(rim, 12.5));
      c.drawPath(band, _line(snow, 10));
      c.drawCircle(const Offset(58, -11), 9, _fill(rim));
      c.drawCircle(const Offset(57.5, -11.8), 7.6, _fill(snow));
    case Prop.shades:
      const dark = Color(0xFF14102B);
      for (final x in [-20.0, 18.0]) {
        final lens = RRect.fromRectAndCorners(
          Rect.fromCenter(center: Offset(x - 2, -3), width: 32, height: 23),
          topLeft: const Radius.circular(5),
          topRight: const Radius.circular(5),
          bottomLeft: const Radius.circular(12),
          bottomRight: const Radius.circular(12),
        );
        c.drawRRect(lens, _fill(dark));
        c.save();
        c.clipRRect(lens);
        c.drawLine(
          Offset(x - 12, 12),
          Offset(x + 2, -18),
          _line(const Color(0x59FFFFFF), 6),
        );
        c.restore();
      }
      c.drawLine(const Offset(-8, -9), const Offset(4, -9), _line(dark, 5));
      c.drawLine(
        const Offset(-37, -10),
        const Offset(-45, -13),
        _line(dark, 4.5),
      );
      c.drawLine(
        const Offset(31, -10),
        const Offset(43, -13),
        _line(dark, 4.5),
      );
    case Prop.fang:
      c.drawPath(
        Path()
          ..moveTo(1.5, 18.5)
          ..lineTo(8, 17.2)
          ..lineTo(5.4, 26)
          ..close(),
        _fill(const Color(0xFFFFFFFF)),
      );
    case Prop.sweat:
      for (final (x, y, size) in const [
        (40.0, -30.0, 1.0),
        (50.0, -14.0, .7),
      ]) {
        _at(c, x, y, -.3, size, () {
          c.drawPath(
            Path()
              ..moveTo(0, -12)
              ..cubicTo(12, 4, 7, 11, 0, 11)
              ..cubicTo(-7, 11, -12, 4, 0, -12)
              ..close(),
            _shade(const Rect.fromLTRB(-9, -12, 9, 11), const [
              Color(0xFFD6F6FF),
              Color(0xFF35B4FF),
            ]),
          );
        });
      }
    case Prop.kiss:
      // Lips puckered to the side, with a heart on its way.
      _heart(c, 47, 14, .25, .72);
      _heart(c, 62, -6, .1, 1.05);
    case Prop.rose:
      _at(c, 33, 24, .5, 1, () {
        c.drawLine(
          const Offset(0, 0),
          const Offset(0, 30),
          _line(const Color(0xFF1E9E57), 4.5),
        );
        c.drawPath(
          Path()
            ..moveTo(0, 19)
            ..quadraticBezierTo(14, 6, 17, 13)
            ..quadraticBezierTo(14, 22, 0, 19),
          _fill(const Color(0xFF2FC46F)),
        );
        for (var i = 0; i < 5; i++) {
          final a = -pi / 2 + i * 2 * pi / 5;
          c.drawCircle(
            Offset(cos(a) * 9, sin(a) * 9 - 6),
            8.5,
            _fill(const Color(0xFFE4164F)),
          );
        }
        c.drawCircle(const Offset(0, -6), 10, _fill(const Color(0xFFFF3D72)));
        c.drawPath(
          Path()
            ..moveTo(-5, -7)
            ..cubicTo(-4, -15, 8, -12, 5, -4)
            ..cubicTo(3, 1, -4, -1, -1, -6),
          _line(const Color(0xFFA50A38), 2.4),
        );
      });
    case Prop.phone:
      _at(c, 47, 27, .2, .95, () {
        final body = RRect.fromRectAndRadius(
          const Rect.fromLTRB(-13, -22, 13, 22),
          const Radius.circular(6),
        );
        c.drawRRect(body, _fill(const Color(0xFF14102B)));
        c.drawRRect(
          body.deflate(3),
          _shade(const Rect.fromLTRB(-10, -19, 10, 19), const [
            Color(0xFFFFF7D0),
            Color(0xFFFFD34D),
          ]),
        );
        _heart(c, 0, 0, 0, .62);
      });
    case Prop.chilli:
      _at(c, 51, 27, -.3, .95, () {
        c.drawPath(
          Path()
            ..moveTo(-9, -14)
            ..cubicTo(4, -20, 14, -8, 10, 6)
            ..cubicTo(7, 17, -4, 24, -18, 24)
            ..cubicTo(-6, 17, -10, 2, -9, -14)
            ..close(),
          _shade(const Rect.fromLTRB(-18, -20, 14, 24), const [
            Color(0xFFFF6A4D),
            Color(0xFFC40A22),
          ]),
        );
        c.drawPath(
          Path()
            ..moveTo(0, -15)
            ..quadraticBezierTo(1, -24, 9, -26),
          _line(const Color(0xFF1E9E57), 5),
        );
      });
    default:
  }
}

/// What floats around Kylo and stays upright.
void _around(Canvas c, Prop p, Color ink) {
  switch (p) {
    case Prop.hearts:
      _heart(c, -54, -22, -.3, .95);
      _heart(c, -45, -46, -.1, .6);
      _heart(c, 57, 4, .3, .7);
    case Prop.bigHearts:
      _heart(c, -55, -18, -.35, 1.35);
      _heart(c, 55, -24, .3, 1.5);
      _heart(c, -40, -48, -.15, .8);
      _heart(c, 38, -54, .1, .75);
      _heart(c, 58, 10, .3, .7);
    case Prop.sparkles:
      _sparkle(c, -54, -30, 1.15);
      _sparkle(c, 57, -14, .8);
      _sparkle(c, 50, -46, 1.1);
    case Prop.zzz:
      for (final (x, y, size) in const [
        (70.0, -26.0, 17.0),
        (80.0, -48.0, 24.0),
      ]) {
        _letters(c, 'Z', Offset(x, y), size, const Color(0xFF7C6BFF));
      }
    case Prop.question:
      _letters(c, '?', const Offset(52, -34), 44, const Color(0xFFFFC928));
      _letters(c, '?', const Offset(-54, -30), 28, const Color(0xFFFFC928));
    default:
  }
}

void _letters(Canvas c, String text, Offset at, double size, Color color) {
  final p = _type(text, size, foreground: _fill(color));
  p.paint(c, at - Offset(p.width / 2, p.height / 2));
}

TextPainter _type(String text, double size, {required Paint foreground}) =>
    TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'Rubik',
          fontWeight: FontWeight.w700,
          fontSize: size,
          height: .98,
          letterSpacing: -.015 * size,
          foreground: foreground,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();

/// [top] is where the letters begin, a little over Kylo's belly.
void _words(Canvas c, Pack pack, String words, double turn, double top) {
  final two = words.contains('\n');
  final wide = _type(words, 100, foreground: Paint()).width;
  final size = min(two ? 82.0 : 104.0, 100 * 440 / wide);
  final box = _type(words, size, foreground: Paint());
  c.save();
  c.translate(_side / 2, top + box.height / 2);
  c.rotate(turn);
  final at = Offset(-box.width / 2, -box.height / 2);
  final edge = size * .3;
  // A little depth, one outline, one clean fill.
  for (var y = size * .09; y >= 0; y -= 1) {
    _type(
      words,
      size,
      foreground: _line(pack.ink, edge),
    ).paint(c, at + Offset(0, y));
  }
  // The same color around the letters makes them rounder and heavier.
  final fill = ui.Gradient.linear(
    Offset(0, box.height * .15),
    Offset(0, box.height),
    [const Color(0xFFFFFFFF), pack.tint],
  );
  _type(
    words,
    size,
    foreground: _line(const Color(0xFFFFFFFF), size * .045)..shader = fill,
  ).paint(c, at);
  _type(words, size, foreground: Paint()..shader = fill).paint(c, at);
  c.restore();
}

ui.Picture _record(void Function(Canvas) draw) {
  final r = ui.PictureRecorder();
  draw(Canvas(r));
  return r.endRecording();
}

/// Plain pixels, which are much faster to stamp many times than a drawing.
Future<ui.Image> _pixels(ui.Image image) async {
  final data = (await image.toByteData())!;
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(
    data.buffer.asUint8List(),
    image.width,
    image.height,
    ui.PixelFormat.rgba8888,
    done.complete,
  );
  return done.future;
}

Future<Rect> _bounds(ui.Image image) async {
  final data = (await image.toByteData())!;
  var (left, top, right, bottom) = (image.width, image.height, 0, 0);
  for (var y = 0; y < image.height; y++) {
    for (var x = 0; x < image.width; x++) {
      if (data.getUint8((y * image.width + x) * 4 + 3) < 8) continue;
      left = min(left, x);
      right = max(right, x + 1);
      top = min(top, y);
      bottom = max(bottom, y + 1);
    }
  }
  return Rect.fromLTRB(
    left.toDouble(),
    top.toDouble(),
    right.toDouble(),
    bottom.toDouble(),
  );
}

Future<ui.Image> _sticker(Pack pack, Look look) async {
  final (words, mood, tilt, props) = look;
  final two = words.contains('\n');
  final art = _record((c) {
    c.save();
    c.translate(_side / 2, two ? 236 : 218);
    c.scale(two ? 2.7 : 3.05);
    for (final p in props) {
      _behind(c, p);
    }
    c.save();
    c.rotate(tilt);
    // Horns grow from behind the ears.
    if (props.contains(Prop.horns)) _worn(c, Prop.horns);
    pack.orb.paint(c, 100, mood: mood, gaze: tilt < 0 ? 1 : -1);
    for (final p in props) {
      if (p != Prop.horns) _worn(c, p);
    }
    c.restore();
    for (final p in props) {
      _around(c, p, pack.ink);
    }
    c.restore();
    _words(c, pack, words, -tilt * .45, 372);
  });
  // Drawn with room to spare, then fitted, so nothing is ever cut off.
  const room = 160.0, margin = 16.0;
  final big = await _record((c) {
    c.translate(room, room);
    c.drawPicture(art);
  }).toImage((_side + room * 2).toInt(), (_side + room * 2).toInt());
  final box = await _bounds(big);
  final fit = (_side - margin * 2) / max(box.width, box.height);
  final flat = await _pixels(
    await _record((c) {
      c.translate(_side, _side);
      c.scale(fit * 2);
      c.translate(room - box.center.dx, room - box.center.dy);
      c.drawPicture(art);
    }).toImage(_side.toInt() * 2, _side.toInt() * 2),
  );
  // The white die-cut edge: the same shape stamped all the way around. Twice
  // the size, so shrinking it at the end leaves a smooth edge.
  final done = _record((c) {
    final white = Paint()
      ..colorFilter = const ColorFilter.mode(
        Color(0xFFFFFFFF),
        BlendMode.srcIn,
      );
    for (final (r, n) in [(10.0, 8), (20.0, 72)]) {
      for (var i = 0; i < n; i++) {
        final a = i * 2 * pi / n;
        c.drawImage(flat, Offset(cos(a) * r, sin(a) * r), white);
      }
    }
    c.drawImage(flat, Offset.zero, Paint());
  });
  return done.toImage(_side.toInt() * 2, _side.toInt() * 2);
}

void main() {
  testWidgets('draws the packs', (t) async {
    await t.runAsync(() async {
      final font = File(Platform.environment['RUBIK']!).readAsBytesSync();
      await (FontLoader(
        'Rubik',
      )..addFont(Future.value(ByteData.sublistView(font)))).load();
      Directory('build/flirty').createSync(recursive: true);
      final only = Platform.environment['PACK'];
      for (final pack in packs.where((p) => only == null || p.id == only)) {
        final dir = Directory('../sticker-packs/${pack.id}')
          ..createSync(recursive: true);
        File('${dir.path}/pack.json').writeAsStringSync(
          '${jsonEncode({'name': pack.name, 'tags': pack.tags})}\n',
        );
        for (final (i, look) in pack.looks.indexed) {
          final image = await _sticker(pack, look);
          final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
          final file = File('build/flirty/${pack.id}_$i.png')
            ..writeAsBytesSync(png.buffer.asUint8List());
          final out = '${dir.path}/${pack.id}_$i.webp';
          final made = await Process.run('cwebp', [
            ...[
              '-quiet',
              '-resize',
              '512',
              '512',
              '-q',
              '90',
              '-alpha_q',
              '100',
              '-m',
              '6',
            ],
            ...['-sharp_yuv', file.path, '-o', out],
          ]);
          expect(made.exitCode, 0, reason: '${made.stderr}');
        }
      }
    });
  });
}
