import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'pixels.dart';

/// One square of every heart. All are drawn with squares of this size.
const _cell = 4.0;

// k is the outline, d the shade, w the light.
const _small = [
  '.kkk.kkk.',
  'kowokoook',
  'kwooooook',
  'koooooodk',
  '.koooodk.',
  '..koodk..',
  '...kdk...',
  '....k....',
];
const _middle = [
  '..kkk...kkk..',
  '.koook.koook.',
  'kowwookoooook',
  'kowoooooooodk',
  'koooooooooodk',
  'koooooooooodk',
  '.koooooooodk.',
  '..koooooodk..',
  '...koooodk...',
  '....koodk....',
  '.....kdk.....',
  '......k......',
];
const _large = [
  '...kkkk.......kkkk...',
  '..kooook.....kooook..',
  '.kooooook...kooooook.',
  'koowwooook.kooooooook',
  'kowwooooookoooooooodk',
  'kowwooooooooooooooodk',
  'koooooooooooooooooodk',
  'koooooooooooooooooodk',
  'koooooooooooooooooddk',
  '.koooooooooooooooddk.',
  '..koooooooooooooddk..',
  '...koooooooooooddk...',
  '....koooooooooddk....',
  '.....koooooooddk.....',
  '......koooooddk......',
  '.......koooddk.......',
  '........koddk........',
  '.........kdk.........',
  '..........k..........',
];
const _plain = [
  '.##.##.',
  '#######',
  '#######',
  '.#####.',
  '..###..',
  '...#...',
];

/// Colours of one heart, by letter.
typedef HeartInk = Map<String, Color>;

/// The squares of a heart as one shape, made once: one call draws it.
final _made = <(List<String>, HeartInk), ui.Vertices>{};
ui.Vertices _shape(List<String> art, HeartInk ink) => _made[(art, ink)] ??= () {
  final at = <double>[], colors = <int>[];
  for (final (y, row) in art.indexed) {
    for (var x = 0; x < row.length;) {
      var end = x + 1;
      while (end < row.length && row[end] == row[x]) {
        end++;
      }
      if (ink[row[x]] case final c?) {
        final l = x + .0, r = end + .0, t = y + .0, b = y + 1.0;
        at.addAll([l, t, r, t, l, b, r, t, r, b, l, b]);
        colors.addAll(List.filled(6, c.toARGB32()));
      }
      x = end;
    }
  }
  return ui.Vertices.raw(
    VertexMode.triangles,
    Float32List.fromList(at),
    colors: Int32List.fromList(colors),
  );
}();

final _paint = Paint()..isAntiAlias = false;

/// With its middle [x], [y] squares away from where the canvas is.
void _heart(
  Canvas c,
  double cell,
  List<String> art,
  HeartInk ink,
  int x,
  int y,
) {
  c.save();
  c.scale(cell);
  c.translate(x - (art.first.length ~/ 2) + .0, y - (art.length ~/ 2) + .0);
  c.drawVertices(_shape(art, ink), BlendMode.dst, _paint);
  c.restore();
}

/// A small one in one colour. It moves two units at a time.
void pixelHeartAt(Canvas c, Offset at, double r, Color color) {
  c.save();
  c.translate((at.dx / 2).round() * 2 - r, (at.dy / 2).round() * 2 - r * .85);
  PixelGrid(c).art(_plain, r * 2, (s) => s == '#' ? color : null);
  c.restore();
}

/// The large heart in blocks of three by three: where, and its letter.
final _blocks = [
  for (var y = 1; y < _large.length; y += 3)
    for (var x = 1; x < 21; x += 3)
      if (_large[y][x] != '.') (x - 10, y - 9, _large[y][x]),
];

/// Where the small hearts start, where they land, and how high they hop.
const _hops = [
  (0, 0, 0, 15, 18),
  (-8, -2, -14, 12, 5),
  (8, -2, 14, 12, 5),
  (-9, -9, -20, 0, 9),
  (9, -9, 20, 0, 9),
];

/// A heart pops up in four pictures, beats once, lights up and falls apart.
void pixelBurst(Canvas c, Size size, double t, Pc pc) {
  if (t <= 0 || t >= 1) return;
  final step = (t * 18).floor();
  c.save();
  c.translate(size.width / 2, size.height / 2);
  final g = PixelGrid(c), cell = g.wide(_cell);
  if (step < 7) {
    final (art, up) = const [
      (_small, 0), (_middle, 1), (_large, 3), (_large, 0), //
      (_middle, 0), (_large, 0), (_large, 0),
    ][step];
    _heart(c, cell, art, step == 6 ? pc.flash : pc.theirs, 0, -up);
    c.restore();
    return;
  }

  final n = step - 6; // 1 to 11
  for (final (i, (x, y, letter)) in _blocks.indexed) {
    // Every block gets smaller, and some are gone sooner.
    final big = 3 - (n + i % 3) ~/ 3;
    if (big <= 0) continue;
    final out = 1 + n * (.26 + i % 4 * .05);
    final l = (x * out).round(), top = (y * out + n * n * .16 - n * .5).round();
    g.box(
      l * cell,
      top * cell,
      (l + big) * cell,
      (top + big) * cell,
      pc.theirs[letter]!,
    );
  }
  // Five hearts hop out, land and hop once more.
  for (final (i, (x, y, toX, floor, hop)) in _hops.indexed) {
    // They blink before they go.
    if (n > 8 && n.isOdd) continue;
    final k = n <= 6 ? n / 6 : (n - 6) / 6;
    final from = n <= 6 ? y : floor, up = (n <= 6 ? hop : 5) * 4 * k * (1 - k);
    _heart(
      c,
      cell,
      _small,
      i == 1 || i == 2 ? pc.mine : pc.theirs,
      (x + (toX - x) * n / 11).round(),
      (from + (floor - from) * k - up).round(),
    );
  }
  c.restore();
}

