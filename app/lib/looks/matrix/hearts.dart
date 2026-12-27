import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'rain.dart';
import 'tones.dart';

/// A heart of blocks.
const heartRows = [
  ' ##   ## ',
  '#### ####',
  '#########',
  '#########',
  ' ####### ',
  '  #####  ',
  '   ###   ',
  '    #    ',
];

final _blocks = () {
  final p = Path();
  for (final (y, row) in heartRows.indexed) {
    for (var x = 0; x < 9; x++) {
      if (row[x] == '#') p.addRect(Rect.fromLTWH(x - 4.5, y - 4, 1, 1));
    }
  }
  return p;
}();

void pixelHeart(Canvas c, Offset at, double r, Color color) {
  c.save();
  c.translate(at.dx, at.dy);
  c.scale(r / 4.5);
  c.drawPath(
    _blocks,
    Paint()
      ..color = color
      ..isAntiAlias = false,
  );
  c.restore();
}

/// One character of a big heart. [rim] when it is on the edge.
typedef _Cell = ({int x, int y, bool rim});

/// A heart of characters, [wide] of them across and about as many down, around
/// the middle one.
List<_Cell> _heart(int wide) {
  bool on(int x, int y) {
    final a = (x / (wide / 2)).abs();
    final b = 1.2 * (.17 - y * _h / _w / (wide / 2)) - .75 * sqrt(a);
    // One character is enough for the point.
    return a * a + b * b < 1 && (y < 1 || x != 0 || on(1, y - 1));
  }

  final n = wide ~/ 2 + 1;
  return [
    for (var y = -n; y <= n; y++)
      for (var x = -n; x <= n; x++)
        if (on(x, y))
          (
            x: x,
            y: y,
            rim:
                !(on(x - 1, y) && on(x + 1, y) && on(x, y - 1) && on(x, y + 1)),
          ),
  ];
}

/// Always the same number for the same two.
int _mix(int a, int b) {
  final n = (a * 7919 + b * 104729 + 13) & 0xffffff;
  return ((n ^ (n >> 7)) * 48271) & 0xffffff;
}

double _part(int a, int b) => _mix(a, b) % 1000 / 1000;

const _w = 15.0, _h = 16.0, _top = 6;

/// Collects characters by brightness, so that a whole screen of them takes
/// eight strokes of the pen.
class _Print {
  final _ink = [for (var i = 0; i <= _top; i++) Path()];
  final _ground = Path();

  /// [level] goes from 0 to 1 and is brightest at 1. A [solid] one lies on a
  /// block of its own, so that the heart stands out from messages and rain.
  void add(int sign, double x, double y, double level, {bool solid = false}) {
    if (level <= 0) return;
    _ink[(level * _top).round().clamp(0, _top)].addPath(
      signs[sign % signs.length],
      Offset(x + 2.3, y + 2.6),
    );
    if (solid) _ground.addRect(Rect.fromLTWH(x, y, _w, _h));
  }

  void paint(Canvas c, Tones tones) {
    c.drawPath(
      _ground,
      Paint()
        ..color = tones.hollow
        ..isAntiAlias = false,
    );
    for (final (i, p) in _ink.indexed) {
      c.drawPath(
        p,
        Paint()
          ..color = i == _top
              ? tones.bright
              : tones.line.withValues(alpha: .16 + .84 * i / (_top - 1))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8,
      );
    }
  }
}

/// 1 at [at], going down to 0 within [far] on both sides.
double _near(double t, double at, double far) =>
    max(0, 1 - (t - at).abs() / far);

final _small = _heart(11);

/// Characters rush in from all sides and become a heart. It beats, glitches
/// twice, and falls apart into rain.
void codeBurst(Canvas c, Size size, double t, Tones tones) {
  if (t == 0 || t == 1) return;
  final print = _Print();
  final glitch = t > .36 && t < .41
      ? 1
      : t > .52 && t < .58
      ? 2
      : 0;
  for (final (i, cell) in _small.indexed) {
    final come = ((t - _part(i, 1) * .16) / .16).clamp(0.0, 1.0);
    if (come == 0) continue;
    // The point lets go first.
    final leave = .62 + (6 - cell.y) * .012 + _part(i, 2) * .1;
    final gone = ((t - leave) / (.98 - leave)).clamp(0.0, 1.0);
    if (gone == 1) continue;
    final far = (1 - Curves.easeOutCubic.transform(come)) * 100;
    var (x, y) = (cell.x * _w, cell.y * _h + 170 * gone * gone);
    switch (i % 4) {
      case 0:
        x -= far;
      case 1:
        x += far;
      case 2:
        y -= far;
      case _:
        y += far;
    }
    final still = come == 1 && gone == 0;
    if (glitch > 0 && _mix(cell.y, glitch) % 5 < 2) {
      x += (_mix(cell.y, glitch + 5) % 5 - 2) * 9;
    }
    final beat = max(_near(t, .34, .07), _near(t, .48, .07));
    final level = !still
        ? (gone > 0 ? (gone < .15 ? 1.0 : .8 * (1 - gone)) : .4 + .6 * come)
        : (cell.rim ? 1.0 : .8) + beat * .2;
    // A few keep changing.
    final turn = !still || _mix(i, (t * 12).floor()) % 4 == 0
        ? (t * 26).floor()
        : 0;
    print.add(_mix(i, turn), x - _w / 2, y - _h / 2, level, solid: still);
  }
  c.save();
  c.translate(size.width / 2, size.height / 2);
  c.scale(.8 + .07 * max(_near(t, .34, .07), _near(t, .48, .07)));
  print.paint(c, tones);
  c.restore();
}

