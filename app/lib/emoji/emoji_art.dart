import 'dart:math';

import 'package:flutter/material.dart';

/// Nudge's own emojis: little glossy hearts with faces. Each travels as the
/// usual emoji it resembles with an invisible [_mark] behind it, so phone
/// notifications and older versions of the app show that one, and a usual emoji
/// without the mark stays what it is.
enum NudgeEmoji {
  love(
    '❤️',
    'Love',
    Color(0xFFFF4D6D),
    _Eyes.smiling,
    _Mouth.smile,
    _Move.beat,
  ),
  laugh(
    '😂',
    'Laugh',
    Color(0xFFFFC02E),
    _Eyes.smiling,
    _Mouth.open,
    _Move.shake,
  ),
  wow('😮', 'Wow', Color(0xFF4CC9F0), _Eyes.wide, _Mouth.o, _Move.hop),
  sad('😢', 'Sad', Color(0xFF6C9BFF), _Eyes.dots, _Mouth.frown, _Move.sway),
  angry(
    '😡',
    'Angry',
    Color(0xFFF0442E),
    _Eyes.dots,
    _Mouth.frown,
    _Move.tremble,
  ),

  happy(
    '😊',
    'Happy',
    Color(0xFFFF9A5C),
    _Eyes.smiling,
    _Mouth.smile,
    _Move.sway,
  ),
  grin('😄', 'Grin', Color(0xFFFFB627), _Eyes.dots, _Mouth.open, _Move.hop),
  adore(
    '🥰',
    'Adore',
    Color(0xFFFF7EB0),
    _Eyes.smiling,
    _Mouth.smile,
    _Move.sway,
  ),
  inLove(
    '😍',
    'In love',
    Color(0xFFFF6B9A),
    _Eyes.hearts,
    _Mouth.open,
    _Move.beat,
  ),
  kiss('😘', 'Kiss', Color(0xFFFF5C8A), _Eyes.wink, _Mouth.kiss, _Move.sway),
  wink('😉', 'Wink', Color(0xFFFFA63D), _Eyes.wink, _Mouth.smile, _Move.sway),
  cheeky(
    '😜',
    'Cheeky',
    Color(0xFFB07CFF),
    _Eyes.wink,
    _Mouth.tongue,
    _Move.shake,
  ),
  yum('😋', 'Yum', Color(0xFFFF8552), _Eyes.smiling, _Mouth.tongue, _Move.hop),
  hug('🤗', 'Hug', Color(0xFFFF8FA3), _Eyes.smiling, _Mouth.open, _Move.beat),
  thanks(
    '🙏',
    'Thanks',
    Color(0xFFFFAF7A),
    _Eyes.resting,
    _Mouth.smile,
    _Move.bow,
  ),
  party(
    '🥳',
    'Party',
    Color(0xFF8E6BFF),
    _Eyes.smiling,
    _Mouth.open,
    _Move.hop,
  ),
  cool('😎', 'Cool', Color(0xFF2EC4B6), _Eyes.shades, _Mouth.smirk, _Move.sway),
  please(
    '🥺',
    'Please',
    Color(0xFFFFB3C7),
    _Eyes.big,
    _Mouth.wobble,
    _Move.tremble,
  ),
  cry(
    '😭',
    'Crying',
    Color(0xFF5B8DEF),
    _Eyes.shut,
    _Mouth.scream,
    _Move.shake,
  ),
  broken(
    '💔',
    'Heartbroken',
    Color(0xFFD6476B),
    _Eyes.dots,
    _Mouth.wobble,
    _Move.sway,
  ),
  scared(
    '😱',
    'Scared',
    Color(0xFFA9B8FF),
    _Eyes.wide,
    _Mouth.scream,
    _Move.tremble,
  ),
  think(
    '🤔',
    'Thinking',
    Color(0xFF7BC96F),
    _Eyes.dots,
    _Mouth.flat,
    _Move.sway,
  ),
  sleepy(
    '😴',
    'Sleepy',
    Color(0xFF7A6FE0),
    _Eyes.resting,
    _Mouth.o,
    _Move.breathe,
  ),
  sick(
    '🤒',
    'Sick',
    Color(0xFFA8CF6A),
    _Eyes.dots,
    _Mouth.wobble,
    _Move.breathe,
  );

