import 'dart:math';

import 'package:flutter/material.dart';

import 'tones.dart';

/// Half the diagonal of the square in a heart that is 2 wide.
const _d = .8284;

/// A square on its corner with half a circle on both upper sides.
final _heart = Path()
  ..moveTo(0, _d + .086)
  ..lineTo(-_d, .086)
  ..arcToPoint(
    const Offset(0, .086 - _d),
    radius: const Radius.circular(_d / sqrt2),
  )
  ..arcToPoint(
    const Offset(_d, .086),
    radius: const Radius.circular(_d / sqrt2),
  )
  ..close();

/// The same, cut along the middle both ways.
final _quarters = [
  for (final x in const [-1.0, 0.0])
    for (final y in const [-1.0, 0.0])
      Path.combine(
        PathOperation.intersect,
        _heart,
        Path()..addRect(Rect.fromLTWH(x, y, 1, 1)),
      ),
];

/// How far [t] is between [from] and [to], slow at both ends.
double _ease(double t, double from, double to) =>
    Curves.easeInOutCubic.transform(((t - from) / (to - from)).clamp(0, 1));

/// [edge] is a line of paper around it, so that it shows on any message.
void _draw(Canvas c, Path shape, Offset at, double r, Color color, Color edge) {
  if (r < .3) return;
  c.save();
  c.translate(at.dx, at.dy);
  c.scale(r);
  c.drawPath(
    shape,
    Paint()
      ..color = edge
      ..style = PaintingStyle.stroke
      ..strokeWidth = min(4 / r, .35),
  );
  c.drawPath(shape, Paint()..color = color);
  c.restore();
}

void swissHeart(Canvas c, Offset at, double r, Color color) {
  c.save();
  c.translate(at.dx, at.dy);
  c.scale(r);
  c.drawPath(_heart, Paint()..color = color);
  c.restore();
}

/// A heart is cut in four, and the pieces slide out over a grid: sideways, then
/// up and down. Behind it is a smaller one that does the same, then the last.
void swissBurst(Canvas c, Size size, double t, SwissTones tones) {
  if (t == 0 || t == 1) return;
  final middle = size.center(Offset.zero), cell = size.width / 12;
  void cut(double r, double from, double far, Color color) {
    if (t < from) return _draw(c, _heart, middle, r, color, tones.paper);
    final wide = _ease(t, from, from + .18) * far;
    final high = _ease(t, from + .12, from + .3) * far;
    final left = 1 - _ease(t, from + .32, from + .5);
    for (final (i, piece) in _quarters.indexed) {
      final way = Offset(i < 2 ? -wide : wide, i.isEven ? -high : high);
      _draw(c, piece, middle + way, r * left, color, tones.paper);
    }
  }

  if (t > .46) {
    final last = cell * 1.3 * (1 - _ease(t, .84, .98));
    _draw(c, _heart, middle, last, SwissTones.block, tones.paper);
  }
  if (t > .18) cut(cell * 2.2, .46, cell * 2, tones.ink);
  cut(cell * 3.4 * _ease(t, 0, .12), .18, cell * 2.5, SwissTones.block);
}

/// Rows of small hearts slide in from both sides. Like dots in a printed
/// picture they grow into one big heart, which beats, and leave by columns.
void swissShower(Canvas c, Size size, double t, SwissTones tones) {
  if (t == 0 || t == 1) return;
  final w = size.width, h = size.height;
  final side = max(52.0, sqrt(w * h / 80));
  final across = max(1, w ~/ side), cell = w / across;
  final down = (h / cell).ceil(), top = (h - down * cell) / 2;
  final big = min(w * .5, h * .42);
  final beat = sin(_ease(t, .46, .64) * pi) * .4;
  final grown = _ease(t, .22, .46) * (1 - beat);
  for (var y = 0; y < down; y++) {
    final late = (down - 1 - y) / down * .14;
    final come = 1 - _ease(t, late, late + .2);
    for (var x = 0; x < across; x++) {
      final soon = x / across * .12;
      final go = _ease(t, .66 + soon, .87 + soon);
      final at = Offset((x + .5) * cell, top + (y + .5) * cell);
      // Outside the big heart this is more than 0, inside less.
      final p = (at - Offset(w / 2, h / 2)) / big;
      final px = p.dx.abs(), py = p.dy - .086, d = _d * grown;
      final out = min(
        (px + py.abs() - d) / sqrt2,
        Offset(px - d / 2, py + d / 2).distance - d / sqrt2,
      );
      final full = grown == 0 ? 0.0 : (.5 - out * 3.2).clamp(0.0, 1.0);
      _draw(
        c,
        _heart,
        at +
            Offset(
              (y.isEven ? -1 : 1) * come * (w + cell),
              (x.isEven ? -1 : 1) * go * (h + cell),
            ),
        cell * (.13 + .32 * full),
        full > .4 ? SwissTones.block : tones.ink,
        tones.paper,
      );
    }
  }
}

/// Three small hearts, one after the other big and red.
class SwissTyping extends StatelessWidget {
  final Animation<double> clock;
  final SwissTones tones;
  const SwissTyping(this.clock, this.tones, {super.key});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(38, 14), painter: _Typing(clock, tones));
}

class _Typing extends CustomPainter {
  final Animation<double> clock;
  final SwissTones tones;
  _Typing(this.clock, this.tones) : super(repaint: clock);

  @override
  void paint(Canvas c, Size size) {
    for (var i = 0; i < 3; i++) {
      final far = ((clock.value - i / 3 + .5) % 1 - .5).abs();
      final near = 1 - _ease(far, .04, .26);
      swissHeart(
        c,
        Offset(6 + i * 13, size.height / 2),
        3 + 3 * near,
        near > .5 ? tones.red : tones.ink,
      );
    }
  }

  @override
  bool shouldRepaint(_Typing old) => old.tones != tones;
}

/// Off is an empty box, on a red one. The block in it slides across.
class SwissToggle extends StatelessWidget {
  final bool on;
  final SwissTones tones;
  const SwissToggle(this.on, this.tones, {super.key});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(end: on ? 1.0 : 0.0),
    duration: const Duration(milliseconds: 180),
    builder: (_, t, _) =>
        CustomPaint(size: const Size(52, 32), painter: _Toggle(t, tones)),
  );
}

class _Toggle extends CustomPainter {
  final double on;
  final SwissTones tones;
  const _Toggle(this.on, this.tones);

  @override
  void paint(Canvas c, Size size) {
    final t = Curves.easeInOutCubic.transform(on);
    final box = Offset.zero & size;
    c.drawRect(box, Paint()..color = tones.paper);
    c.drawRect(
      Rect.fromLTWH(0, 0, size.width * t, size.height),
      Paint()..color = SwissTones.block,
    );
    c.drawRect(
      box.deflate(.75),
      Paint()
        ..color = t > .5 ? SwissTones.block : tones.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    c.drawRect(
      Rect.fromLTWH(6 + 20 * t, 6, 20, 20),
      Paint()..color = t > .5 ? Colors.white : tones.ink,
    );
  }

  @override
  bool shouldRepaint(_Toggle old) => old.on != on || old.tones != tones;
}