/// One step of the shower takes a twentieth of a second.
const _steps = 64;

/// Thrown in from the side they belong to, they bounce across to the other. In
/// parts of the chat, so that it fits every size. Made once.
final _thrown = () {
  final r = Random(5);
  return [
    for (var i = 0; i < 10; i++)
      () {
        final across = 24 + r.nextInt(7);
        var y = i * 7 % 10 * .05, speed = -.02 * r.nextDouble();
        final at = <double>[];
        final landed = <int>[];
        for (var n = 0; n <= across; n++) {
          at.add(y);
          speed += .011;
          y += speed;
          if (y > 1) {
            y = 1;
            speed = -speed * .8;
            landed.add(n + 1);
          }
        }
        return (
          start: i * 3,
          mine: i.isOdd,
          art: i % 5 < 3 ? _middle : _small,
          y: at,
          landed: landed,
        );
      }(),
  ];
}();

/// The end of a nudge fight: your hearts and theirs bounce through the chat as
/// the cards did when the game was won.
void pixelShower(Canvas c, Size size, double t, Pc pc) {
  if (t <= 0 || t >= 1) return;
  final step = (t * _steps).floor();
  c.save();
  final g = PixelGrid(c), cell = g.wide(_cell);
  final wide = size.width / cell, high = size.height / cell;
  for (final h in _thrown) {
    final ink = h.mine ? pc.mine : pc.theirs, last = h.y.length - 1;
    final half = h.art.length / 2 + 1, n = step - h.start;
    int x(int n) {
      final way = -half + (wide + half * 2) * n / last;
      return (h.mine ? wide - way : way).round();
    }

    void copy(int i, List<String> art) {
      final y = half + (high - half * 2) * h.y[i];
      _heart(c, cell, art, ink, x(i), y.round());
    }

    // Copies stay behind for a moment, small when they are old.
    for (var i = max(0, (n - 7) ~/ 2 * 2); i < n && i <= last; i += 2) {
      copy(i, n - i > 4 ? _small : h.art);
    }
    if (n >= 0 && n <= last) copy(n, h.art);
    // Squares jump up where it lands.
    for (final at in h.landed) {
      final k = n - at;
      if (k < 0 || k > 4 || at > last) continue;
      for (final (dx, up) in const [(-2, 2), (-1, 3), (1, 3), (2, 2)]) {
        final l = (x(at) + dx * (2 + k)) * cell;
        final b = (high.floor() - up * k + k * k ~/ 2) * cell;
        final big = (k < 3 ? 2 : 1) * cell;
        g.box(l, b - big, l + big, b, ink['o']!);
      }
    }
  }
  c.restore();
}

/// Blocks fill a bar, as when something loads.
class LoadingBar extends CustomPainter {
  final Animation<double> clock;
  final Pc pc;
  LoadingBar(this.clock, this.pc) : super(repaint: clock);

  @override
  void paint(Canvas canvas, Size size) {
    pc.groove.paint(canvas, Offset.zero & size);
    canvas.save();
    final g = PixelGrid(canvas), e = g.wide(2);
    for (var i = 0; i < min(5, (clock.value * 7).floor()); i++) {
      final l = e * 2 + i * e * 3;
      if (l + e * 2 > size.width) break;
      g.box(l, e * 2, l + e * 2, g.at(size.height) - e * 2, pc.accent);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(LoadingBar old) => old.pc != pc || old.clock != clock;
}

/// A raised knob in a groove. On, the groove is lit and has a tick.
class PixelToggle extends StatelessWidget {
  final bool on;
  final Pc pc;
  const PixelToggle(this.on, this.pc, {super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 52,
    height: 32,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: EdgeBox(
        on ? pc.lit : pc.groove,
        padding: const EdgeInsets.all(2),
        child: Row(
          textDirection: on ? TextDirection.ltr : TextDirection.rtl,
          children: [
            Expanded(
              child: Center(
                child: PixelArt(
                  on ? _tick : _none,
                  size: 16,
                  color: on ? Colors.white : pc.shade,
                ),
              ),
            ),
            SizedBox(
              width: 24,
              child: EdgeBox(
                pc.up,
                child: Center(child: PixelArt(_grip, size: 12, color: pc.dots)),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  static const _tick = [
    '........',
    '.......#',
    '......##',
    '#....##.',
    '##..##..',
    '.####...',
    '..##....',
    '........',
  ];
  static const _none = [
    '........',
    '..####..',
    '.##..##.',
    '.#....#.',
    '.#....#.',
    '.##..##.',
    '..####..',
    '........',
  ];
  static const _grip = [
    '......', '#.#.#.', '#.#.#.', '#.#.#.', '#.#.#.', '......', //
  ];
}