  /// What is sent.
  final String usual;
  final String label;
  final Color _color;
  final _Eyes _eyes;
  final _Mouth _mouth;
  final _Move _move;
  const NudgeEmoji(
    this.usual,
    this.label,
    this._color,
    this._eyes,
    this._mouth,
    this._move,
  );

  /// A variation selector that no emoji uses and nothing shows.
  static const _mark = '\uFE01';
  static String _bare(String s) => s.replaceAll(RegExp('[\uFE01\uFE0F]'), '');
  static final _byText = {for (final e in values) _bare(e.usual): e};

  /// What goes into a message.
  String get text => '$usual$_mark';

  /// Null when it is a usual emoji.
  static NudgeEmoji? of(String character) =>
      character.contains(_mark) ? _byText[_bare(character)] : null;

  /// Ours for a [usual] one, for emojis the app itself shows.
  static NudgeEmoji? like(String usual) => _byText[_bare(usual)];

  /// The five on a long press.
  static const quick = [love, laugh, wow, sad, angry];
}

enum _Eyes { dots, smiling, wide, resting, wink, hearts, shades, big, shut }

enum _Mouth { smile, open, o, frown, kiss, tongue, smirk, wobble, scream, flat }

enum _Move { beat, shake, hop, sway, tremble, bow, breathe }

const _ink = Color(0xFF4A1526);
const _tear = Color(0xFFD9F3FF);

final _body = Path()
  ..moveTo(50, 90)
  ..cubicTo(24, 73, 6, 56, 6, 35)
  ..cubicTo(6, 19, 18, 10, 30, 10)
  ..cubicTo(39, 10, 46, 14, 50, 21)
  ..cubicTo(54, 14, 61, 10, 70, 10)
  ..cubicTo(82, 10, 94, 19, 94, 35)
  ..cubicTo(94, 56, 76, 73, 50, 90)
  ..close();

/// A heart around [o], [r] from its middle to its side.
Path heartPath(Offset o, double r) => _body.transform(
  (Matrix4.identity()
        ..translateByDouble(o.dx - r, o.dy - r, 0, 1)
        ..scaleByDouble(r / 50, r / 50, 1, 1))
      .storage,
);

/// A plain little heart.
void paintHeart(Canvas c, Offset at, double r, Color color) =>
    c.drawPath(heartPath(at, r), Paint()..color = color);

