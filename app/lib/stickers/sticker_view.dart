import '../core/store.dart';

import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'sticker_data.dart';
import 'sticker_voice.dart';

/// One sticker. It holds still unless [play] is set.
class StickerView extends StatefulWidget {
  final String id;
  final double size;
  final bool caption, play;

  /// Somebody's name to write in place of the sticker's own words.
  final String? name;
  const StickerView(
    this.id, {
    super.key,
    this.size = 72,
    this.caption = true,
    this.play = false,
    this.name,
  });

  @override
  State<StickerView> createState() => _StickerViewState();
}

class _StickerViewState extends State<StickerView>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  );

  void _sync() {
    final sticker = stickerById(widget.id);
    if (!sticker.illustrated &&
        widget.play &&
        !MediaQuery.disableAnimationsOf(context)) {
      if (_c.isAnimating) return;
      if (sticker.isOrbReply) {
        // Give the reply time to land, then leave a still in long chats.
        _c.forward(from: 0);
      } else {
        _c.repeat();
      }
    } else {
      _c.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(StickerView old) {
    super.didUpdateWidget(old);
    if (old.id != widget.id) _c.value = 0;
    if (old.play != widget.play || old.id != widget.id) _sync();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = stickerById(widget.id);
    if (s.illustrated) {
      final bytes = context
          .dependOnInheritedWidgetOfExactType<StoreScope>()
          ?.notifier
          ?.classics
          ?.images[s.id];
      final size = widget.size;
      final name = widget.name;
      final picture = Semantics(
        image: true,
        label: '${name ?? s.caption} sticker',
        excludeSemantics: true,
        child: SizedBox.square(
          dimension: size,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                bottom: name == null ? 0 : size * .18,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(
                    s.id.startsWith('ishq_') ? size * .15 : 0,
                  ),
                  child: bytes == null
                      ? Center(
                          child: FittedBox(
                            child: Text(
                              s.caption,
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: size * .22,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        )
                      : Image.memory(
                          bytes,
                          fit: s.id.startsWith('ishq_')
                              ? BoxFit.cover
                              : BoxFit.contain,
                          filterQuality: FilterQuality.medium,
                        ),
                ),
              ),
              if (name != null)
                Positioned(
                  bottom: 0,
                  child: Container(
                    constraints: BoxConstraints(maxWidth: size),
                    padding: EdgeInsets.symmetric(
                      horizontal: size * .08,
                      vertical: size * .015,
                    ),
                    decoration: BoxDecoration(
                      color: Brand.berry,
                      borderRadius: BorderRadius.circular(size * .15),
                      border: Border.all(
                        color: Colors.white,
                        width: size * .016,
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        name,
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: size * .15,
                          fontWeight: FontWeight.w900,
                          height: 1.1,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
      if (bytes == null) return picture;
      return SizedBox.square(
        dimension: size,
        child: voiced(s.id, bytes, picture, size: size, play: widget.play),
      );
    }
    return Semantics(
      label: '${widget.name ?? s.caption} sticker',
      image: true,
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _StickerPainter(s, widget.caption, _c, widget.name),
        ),
      ),
    );
  }
}

/// The app mark, a smiling bell. Tapping it opens hidden mode.
class BellMark extends StatelessWidget {
  final double size;
  final Color color, face;
  const BellMark({
    super.key,
    this.size = 40,
    this.color = Colors.white,
    required this.face,
  });

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _BellPainter(color, face));
}

class _BellPainter extends CustomPainter {
  final Color color, face;
  _BellPainter(this.color, this.face);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    _paintBell(canvas, color, face);
  }

  @override
  bool shouldRepaint(_BellPainter old) =>
      old.color != color || old.face != face;
}

void _paintBell(Canvas c, Color bell, Color face) {
  final p = Paint()..color = bell;
  c.drawCircle(const Offset(50, 14), 8, p);
  c.drawCircle(const Offset(50, 84), 10, p);
  c.drawPath(
    Path()
      ..moveTo(50, 14)
      ..cubicTo(76, 14, 78, 36, 80, 54)
      ..quadraticBezierTo(82, 66, 90, 72)
      ..quadraticBezierTo(92, 80, 84, 80)
      ..lineTo(16, 80)
      ..quadraticBezierTo(8, 80, 10, 72)
      ..quadraticBezierTo(18, 66, 20, 54)
      ..cubicTo(22, 36, 24, 14, 50, 14)
      ..close(),
    p,
  );
  final f = Paint()..color = face;
  c.drawOval(const Rect.fromLTWH(36, 38, 8, 12), f);
  c.drawOval(const Rect.fromLTWH(56, 38, 8, 12), f);
  c.drawArc(
    const Rect.fromLTWH(36, 48, 28, 20),
    .2,
    pi - .4,
    false,
    Paint()
      ..color = face
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 5,
  );
}

class _StickerPainter extends CustomPainter {
  final Sticker s;
  final bool caption;
  final Animation<double> clock;
  final String? name;
  _StickerPainter(this.s, this.caption, this.clock, [this.name])
    : super(repaint: clock);

  String get _words => name ?? s.caption;

  double get _t => clock.value;
  double get _wave => sin(_t * 2 * pi);

  static const _tomato = Color(0xFFF4604E);

  Paint get _line => Paint()
    ..color = Brand.ink
    ..style = PaintingStyle.stroke
    ..strokeWidth = 3
    ..strokeCap = StrokeCap.round;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    if (s.isOrbReply) {
      s.art!(canvas, _t);
      return;
    }
    if (!caption) canvas.translate(0, 9);
    final mate = s.mate;
    if (s.art case final art?) {
      art(canvas, _t);
      if (caption) _caption(canvas);
      return;
    }
    if (mate == null) {
      _moving(canvas, () => _character(canvas, s.body));
    } else {
      // Two characters leaning on each other, moving in step.
      for (final (color, x, lean) in [(mate, 41.0, -.1), (s.body, -3.0, .1)]) {
        canvas.save();
        canvas.translate(x, 19);
        canvas.scale(.62);
        canvas.translate(50, 78);
        canvas.rotate(lean + _wave * .04 * lean.sign);
        canvas.translate(-50, -78);
        _moving(canvas, () => _character(canvas, color));
        canvas.restore();
      }
    }
    _extra(canvas);
    if (caption) _caption(canvas);
  }

  /// Applies this sticker's motion around the character's feet.
  void _moving(Canvas c, VoidCallback draw) {
    c.save();
    c.translate(50, 78);
    switch (s.motion) {
      case Motion.bounce:
        final up = sin(_t * 2 * pi).abs();
        c.translate(0, -7 * up);
        c.scale(1 - .04 * up, 1 + .05 * up);
      case Motion.wiggle:
        c.rotate(sin(_t * 4 * pi) * .09);
      case Motion.pulse:
        final k = 1 + .06 * sin(_t * 4 * pi).abs();
        c.scale(k, k);
      case Motion.shake:
        c.translate(sin(_t * 12 * pi) * 2.2, 0);
      case Motion.sway:
        c.rotate(_wave * .05);
        c.scale(1, 1 + .025 * _wave);
    }
    c.translate(-50, -78);
    draw();
    c.restore();
  }

  void _character(Canvas canvas, Color color) {
    final body = Path()
      ..moveTo(50, 10)
      ..cubicTo(74, 9, 85, 27, 84, 48)
      ..cubicTo(84, 70, 71, 78, 50, 78)
      ..cubicTo(28, 78, 16, 69, 16, 48)
      ..cubicTo(16, 27, 27, 10, 50, 10)
      ..close();
    final tuft = Path()
      ..moveTo(47, 12)
      ..quadraticBezierTo(43, 2, 53, 1)
      ..quadraticBezierTo(51, 6, 56, 11)
      ..close();
    final arms = Path();
    if (s.extra == Extra.arms) {
      arms
        ..addOval(Rect.fromCircle(center: const Offset(12, 38), radius: 8))
        ..addOval(Rect.fromCircle(center: const Offset(88, 38), radius: 8));
    }

    // White die-cut edge with a soft shadow, like a peeled sticker.
    canvas.drawPath(
      body.shift(const Offset(0, 1.5)),
      Paint()
        ..color = const Color(0x33000000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 9
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
    final edge = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8
      ..strokeJoin = StrokeJoin.round;
    for (final p in [body, tuft, arms]) {
      canvas.drawPath(p, edge);
    }

    final shade = Paint()..color = Color.lerp(color, Brand.ink, .16)!;
    canvas.drawPath(tuft, shade);
    canvas.drawPath(arms, shade);
    canvas.drawPath(body, Paint()..color = color);
    canvas.drawPath(
      Path.combine(
        PathOperation.difference,
        body,
        body.shift(const Offset(-5, -6)),
      ),
      shade,
    );
    canvas.drawOval(
      const Rect.fromLTWH(27, 17, 16, 8),
      Paint()..color = Colors.white.withValues(alpha: .45),
    );

    final cheek = Paint()..color = _tomato.withValues(alpha: .35);
    canvas.drawOval(const Rect.fromLTWH(21, 47, 11, 7), cheek);
    canvas.drawOval(const Rect.fromLTWH(68, 47, 11, 7), cheek);
    _eyes(canvas);
    _mouth(canvas);
  }

  void _heart(Canvas c, Offset o, double r, Color color) {
    final p = Path()
      ..moveTo(o.dx, o.dy + r)
      ..cubicTo(
        o.dx - r * 2,
        o.dy - r * .3,
        o.dx - r * .8,
        o.dy - r * 1.4,
        o.dx,
        o.dy - r * .4,
      )
      ..cubicTo(
        o.dx + r * .8,
        o.dy - r * 1.4,
        o.dx + r * 2,
        o.dy - r * .3,
        o.dx,
        o.dy + r,
      )
      ..close();
    c.drawPath(
      p,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
    c.drawPath(p, Paint()..color = color);
  }

  void _eyes(Canvas c) {
    void arc(double x, bool up) => c.drawArc(
      Rect.fromCenter(center: Offset(x, 40), width: 12, height: 11),
      up ? pi : 0,
      pi,
      false,
      _line,
    );
    void open(double x) {
      if (_t > .9 && _t < .96) return arc(x, false); // blink
      c.drawOval(
        Rect.fromCenter(center: Offset(x, 39), width: 13, height: 16),
        Paint()..color = Colors.white,
      );
      c.drawCircle(Offset(x + 1, 41), 4.6, Paint()..color = Brand.ink);
      c.drawCircle(Offset(x + 2.6, 39), 1.6, Paint()..color = Colors.white);
    }

    switch (s.eyes) {
      case Eyes.open:
        open(38);
        open(62);
      case Eyes.happy:
        arc(38, true);
        arc(62, true);
      case Eyes.closed:
        arc(38, false);
        arc(62, false);
      case Eyes.wink:
        open(38);
        arc(62, true);
      case Eyes.hearts:
        _heart(c, const Offset(37, 39), 7, Brand.berry);
        _heart(c, const Offset(63, 39), 7, Brand.berry);
      case Eyes.sad:
        open(38);
        open(62);
        c.drawLine(const Offset(30, 31), const Offset(41, 26), _line);
        c.drawLine(const Offset(70, 31), const Offset(59, 26), _line);
      case Eyes.angry:
        open(38);
        open(62);
        c.drawLine(const Offset(29, 26), const Offset(43, 33), _line);
        c.drawLine(const Offset(71, 26), const Offset(57, 33), _line);
      case Eyes.cool:
        final p = Paint()..color = Brand.ink;
        for (final x in [26.0, 52.0]) {
          c.drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromLTWH(x, 32, 22, 15),
              const Radius.circular(6),
            ),
            p,
          );
        }
        c.drawLine(const Offset(18, 34), const Offset(82, 34), _line);
        c.drawLine(
          const Offset(32, 42),
          const Offset(36, 37),
          _line..color = Colors.white70,
        );
    }
  }

  void _mouth(Canvas c) {
    switch (s.mouth) {
      case Mouth.smile:
        c.drawArc(
          const Rect.fromLTWH(41, 46, 18, 14),
          .2,
          pi - .4,
          false,
          _line,
        );
      case Mouth.grin:
      case Mouth.tongue:
        final m = Path()
          ..moveTo(37, 51)
          ..quadraticBezierTo(50, 54, 63, 51)
          ..quadraticBezierTo(61, 67, 50, 67)
          ..quadraticBezierTo(39, 67, 37, 51)
          ..close();
        final out = s.mouth == Mouth.tongue;
        c.drawPath(m, Paint()..color = Brand.ink);
        c.save();
        if (!out) c.clipPath(m);
        c.drawOval(
          out
              ? const Rect.fromLTWH(48, 59, 12, 15)
              : const Rect.fromLTWH(42, 60, 16, 11),
          Paint()..color = _tomato,
        );
        c.restore();
      case Mouth.small:
        c.drawCircle(const Offset(50, 55), 3.6, Paint()..color = Brand.ink);
      case Mouth.sad:
        c.drawArc(
          const Rect.fromLTWH(41, 53, 18, 14),
          pi + .2,
          pi - .4,
          false,
          _line,
        );
      case Mouth.wavy:
        c.drawPath(
          Path()
            ..moveTo(40, 56)
            ..quadraticBezierTo(45, 50, 50, 56)
            ..quadraticBezierTo(55, 62, 60, 56),
          _line,
        );
    }
  }

  void _extra(Canvas c) {
    switch (s.extra) {
      case Extra.none:
      case Extra.arms:
        break;
      case Extra.hearts:
        _heart(c, Offset(86, 17 - 5 * _wave), 7 + _wave, Brand.berry);
        _heart(c, Offset(14, 23 + 5 * _wave), 5 - _wave, _tomato);
        if (s.mate != null) {
          _heart(c, Offset(50, 14 - 3 * _wave), 8 + 1.4 * _wave, Brand.berry);
        }
      case Extra.tears:
        final fall = (_t * 2) % 1;
        for (final x in [25.0, 75.0]) {
          c.save();
          c.translate(0, 14 * fall);
          c.drawPath(
            Path()
              ..moveTo(x, 43)
              ..quadraticBezierTo(x + 7, 55, x, 56)
              ..quadraticBezierTo(x - 7, 55, x, 43),
            Paint()
              ..color = const Color(0xFF2E8FE0)
                  .withValues(alpha: 1 - fall * fall),
          );
          c.restore();
        }
      case Extra.zzz:
        _text(
          c,
          'z',
          Offset(85 + 2 * _wave, 22),
          17,
          Paint()..color = Brand.ink,
        );
        _text(
          c,
          'z',
          Offset(94 - 2 * _wave, 9),
          12,
          Paint()..color = Brand.ink,
        );
      case Extra.sparks:
        for (final (x, y, size) in [
          (88.0, 15.0, 7.0),
          (11.0, 22.0, 5.5),
          (93.0, 58.0, 4.5),
        ]) {
          final r = size * (1 + .3 * sin(_t * 4 * pi + x));
          final p = Path()..moveTo(x, y - r);
          for (var i = 1; i < 8; i++) {
            final a = -pi / 2 + i * pi / 4, k = i.isEven ? r : r * .35;
            p.lineTo(x + cos(a) * k, y + sin(a) * k);
          }
          c.drawPath(p..close(), Paint()..color = const Color(0xFFFF9F1C));
        }
      case Extra.steam:
        final p = Paint()..color = const Color(0xFFCDBFC5);
        for (final x in [12.0, 88.0]) {
          c.drawCircle(Offset(x, 17 - 2 * _wave), 6, p);
          c.drawCircle(Offset(x + (x < 50 ? -4 : 4), 9 - 3 * _wave), 4, p);
        }
      case Extra.cup:
        final cup = RRect.fromRectAndCorners(
          const Rect.fromLTWH(70, 48, 20, 20),
          bottomLeft: const Radius.circular(8),
          bottomRight: const Radius.circular(8),
        );
        c.drawArc(
          const Rect.fromLTWH(84, 51, 12, 12),
          -pi / 2,
          pi,
          false,
          _line,
        );
        c.drawRRect(cup.inflate(2), Paint()..color = Colors.white);
        c.drawRRect(cup, Paint()..color = Brand.berry);
        c.drawRect(
          const Rect.fromLTWH(70, 48, 20, 4),
          Paint()..color = const Color(0xFF6B3A24),
        );
      case Extra.bell:
        c.save();
        c.translate(71, 1);
        c.scale(.27);
        _paintBell(c, Brand.berry, Colors.white);
        c.restore();
    }
  }

  TextPainter _layout(String text, double size, Paint paint) => TextPainter(
    textDirection: TextDirection.ltr,
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontSize: size,
        letterSpacing: .3,
        fontWeight: FontWeight.w900,
        foreground: paint,
      ),
    ),
  )..layout();

  void _text(Canvas c, String text, Offset at, double size, Paint paint) {
    final t = _layout(text, size, paint);
    t.paint(c, at - Offset(t.width / 2, t.height / 2));
  }

  void _caption(Canvas c) {
    final outline = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeJoin = StrokeJoin.round;
    var size = 20.0;
    final w = _layout(_words, size, outline).width;
    if (w > 88) size *= 88 / w;
    c.save();
    c.translate(50, 84);
    c.rotate(-.06);
    _text(c, _words, Offset.zero, size, outline);
    _text(
      c,
      _words,
      Offset.zero,
      size,
      Paint()..color = Color.lerp(s.body, Brand.ink, .45)!,
    );
    c.restore();
  }

  @override
  bool shouldRepaint(_StickerPainter old) =>
      old.s != s || old.caption != caption || old.name != name;
}
