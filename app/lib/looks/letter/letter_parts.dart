import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../look_kit.dart';
import 'letter_art.dart';

/// Somebody as a postage stamp, in the ink that belongs to their name.
class Stamp extends StatelessWidget {
  final Person person;
  final double size;
  const Stamp(this.person, this.size, {super.key});

  static const _inks = [
    (Color(0xFFA8213F), 7),
    (Color(0xFF2B4F7E), 5),
    (Color(0xFF2F6A57), 9),
    (Color(0xFF8A4B16), 6),
    (Color(0xFF5A3A74), 8),
  ];

  @override
  Widget build(BuildContext context) {
    final tint = person.tint;
    final (ink, petals) = _inks[tint % _inks.length];
    // A big one is on a small card, and stuck on with more care.
    final big = size > 70;
    final tilt = const [-4, 3, -2, 4][tint ~/ 5 % 4] / (big ? 2 : 1);
    final k = size / (big ? 60 : 57);
    final photo = person.picture(46 * k);
    return CustomPaint(
      size: Size.square(size),
      painter: big ? const _Mount() : null,
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: Transform.rotate(
            angle: tilt * pi / 180,
            child: SizedBox(
              width: 46 * k,
              height: 56 * k,
              child: CustomPaint(
                painter: _StampPainter(
                  ink,
                  petals,
                  photo == null ? person.initial : null,
                ),
                foregroundPainter: _Cancelled(tint ~/ 20 % 3),
                child: photo == null
                    ? null
                    : Padding(
                        padding: EdgeInsets.all(5 * k),
                        child: ClipRect(
                          child: FittedBox(fit: BoxFit.cover, child: photo),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The card under a big stamp. It covers the frame that screens put there.
class _Mount extends CustomPainter {
  const _Mount();

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).inflate(5), card = deckle(r);
    paperShadow(canvas, card);
    canvas.drawPath(card, Paint()..color = const Color(0xFFF1D3D5));
    canvas.drawRect(
      r.deflate(4.5),
      Paint()
        ..color = const Color(0x66A8475F)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8,
    );
  }

  @override
  bool shouldRepaint(_Mount old) => false;
}

/// On a grid of 46 by 56, as all of these.
final _perforated = () {
  final holes = Path();
  void hole(double x, double y) =>
      holes.addOval(Rect.fromCircle(center: Offset(x, y), radius: 2.4));
  for (var x = 3.0; x < 46; x += 8) {
    hole(x, 0);
    hole(x, 56);
  }
  for (var y = 4.0; y < 56; y += 8) {
    hole(0, y);
    hole(46, y);
  }
  return Path.combine(
    PathOperation.difference,
    Path()..addRect(const Rect.fromLTWH(0, 0, 46, 56)),
    holes,
  );
}();

final _engraving = () {
  final p = Path();
  for (var y = 7.0; y < 51; y += 2) {
    p
      ..moveTo(6, y)
      ..lineTo(40, y);
  }
  return p;
}();

final _rosettes = <int, Path>{};

/// Four wavy rings, engraved over each other as on old stamps.
Path _rosette(int petals) => _rosettes[petals] ??= () {
  final p = Path();
  for (var ring = 0; ring < 4; ring++) {
    p.addPolygon([
      for (var a = 0; a < 360; a += 5)
        () {
          final t = a * pi / 180;
          final r =
              17.5 -
              ring * 1.1 +
              (2.6 - ring * .35) * cos(petals * t + ring * pi / 2);
          return Offset(23 + r * cos(t), 28 + r * sin(t));
        }(),
    ], true);
  }
  return p;
}();

class _StampPainter extends CustomPainter {
  final Color ink;
  final int petals;

  /// Null under a photo.
  final String? letter;
  const _StampPainter(this.ink, this.petals, this.letter);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 46);
    // Two soft edges stand in for a blurred shadow.
    for (final (y, dark) in const [(1.8, .10), (1.0, .22)]) {
      canvas.drawPath(
        _perforated.shift(Offset(.4, y)),
        Paint()..color = const Color(0xFF460F1E).withValues(alpha: dark),
      );
    }
    canvas.drawPath(_perforated, Paint()..color = const Color(0xFFFFFAF6));
    const face = Rect.fromLTRB(5, 5, 41, 51), middle = Offset(23, 28);
    canvas.drawRect(face, Paint()..color = ink);
    if (letter case final letter?) {
      const white = Color(0xFFFFFFFF);
      Paint pen(double width, double strength) => Paint()
        ..color = white.withValues(alpha: strength)
        ..style = PaintingStyle.stroke
        ..strokeWidth = width;
      canvas.drawPath(_engraving, pen(.5, .3));
      canvas.save();
      canvas.clipRect(face);
      canvas.drawPath(_rosette(petals), pen(.7, .9));
      canvas.restore();
      final oval = Rect.fromCenter(center: middle, width: 25, height: 27);
      canvas.drawOval(oval, Paint()..color = ink);
      canvas.drawOval(oval, pen(.9, 1));
      final text = TextPainter(
        text: TextSpan(
          text: letter,
          style: const TextStyle(
            color: white,
            fontFamily: 'Pinyon Script',
            fontSize: 24,
            height: 1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, middle - text.size.center(const Offset(0, -.5)));
      text.dispose();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StampPainter old) =>
      old.ink != ink || old.petals != petals || old.letter != letter;
}

/// The post office was here: over a corner of most stamps.
class _Cancelled extends CustomPainter {
  final int corner;
  const _Cancelled(this.corner);

  @override
  void paint(Canvas canvas, Size size) {
    if (corner == 2) return;
    canvas.save();
    canvas.scale(size.width / 46);
    canvas.translate(44, corner == 0 ? 11 : 46);
    canvas.rotate(corner == 0 ? .25 : -.3);
    paintPostmark(canvas, 8, const Color(0x80321620));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Cancelled old) => old.corner != corner;
}

/// Keeps the light and shade of the red wax, in another colour.
ColorFilter _dyed(Color c) => ColorFilter.matrix([
  for (final part in [c.r, c.g, c.b]) ...[1.28 * part, .5, 0, 0, 0],
  0, 0, 0, 1, 0, //
]);

void _wax(Canvas c, ui.Image art, Rect to, [ColorFilter? dye]) =>
    c.drawImageRect(
      art,
      Rect.fromLTWH(0, 0, art.width.toDouble(), art.height.toDouble()),
      to,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..colorFilter = dye,
    );

/// The wax seal. Hidden news turns the wax to gold and rose; it breaks in two
/// while the lock is open.
class Seal extends StatelessWidget {
  final MarkMood mood;
  final double size;
  const Seal(this.size, {super.key, this.mood = const MarkMood()});

  static const _waxes = [
    Color(0xFFFFC94F),
    Color(0xFFFFB0BE),
    Color(0xFFFFF0DC),
  ];

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Art(
      'seal',
      _paint,
      on: (mood.waiting, mood.step, mood.happy, mood.open),
    ),
  );

  void _paint(Canvas c, Size size, ui.Image art) {
    final w = size.width, open = mood.open;
    final dye = mood.waiting
        ? _dyed(_waxes[mood.step % _waxes.length])
        : mood.happy
        ? const ColorFilter.matrix([
            1.25, 0, 0, 0, 12, //
            0, 1.25, 0, 0, 12, //
            0, 0, 1.25, 0, 12, //
            0, 0, 0, 1, 0, //
          ])
        : null;
    // The picture has room for a shadow around the wax.
    final to = (Offset.zero & size).inflate(w * .1);
    if (open == 0) return _wax(c, art, to, dye);
    for (final side in const [-1, 1]) {
      final half = Path()..moveTo(w * (.5 + side), -w);
      for (final (x, y) in const [
        (.54, -1.0), (.54, 0.0), (.44, .24), (.57, .4), (.43, .6), //
        (.55, .78), (.47, 1.0), (.47, 2.0),
      ]) {
        half.lineTo(w * x, w * y);
      }
      half
        ..lineTo(w * (.5 + side), w * 2)
        ..close();
      c.save();
      c.translate(w / 2 + side * w * .07 * open, w);
      c.rotate(side * .13 * open);
      c.translate(-w / 2, -w);
      c.clipPath(half);
      _wax(c, art, to, dye);
      c.restore();
    }
  }
}

/// A drop of wax with a number pressed in it.
class WaxDrop extends StatelessWidget {
  final int count;
  final double size;
  const WaxDrop(this.count, this.size, {super.key});

  @override
  Widget build(BuildContext context) {
    final text = count > 99 ? '99+' : '$count';
    return SizedBox.square(
      dimension: size,
      child: Art(
        'drop',
        (c, size, art) => _wax(c, art, Offset.zero & size),
        child: Center(
          child: Text(
            text,
            // The drop does not grow with the letters.
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: Colors.white,
              fontSize: size * const [.42, .38, .3][text.length - 1],
              height: 1,
              fontWeight: FontWeight.w600,
              shadows: const [
                Shadow(color: Color(0xFF5C0618), offset: Offset(0, 1)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A slip of paper around a message: white from them, burgundy from you.
class Slip extends CustomPainter {
  final bool mine;
  const Slip({required this.mine});

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size, slip = deckle(r);
    paperShadow(canvas, slip);
    canvas.drawPath(
      slip,
      Paint()
        ..shader = LinearGradient(
          begin: const Alignment(-1, -.3),
          end: const Alignment(1, .3),
          colors: mine
              ? const [Color(0xFF86203C), Color(0xFF741833), Color(0xFF6A142D)]
              : const [Color(0xFFFFFFFF), Color(0xFFFFFAFA), Color(0xFFF8EEEE)],
          stops: const [0, .6, 1],
        ).createShader(r),
    );
    if (!mine) return;
    // Light on the torn edge.
    canvas.drawPath(
      slip,
      Paint()
        ..color = const Color(0x30FFC9D2)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8,
    );
  }

  @override
  bool shouldRepaint(Slip old) => old.mine != mine;
}

/// A heart of wax, for a nudge. Theirs is of a rosier wax.
class WaxHeart extends StatelessWidget {
  final bool mine;
  final double size;
  const WaxHeart(this.size, {super.key, required this.mine});

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Art(
      'heart',
      (c, size, art) => _wax(
        c,
        art,
        (Offset.zero & size).inflate(size.width * .06),
        mine ? null : _dyed(const Color(0xFFFF8FAA)),
      ),
      on: mine,
    ),
  );
}

/// Where a stamp goes on an envelope: a dashed outline, for somebody new.
class EmptyStamp extends CustomPainter {
  final Color ink;
  const EmptyStamp(this.ink);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.width / 54);
    canvas.rotate(-3 * pi / 180);
    final pen = Paint()
      ..color = ink.withValues(alpha: .65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    const x = 22.5, y = 26.0, dash = 3.4;
    void line(Offset a, Offset b) {
      final n = ((b - a).distance / dash / 2).round() * 2 + 1;
      for (var i = 0; i < n; i += 2) {
        canvas.drawLine(
          Offset.lerp(a, b, i / n)!,
          Offset.lerp(a, b, (i + 1) / n)!,
          pen,
        );
      }
    }

    line(const Offset(-x, -y), const Offset(x, -y));
    line(const Offset(x, -y), const Offset(x, y));
    line(const Offset(x, y), const Offset(-x, y));
    line(const Offset(-x, y), const Offset(-x, -y));
    pen
      ..color = ink
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.7;
    canvas.drawCircle(const Offset(-2.5, -4.5), 4.6, pen);
    canvas.drawPath(
      Path()
        ..moveTo(-11, 10)
        ..cubicTo(-11, 5, -7.5, 3.4, -2.5, 3.4)
        ..cubicTo(2.5, 3.4, 6, 5, 6, 10),
      pen,
    );
    canvas.drawLine(const Offset(10, -6), const Offset(10, 2), pen);
    canvas.drawLine(const Offset(6, -2), const Offset(14, -2), pen);
    canvas.restore();
  }

  @override
  bool shouldRepaint(EmptyStamp old) => old.ink != ink;
}