/// Draws on a 100 by 100 field. [t] runs from 0 to 1 and joins up.
void paintEmoji(Canvas c, NudgeEmoji e, double t) {
  final wave = sin(t * 2 * pi), fast = sin(t * 2 * pi * 4);
  Paint fill(Color color) => Paint()..color = color;
  Paint line(double w, [Color color = _ink]) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  c.save();
  // Moves around its own tip, like something soft standing on a table.
  c.translate(50, 86);
  switch (e._move) {
    case _Move.beat:
      final b = max(0.0, sin(t * 4 * pi)) * .09;
      c.scale(1 + b, 1 + b);
    case _Move.shake:
      c.rotate(fast * .07);
      c.translate(0, -fast.abs() * 2);
    case _Move.hop:
      final up = max(0.0, wave), down = max(0.0, -wave);
      c.translate(0, -up * 7);
      c.scale(1 + down * .06 - up * .03, 1 - down * .08 + up * .04);
    case _Move.sway:
      c.rotate(wave * .09);
    case _Move.tremble:
      c.translate(sin(t * 2 * pi * 9) * 1.3, 0);
    case _Move.bow:
      c.rotate(max(0.0, wave) * .12);
      c.scale(1, 1 - max(0.0, wave) * .07);
    case _Move.breathe:
      c.scale(1 + wave * .025, 1 + wave * .045);
  }
  c.translate(-50, -86);

  // The body: a white sticker edge, a dark rim, a glossy gradient.
  final light = Color.lerp(e._color, Colors.white, .42)!;
  final deep = Color.lerp(e._color, const Color(0xFF7A0F3C), .34)!;
  if (e == NudgeEmoji.hug) {
    for (final side in [-1.0, 1.0]) {
      c.save();
      c.translate(50 + side * 40, 60);
      c.rotate(side * (.55 + wave * .16));
      final arm = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-7, -13, 14, 28),
        const Radius.circular(7),
      );
      c.drawRRect(arm, line(8, Colors.white));
      c.drawRRect(arm, fill(e._color));
      c.drawRRect(arm, line(2.6, deep));
      c.restore();
    }
  }
  c.drawPath(_body, line(9, Colors.white));
  c.drawPath(
    _body,
    Paint()
      ..shader = RadialGradient(
        center: const Alignment(-.35, -.55),
        radius: 1.05,
        colors: [light, e._color, deep],
        stops: const [0, .52, 1],
      ).createShader(const Rect.fromLTWH(6, 10, 88, 80)),
  );
  c.drawPath(_body, line(2.6, deep));
  c.save();
  c.translate(26, 22);
  c.rotate(-.6);
  c.drawOval(
    const Rect.fromLTWH(-9, -4.6, 18, 9.2),
    fill(const Color(0xB3FFFFFF)),
  );
  c.restore();
  c.drawCircle(const Offset(14.5, 34), 2.6, fill(const Color(0x99FFFFFF)));

  if (e == NudgeEmoji.broken) {
    final crack = Path()
      ..moveTo(50, 20)
      ..lineTo(44, 29)
      ..lineTo(54, 34)
      ..lineTo(48, 40);
    c.drawPath(crack, line(6.5, Colors.white));
    c.drawPath(crack, line(2.4, deep));
  }

  // Blush.
  if (e._eyes != _Eyes.shades) {
    final blush = fill(
      e == NudgeEmoji.sick ? const Color(0x4D3F7A1E) : const Color(0x66FF3D6E),
    );
    c.drawOval(
      Rect.fromCenter(center: const Offset(22, 51), width: 13, height: 8),
      blush,
    );
    c.drawOval(
      Rect.fromCenter(center: const Offset(78, 51), width: 13, height: 8),
      blush,
    );
  }

  _paintEyes(c, e, t, fill, line);
  _paintMouth(c, e, t, fill, line);
  _paintExtras(c, e, t, fill, line);
  c.restore();
}

typedef _Fill = Paint Function(Color color);
typedef _Line = Paint Function(double w, [Color color]);