/// How many characters fit beside each other.
const _across = 26;

/// Hearts in the rain: the middle, as parts of the screen, and how wide.
final _big = [
  for (final (x, y, wide) in const [
    (.5, .45, 15),
    (.2, .13, 7),
    (.8, .15, 9),
    (.18, .81, 9),
    (.8, .79, 7),
  ])
    (x: (x * _across).floor(), y: y, cells: _heart(wide)),
];

/// When a drop starts in a column, and how long it takes to the bottom.
(double, double) _drop(int column, int n) =>
    (n * .26 + _part(column, n) * .13, .3 + _part(column, n + 9) * .14);

/// Code pours down over the chat. Where it passes a heart the characters stay
/// lit; the hearts beat twice, then drain away downwards.
void codeShower(Canvas c, Size size, double t, Tones tones) {
  if (t == 0 || t == 1 || size.isEmpty) return;
  final scale = size.width / _across / _w;
  final rows = (size.height / scale / _h).ceil();
  final print = _Print();
  final lights = <int>{};

  for (final (n, heart) in _big.indexed) {
    final beat = [.5, .6].fold(0.0, (a, at) => max(a, _near(t, at, .05)));
    for (final cell in heart.cells) {
      final x = heart.x + cell.x, y = (heart.y * rows).floor() + cell.y;
      final (start, long) = _drop(x, 0);
      final lit = t - start - long * y / rows;
      if (lit < 0) continue;
      final leave = .66 + n % 3 * .02 + _part(x, 3) * .1;
      final gone = ((t - leave) / (.97 - leave)).clamp(0.0, 1.0);
      if (gone == 1) continue;
      final level = gone > 0
          ? .9 * (1 - gone)
          : lit < .035
          ? 1.0
          : (cell.rim ? 1.0 : .8) + beat * .2;
      if (gone == 0) lights.add(y * _across + x);
      final turn = _mix(x * 40 + y, (t * 22).floor()) % 9 == 0 ? 7 : 0;
      print.add(
        _mix(x, y + turn),
        x * _w,
        // From line to line, as on a terminal.
        (y + (rows * gone * gone).floor()) * _h,
        level,
        solid: gone == 0,
      );
    }
  }

  for (var x = 0; x < _across; x++) {
    for (var n = 0; n < 2; n++) {
      final (start, long) = _drop(x, n);
      if (t < start) continue;
      final head = ((t - start) / long * rows).floor();
      final tail = 7 + _mix(x, n + 20) % 8;
      for (var k = 0; k < tail; k++) {
        final y = head - k;
        if (y < 0 || y >= rows || lights.contains(y * _across + x)) continue;
        print.add(_mix(x, y), x * _w, y * _h, k == 0 ? 1 : .7 * (1 - k / tail));
      }
    }
  }

  c.save();
  c.scale(scale);
  print.paint(c, tones);
  c.restore();
}

/// Three characters are typed by a block cursor, then the line is empty again.
class CodeTyping extends CustomPainter {
  final Animation<double> clock;
  final Color color;
  CodeTyping(this.clock, this.color) : super(repaint: clock);

  @override
  void paint(Canvas c, Size size) {
    final typed = min(3, (clock.value * 4).floor());
    final p = Path();
    for (var i = 0; i < typed; i++) {
      p.addPath(signs[const [4, 13, 33][i]], Offset(i * 11 + .5, 2));
    }
    c.scale(size.width / 43);
    c.drawPath(
      p,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8,
    );
    c.drawRect(Rect.fromLTWH(typed * 11, 0, 9, 16), Paint()..color = color);
  }

  @override
  bool shouldRepaint(CodeTyping old) => old.color != color;
}

/// A switch with a block in it: filled with a 1 when it is on, an empty box
/// with a 0 when it is off.
class BitSwitch extends CustomPainter {
  final Skin skin;
  final bool on;
  const BitSwitch(this.skin, this.on);

  @override
  void paint(Canvas c, Size size) {
    const box = Rect.fromLTRB(.75, 2.75, 51.25, 29.25);
    final ink = Paint()..color = on ? skin.onStrong : skin.muted;
    final pen = Paint()
      ..color = on ? skin.strong : skin.muted
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    if (on) c.drawRect(box, Paint()..color = skin.strong);
    c.drawRect(box, pen);
    c.drawRect(Rect.fromLTWH(on ? 28 : 6, 8, 18, 16), ink);
    pen
      ..color = ink.color
      ..strokeWidth = 2;
    on
        ? c.drawPath(
            Path()
              ..moveTo(12, 13)
              ..lineTo(15.5, 10.5)
              ..lineTo(15.5, 22),
            pen,
          )
        : c.drawRect(const Rect.fromLTRB(34, 11, 41, 21), pen);
  }

  @override
  bool shouldRepaint(BitSwitch old) => old.on != on || old.skin != skin;
}