void _paintEyes(Canvas c, NudgeEmoji e, double t, _Fill fill, _Line line) {
  const left = Offset(34, 41), right = Offset(66, 41);
  // A blink, once a round.
  final double open = 1 - max<double>(0, 1 - ((t - .62) / .035).abs());

  void dot(Offset o, double r) {
    c.save();
    c.translate(o.dx, o.dy);
    c.scale(1, max(.12, open));
    c.drawOval(
      Rect.fromCenter(center: Offset.zero, width: r * 1.75, height: r * 2.1),
      fill(_ink),
    );
    c.drawCircle(Offset(-r * .28, -r * .42), r * .34, fill(Colors.white));
    c.restore();
  }

  void arch(Offset o, {required bool up}) => c.drawPath(
    Path()
      ..moveTo(o.dx - 7, o.dy + (up ? 3 : -1.5))
      ..quadraticBezierTo(
        o.dx,
        o.dy + (up ? -8 : 7),
        o.dx + 7,
        o.dy + (up ? 3 : -1.5),
      ),
    line(4),
  );

  void brow(Offset o, double tilt) =>
      c.drawLine(o + Offset(-6.5, -tilt), o + Offset(6.5, tilt), line(3.6));

  switch (e._eyes) {
    case _Eyes.dots:
      dot(left, 5.4);
      dot(right, 5.4);
    case _Eyes.smiling:
      arch(left, up: true);
      arch(right, up: true);
    case _Eyes.resting:
      arch(left, up: false);
      arch(right, up: false);
    case _Eyes.wide:
      for (final o in [left, right]) {
        c.drawCircle(o, 9, fill(Colors.white));
        c.drawCircle(o, 9, line(2.4));
        c.drawCircle(o + Offset(sin(t * 2 * pi) * 1.2, .5), 3.6, fill(_ink));
      }
    case _Eyes.wink:
      dot(left, 5.6);
      arch(right, up: true);
    case _Eyes.hearts:
      final b = 9.5 + max(0.0, sin(t * 4 * pi)) * 1.8;
      for (final o in [left, right]) {
        c.drawPath(heartPath(o, b), line(3.4, Colors.white));
        c.drawPath(heartPath(o, b), fill(const Color(0xFFE0123F)));
        c.drawCircle(o + const Offset(-3.6, -3.6), 1.7, fill(Colors.white));
      }
    case _Eyes.shades:
      final glass = Path()
        ..addRRect(
          RRect.fromRectAndCorners(
            const Rect.fromLTWH(20, 32, 26, 18),
            topLeft: const Radius.circular(4),
            topRight: const Radius.circular(4),
            bottomLeft: const Radius.circular(10),
            bottomRight: const Radius.circular(9),
          ),
        )
        ..addRRect(
          RRect.fromRectAndCorners(
            const Rect.fromLTWH(54, 32, 26, 18),
            topLeft: const Radius.circular(4),
            topRight: const Radius.circular(4),
            bottomLeft: const Radius.circular(9),
            bottomRight: const Radius.circular(10),
          ),
        );
      c.drawLine(const Offset(14, 34), const Offset(86, 34), line(4));
      c.drawPath(glass, fill(const Color(0xFF241019)));
      final x = (t * 1.6 % 1.6) * 100 - 20; // a glint running past
      c.save();
      c.clipPath(glass);
      c.drawLine(
        Offset(x, 28),
        Offset(x - 12, 54),
        line(5, const Color(0x80FFFFFF)),
      );
      c.restore();
    case _Eyes.big:
      for (final o in [left, right]) {
        c.drawOval(
          Rect.fromCenter(center: o, width: 18, height: 20),
          fill(_ink),
        );
        c.drawCircle(o + const Offset(-3, -4), 3.8, fill(Colors.white));
        c.drawCircle(o + const Offset(3.4, 2.4), 2, fill(Colors.white));
        c.drawArc(
          Rect.fromCenter(
            center: o + const Offset(0, 1),
            width: 13,
            height: 14,
          ),
          .5,
          2.1,
          false,
          line(2.2, const Color(0xCC9ADCFF)),
        );
      }
    case _Eyes.shut:
      for (final (o, s) in [(left, 1.0), (right, -1.0)]) {
        c.drawPath(
          Path()
            ..moveTo(o.dx - 6 * s, o.dy - 5)
            ..lineTo(o.dx + 5 * s, o.dy)
            ..lineTo(o.dx - 6 * s, o.dy + 5),
          line(4),
        );
      }
  }

  switch (e) {
    case NudgeEmoji.angry:
      brow(const Offset(34, 31), 4);
      brow(const Offset(66, 31), -4);
    case NudgeEmoji.sad || NudgeEmoji.broken || NudgeEmoji.sick:
      brow(const Offset(33, 31), -3);
      brow(const Offset(67, 31), 3);
    case NudgeEmoji.please:
      brow(const Offset(32, 26.5), -2.6);
      brow(const Offset(68, 26.5), 2.6);
    case NudgeEmoji.think:
      brow(const Offset(34, 31), 1.6);
      brow(Offset(66, 28 + sin(t * 2 * pi) * 1.6), -2.2);
    default:
  }
}

void _paintMouth(Canvas c, NudgeEmoji e, double t, _Fill fill, _Line line) {
  const pink = Color(0xFFFF7C98), dark = Color(0xFF6E1230);
  Path bowl(double w, double h, double y) => Path()
    ..moveTo(50 - w, y)
    ..quadraticBezierTo(50, y - 3, 50 + w, y)
    ..cubicTo(50 + w, y + h, 50 - w, y + h, 50 - w, y)
    ..close();

  switch (e._mouth) {
    case _Mouth.smile:
      c.drawPath(
        Path()
          ..moveTo(42, 52)
          ..quadraticBezierTo(50, 61, 58, 52),
        line(3.8),
      );
    case _Mouth.smirk:
      c.drawPath(
        Path()
          ..moveTo(42, 60)
          ..quadraticBezierTo(53, 62, 59, 55),
        line(3.8),
      );
    case _Mouth.open:
      final h = 21 + sin(t * 2 * pi * 2) * 2.5;
      final m = bowl(12.5, h, 51);
      c.drawPath(m, fill(dark));
      c.save();
      c.clipPath(m);
      c.drawOval(
        Rect.fromCenter(
          center: Offset(50, 51 + h * .72),
          width: 17,
          height: 11,
        ),
        fill(pink),
      );
      c.drawRect(const Rect.fromLTWH(38, 48, 24, 6), fill(Colors.white));
      c.restore();
      c.drawPath(m, line(2.8));
    case _Mouth.o:
      final r = 5.6 + sin(t * 2 * pi) * 1.1;
      c.drawOval(
        Rect.fromCenter(
          center: const Offset(50, 60),
          width: r * 1.8,
          height: r * 2.1,
        ),
        fill(dark),
      );
    case _Mouth.frown:
      c.drawPath(
        Path()
          ..moveTo(42, 61)
          ..quadraticBezierTo(50, 52, 58, 61),
        line(3.8),
      );
    case _Mouth.kiss:
      c.drawPath(
        Path()
          ..moveTo(48, 52)
          ..quadraticBezierTo(56, 53.5, 50, 57)
          ..quadraticBezierTo(56, 60, 48, 62),
        line(3.4),
      );
    case _Mouth.tongue:
      final out = 9 + sin(t * 2 * pi * 2) * 2;
      final tongue = RRect.fromRectAndRadius(
        Rect.fromLTWH(48, 54, 11, out + 3),
        const Radius.circular(5.5),
      );
      c.drawRRect(tongue, fill(pink));
      c.drawRRect(tongue, line(2.4));
      c.drawPath(
        Path()
          ..moveTo(39, 52)
          ..quadraticBezierTo(50, 61, 62, 52),
        line(3.8),
      );
    case _Mouth.wobble:
      final w = sin(t * 2 * pi * 3) * 1.2;
      c.drawPath(
        Path()
          ..moveTo(42, 59)
          ..quadraticBezierTo(46, 54 + w, 50, 58)
          ..quadraticBezierTo(54, 62 - w, 58, 57),
        line(3.6),
      );
    case _Mouth.scream:
      final m = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: const Offset(50, 61.5),
          width: 17,
          height: 17 + sin(t * 2 * pi * 3) * 2,
        ),
        const Radius.circular(8.5),
      );
      c.drawRRect(m, fill(dark));
      c.save();
      c.clipRRect(m);
      c.drawOval(
        Rect.fromCenter(center: const Offset(50, 69), width: 14, height: 9),
        fill(pink),
      );
      c.restore();
      c.drawRRect(m, line(2.6));
    case _Mouth.flat:
      c.drawLine(const Offset(43, 59), const Offset(57, 57), line(3.8));
  }
}

void _paintExtras(Canvas c, NudgeEmoji e, double t, _Fill fill, _Line line) {
  void drop(Offset o, double r, [double alpha = 1]) {
    final p = Path()
      ..moveTo(o.dx, o.dy - r * 1.7)
      ..cubicTo(o.dx + r * 1.3, o.dy, o.dx + r, o.dy + r, o.dx, o.dy + r)
      ..cubicTo(o.dx - r, o.dy + r, o.dx - r * 1.3, o.dy, o.dx, o.dy - r * 1.7)
      ..close();
    c.drawPath(p, fill(_tear.withValues(alpha: alpha)));
    c.drawPath(p, line(2, const Color(0xFF3E9BD6).withValues(alpha: alpha)));
  }

  /// Small hearts going up and fading, [at] their start.
  void rising(List<(Offset, double, double)> hearts) {
    for (final (at, r, phase) in hearts) {
      final k = (t + phase) % 1;
      final o = at + Offset(sin((k + phase) * 2 * pi) * 3, -k * 24);
      final fade = k < .15 ? k / .15 : (1 - k) / .85;
      c.drawPath(
        heartPath(o, r),
        line(3, Colors.white.withValues(alpha: fade)),
      );
      c.drawPath(
        heartPath(o, r),
        fill(const Color(0xFFF0245A).withValues(alpha: fade)),
      );
    }
  }

  switch (e) {
    case NudgeEmoji.love:
      rising(const [(Offset(88, 26), 7, 0), (Offset(12, 24), 5.5, .5)]);
    case NudgeEmoji.adore:
      rising(const [
        (Offset(86, 34), 8, 0),
        (Offset(14, 32), 7, .4),
        (Offset(52, 18), 6, .7),
      ]);
    case NudgeEmoji.kiss:
      final k = t % 1;
      final o = Offset(62 + k * 26, 58 - k * 26);
      c.drawPath(heartPath(o, 5 + k * 5), line(3, Colors.white));
      c.drawPath(heartPath(o, 5 + k * 5), fill(const Color(0xFFE0123F)));
    case NudgeEmoji.laugh:
      final s = sin(t * 2 * pi * 2) * 2;
      drop(Offset(17 - s, 47 + s.abs()), 5.5);
      drop(Offset(83 + s, 47 + s.abs()), 5.5);
    case NudgeEmoji.sad:
      final k = t % 1;
      drop(Offset(31, 53 + k * 16), 5, k > .8 ? (1 - k) / .2 : 1);
    case NudgeEmoji.cry:
      for (final (x, side) in [(30.0, -1.0), (70.0, 1.0)]) {
        final stream = Path()
          ..moveTo(x - 4, 47)
          ..lineTo(x + 4, 47)
          ..lineTo(x + 5 - side * 1, 68)
          ..lineTo(x - 5 - side * 1, 68)
          ..close();
        c.save();
        c.clipPath(_body);
        c.drawPath(stream, fill(_tear));
        c.restore();
        final k = (t * 2 + (side > 0 ? .5 : 0)) % 1;
        drop(Offset(x + side * (6 + k * 14), 66 + k * 14), 4, 1 - k * .8);
      }
    case NudgeEmoji.angry:
      for (final side in [-1.0, 1.0]) {
        final k = (t * 2 + (side > 0 ? .5 : 0)) % 1;
        c.drawCircle(
          Offset(50 + side * (36 + k * 9), 12 - k * 9),
          3.5 + k * 4,
          fill(Colors.white.withValues(alpha: .95 * (1 - k))),
        );
        c.drawCircle(
          Offset(50 + side * (36 + k * 9), 12 - k * 9),
          3.5 + k * 4,
          line(1.8, const Color(0xFFB99AA4).withValues(alpha: 1 - k)),
        );
      }
    case NudgeEmoji.party:
      final hat = Path()
        ..moveTo(36, 17)
        ..lineTo(53, -9)
        ..lineTo(66, 17)
        ..quadraticBezierTo(51, 24, 36, 17)
        ..close();
      c.drawPath(hat, line(7, Colors.white));
      c.drawPath(hat, fill(const Color(0xFFFFC02E)));
      c.save();
      c.clipPath(hat);
      c.drawLine(
        const Offset(36, 8),
        const Offset(66, 18),
        line(5, const Color(0xFFFF4D6D)),
      );
      c.drawLine(
        const Offset(44, -4),
        const Offset(62, 3),
        line(5, const Color(0xFF2EC4B6)),
      );
      c.restore();
      c.drawPath(hat, line(2.4));
      c.drawCircle(const Offset(53, -9), 4.6, fill(const Color(0xFFFF4D6D)));
      const bits = [
        (Offset(10, 6), Color(0xFFFF4D6D)),
        (Offset(24, -4), Color(0xFF2EC4B6)),
        (Offset(80, -2), Color(0xFFFFC02E)),
        (Offset(94, 10), Color(0xFFFF7EB0)),
      ];
      for (final (i, (o, color)) in bits.indexed) {
        final k = (t + i * .27) % 1;
        c.save();
        c.translate(o.dx, o.dy + k * 16);
        c.rotate(k * 5 + i);
        c.drawRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(-3, -2, 6, 4),
            const Radius.circular(1.4),
          ),
          fill(color.withValues(alpha: 1 - k * k)),
        );
        c.restore();
      }
    case NudgeEmoji.thanks:
      final hands = Path()
        ..moveTo(50, 62)
        ..cubicTo(43, 68, 41, 76, 42, 86)
        ..lineTo(58, 86)
        ..cubicTo(59, 76, 57, 68, 50, 62)
        ..close();
      c.drawPath(hands, line(6, Colors.white));
      c.drawPath(hands, fill(const Color(0xFFFFD9BD)));
      c.drawPath(hands, line(2.6, const Color(0xFFB4563A)));
      c.drawLine(
        const Offset(50, 64),
        const Offset(50, 85),
        line(2.2, const Color(0xFFB4563A)),
      );
    case NudgeEmoji.sleepy:
      for (final (i, r) in [5.0, 7.0].indexed) {
        final k = (t + i * .5) % 1;
        final o = Offset(80 + k * 12, 20 - k * 22);
        final z = Path()
          ..moveTo(o.dx - r * .6, o.dy - r * .6)
          ..lineTo(o.dx + r * .6, o.dy - r * .6)
          ..lineTo(o.dx - r * .6, o.dy + r * .6)
          ..lineTo(o.dx + r * .6, o.dy + r * .6);
        final a = sin(k * pi);
        c.drawPath(z, line(6.5, Colors.white.withValues(alpha: a)));
        c.drawPath(z, line(3.2, const Color(0xFF4B3FB5).withValues(alpha: a)));
      }
    case NudgeEmoji.sick:
      c.save();
      c.translate(57, 58);
      c.rotate(-.5);
      final glass = RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, -3.4, 30, 6.8),
        const Radius.circular(3.4),
      );
      c.drawRRect(glass, line(6, Colors.white));
      c.drawRRect(glass, fill(Colors.white));
      c.drawLine(
        const Offset(5, 0),
        Offset(18 + sin(t * 2 * pi) * 4, 0),
        line(2.8, const Color(0xFFE0123F)),
      );
      c.drawRRect(glass, line(2));
      c.restore();
    case NudgeEmoji.think:
      for (var i = 0; i < 3; i++) {
        final on = ((t * 4).floor() % 4) > i;
        final o = Offset(78 + i * 8.0, 10 - i * 5.0);
        final r = 2.6 + i * .8;
        c.drawCircle(o, r + 1.8, fill(Colors.white));
        c.drawCircle(o, r, fill(_ink.withValues(alpha: on ? 1 : .25)));
      }
    case NudgeEmoji.scared:
      drop(Offset(86, 24 + (t % 1) * 5), 5);
    default:
  }
}

/// Turns a usual emoji into ours, when there is one like it.
String ourEmoji(String usual) => NudgeEmoji.like(usual)?.text ?? usual;
