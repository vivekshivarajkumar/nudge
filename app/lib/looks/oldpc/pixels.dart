import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

import '../../widgets/cute_icons.dart';

/// Puts the canvas on whole pixels of the screen, so that no edge is blurred
/// on phones that have 2.6 or 3.5 of them in one unit. Save the canvas before.
class PixelGrid {
  final Canvas canvas;

  /// Screen pixels in one unit. 0 while turned: nothing can be sharp then.
  final double _k;
  const PixelGrid._(this.canvas, this._k);

  factory PixelGrid(Canvas c) {
    final m = c.getTransform();
    if (m[1] != 0 || m[4] != 0 || m[0] <= 0 || m[0] != m[5]) {
      return PixelGrid._(c, 0);
    }
    final ratio =
        WidgetsBinding.instance.platformDispatcher.views.first.devicePixelRatio;
    final k = m[0] * ratio, x = m[12] * ratio, y = m[13] * ratio;
    c.translate((x.roundToDouble() - x) / k, (y.roundToDouble() - y) / k);
    return PixelGrid._(c, k);
  }

  double at(double v) => _k == 0 ? v : (v * _k).roundToDouble() / _k;

  /// Like [at], but never nothing.
  double wide(double v) => _k == 0 ? v : max(1, (v * _k).round()) / _k;

  void box(double l, double t, double r, double b, Color color) =>
      canvas.drawRect(
        Rect.fromLTRB(l, t, r, b),
        Paint()
          ..color = color
          ..isAntiAlias = _k == 0,
      );

  /// A picture out of letters, one for every square, in the middle of a box
  /// that is [size] wide and high. All squares come out equally big.
  void art(List<String> rows, double size, Color? Function(String) color) {
    final across = rows.first.length;
    final cell = wide(size / across), from = at((size - cell * across) / 2);
    for (final (y, row) in rows.indexed) {
      for (var x = 0; x < across;) {
        var end = x + 1;
        while (end < across && row[end] == row[x]) {
          end++;
        }
        if (color(row[x]) case final c?) {
          box(
            from + x * cell,
            from + y * cell,
            from + end * cell,
            from + (y + 1) * cell,
            c,
          );
        }
        x = end;
      }
    }
  }
}

/// The raised and sunken edges of old windows.
class Edge {
  final Color? fill;
  final Color light, dark;

  /// Lit from below: pressed in.
  final bool sunken;
  const Edge(this.light, this.dark, {this.fill, this.sunken = false});

  static const grey = Color(0xFFC9C6BD), shade = Color(0xFF55534C);
  static const up = Edge(Colors.white, shade, fill: grey);
  static const down = Edge(
    Colors.white,
    shade,
    fill: Color(0xFFE4E2DB),
    sunken: true,
  );
  static const well = Edge(
    Color(0xFFF2F0EA),
    shade,
    fill: Colors.white,
    sunken: true,
  );
  static const blue = Edge(
    Color(0xFF5A78E0),
    Color(0xFF04113F),
    fill: Color(0xFF0A2A9C),
  );

  /// [top] and [bottom] are false where the next piece of a list follows.
  void paint(Canvas c, Rect r, {bool top = true, bool bottom = true}) {
    c.save();
    c.translate(r.left, r.top);
    final g = PixelGrid(c);
    final w = g.at(r.width), h = g.at(r.height), e = g.wide(2);
    if (fill case final fill?) g.box(0, 0, w, h, fill);
    final first = sunken ? dark : light, last = sunken ? light : dark;
    g.box(w - e, 0, w, h, last);
    if (bottom) g.box(0, h - e, w, h, last);
    g.box(0, 0, e, h, first);
    if (top) g.box(0, 0, w, e, first);
    c.restore();
  }
}

class EdgeBox extends StatelessWidget {
  final Edge edge;
  final EdgeInsets padding;
  final Widget? child;
  const EdgeBox(
    this.edge, {
    super.key,
    this.padding = EdgeInsets.zero,
    this.child,
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _EdgePainter(edge),
    child: Padding(padding: padding, child: child),
  );
}

class _EdgePainter extends CustomPainter {
  final Edge edge;
  const _EdgePainter(this.edge);

  @override
  void paint(Canvas canvas, Size size) =>
      edge.paint(canvas, Offset.zero & size);

  @override
  bool shouldRepaint(_EdgePainter old) => old.edge != edge;
}

/// One plain colour, with edges as sharp as the others.
class Flat extends StatelessWidget {
  final Color color;
  final Widget? child;
  const Flat(this.color, {super.key, this.child});

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _FlatPainter(color), child: child);
}

class _FlatPainter extends CustomPainter {
  final Color color;
  const _FlatPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final g = PixelGrid(canvas);
    g.box(0, 0, g.at(size.width), g.at(size.height), color);
  }

  @override
  bool shouldRepaint(_FlatPainter old) => old.color != color;
}

/// One row of a sunken white list, with dots under it.
class ListPiece extends CustomPainter {
  final bool first, last;
  const ListPiece({required this.first, required this.last});

  @override
  void paint(Canvas canvas, Size size) {
    Edge.well.paint(canvas, Offset.zero & size, top: first, bottom: last);
    if (last) return;
    canvas.save();
    final g = PixelGrid(canvas), e = g.wide(2);
    final y = g.at(size.height) - e / 2;
    final dots = <double>[
      for (var x = e * 2; x < size.width - e * 3; x += e * 2) ...[
        x, y, x + e, y, //
      ],
    ];
    canvas.drawRawPoints(
      PointMode.lines,
      Float32List.fromList(dots),
      Paint()
        ..color = const Color(0xFF8B887F)
        ..strokeWidth = e
        ..isAntiAlias = false,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(ListPiece old) => old.first != first || old.last != last;
}

/// The same edges around Material's own buttons and dialogs.
class EdgeBorder extends OutlinedBorder {
  final Edge edge;

  /// With a grey frame, as thick as that of the main window.
  final bool window;
  const EdgeBorder(this.edge, {this.window = false});

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect);
  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect.deflate(2));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (window) {
      canvas.drawRect(
        rect.deflate(4),
        Paint()
          ..color = Edge.grey
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8,
      );
      const Edge(
        Color(0xFFF2F0EA),
        Edge.shade,
        sunken: true,
      ).paint(canvas, rect.deflate(6));
    }
    Edge(edge.light, edge.dark, sunken: edge.sunken).paint(canvas, rect);
  }

  @override
  EdgeBorder copyWith({BorderSide? side}) => this;
  @override
  EdgeBorder scale(double t) => this;

  @override
  bool operator ==(Object other) =>
      other is EdgeBorder && other.edge == edge && other.window == window;
  @override
  int get hashCode => Object.hash(edge, window);
}

void paintPixelIcon(Canvas c, Cute icon, Color ink, bool filled) => PixelGrid(c)
    .art(
      filled ? _full[icon] ?? _icons[icon]! : _icons[icon]!,
      24,
      (s) => s == '#' ? ink : null,
    );

const _full = {
  Cute.nudge: [
    '............',
    '............',
    '..###..###..',
    '.##########.',
    '.##########.',
    '.##########.',
    '.##########.',
    '..########..',
    '...######...',
    '....####....',
    '.....##.....',
    '............',
  ],
  Cute.pin: [
    '............',
    '...######...',
    '....####....',
    '....####....',
    '....####....',
    '...######...',
    '..########..',
    '.....##.....',
    '.....##.....',
    '.....##.....',
    '......#.....',
    '............',
  ],
};

// Every icon on 12 by 12 squares.
const _icons = {
  Cute.chats: [
    '............',
    '.##########.',
    '#..........#',
    '#.##.##.##.#',
    '#.##.##.##.#',
    '#..........#',
    '#..........#',
    '.###.######.',
    '...#.#......',
    '...##.......',
    '...#........',
    '............',
  ],
  Cute.profile: [
    '............',
    '....####....',
    '...#....#...',
    '...#....#...',
    '...#....#...',
    '....####....',
    '............',
    '..########..',
    '.#........#.',
    '.#........#.',
    '.##########.',
    '............',
  ],
  Cute.search: [
    '............',
    '...####.....',
    '..#....#....',
    '.#......#...',
    '.#......#...',
    '.#......#...',
    '..#....#....',
    '...#####....',
    '.......##...',
    '........##..',
    '.........##.',
    '............',
  ],
  Cute.add: [
    '............',
    '.....##.....',
    '.....##.....',
    '.....##.....',
    '.....##.....',
    '.##########.',
    '.##########.',
    '.....##.....',
    '.....##.....',
    '.....##.....',
    '.....##.....',
    '............',
  ],
  Cute.back: [
    '............',
    '.....##.....',
    '....##......',
    '...##.......',
    '..##........',
    '.##########.',
    '.##########.',
    '..##........',
    '...##.......',
    '....##......',
    '.....##.....',
    '............',
  ],
  Cute.forward: [
    '............',
    '....#.......',
    '....##......',
    '....###.....',
    '....####....',
    '....#####...',
    '....#####...',
    '....####....',
    '....###.....',
    '....##......',
    '....#.......',
    '............',
  ],
  Cute.close: [
    '............',
    '............',
    '..##....##..',
    '...##..##...',
    '....####....',
    '.....##.....',
    '.....##.....',
    '....####....',
    '...##..##...',
    '..##....##..',
    '............',
    '............',
  ],
  Cute.check: [
    '............',
    '............',
    '..........#.',
    '.........##.',
    '........##..',
    '.#.....##...',
    '.##...##....',
    '..##.##.....',
    '...###......',
    '....#.......',
    '............',
    '............',
  ],
  Cute.seen: [
    '............',
    '............',
    '............',
    '......#....#',
    '.....#....#.',
    '#...#....#..',
    '.#.#..#.#...',
    '..#....#....',
    '............',
    '............',
    '............',
    '............',
  ],
  Cute.waiting: [
    '............',
    '..########..',
    '...#....#...',
    '...#....#...',
    '...######...',
    '....####....',
    '.....##.....',
    '....#..#....',
    '...#.##.#...',
    '...######...',
    '..########..',
    '............',
  ],
  Cute.send: [
    '............',
    '.##.........',
    '.####.......',
    '..#####.....',
    '..#######...',
    '...########.',
    '...########.',
    '..#######...',
    '..#####.....',
    '.####.......',
    '.##.........',
    '............',
  ],
  Cute.sticker: [
    '............',
    '.##########.',
    '.#........#.',
    '.#.##..##.#.',
    '.#.##..##.#.',
    '.#........#.',
    '.#.#..#...#.',
    '.#..##..###.',
    '.#......#.#.',
    '.#......##..',
    '.########...',
    '............',
  ],
  Cute.gif: [
    '............',
    '............',
    '############',
    '#..........#',
    '#.##.#.###.#',
    '#.#..#.#...#',
    '#.##.#.##..#',
    '#.##.#.#...#',
    '#..........#',
    '############',
    '............',
    '............',
  ],
  Cute.keyboard: [
    '............',
    '............',
    '############',
    '#..........#',
    '#.#.#.#.#..#',
    '#..#.#.#.#.#',
    '#..........#',
    '#..######..#',
    '#..........#',
    '############',
    '............',
    '............',
  ],
  Cute.palette: [
    '............',
    '...######...',
    '..#......#..',
    '.#.##.##..#.',
    '.#.##.##..#.',
    '.#........#.',
    '.#.##...##..',
    '.#.##..#....',
    '.#......#...',
    '..#.....#...',
    '...#####....',
    '............',
  ],
  Cute.nudge: [
    '............',
    '............',
    '..###..###..',
    '.#...##...#.',
    '.#........#.',
    '.#........#.',
    '.#........#.',
    '..#......#..',
    '...#....#...',
    '....#..#....',
    '.....##.....',
    '............',
  ],
  Cute.bell: [
    '............',
    '.....##.....',
    '....####....',
    '...#....#...',
    '...#....#...',
    '...#....#...',
    '...#....#...',
    '..#......#..',
    '.##########.',
    '............',
    '.....##.....',
    '............',
  ],
  Cute.pin: [
    '............',
    '...######...',
    '....#..#....',
    '....#..#....',
    '....#..#....',
    '...#....#...',
    '..########..',
    '.....##.....',
    '.....##.....',
    '.....##.....',
    '......#.....',
    '............',
  ],
  Cute.lock: [
    '............',
    '....####....',
    '...#....#...',
    '...#....#...',
    '...#....#...',
    '.##########.',
    '.#........#.',
    '.#...##...#.',
    '.#...##...#.',
    '.#........#.',
    '.##########.',
    '............',
  ],
  Cute.unlock: [
    '....####....',
    '...#....#...',
    '...#....#...',
    '...#........',
    '...#........',
    '.##########.',
    '.#........#.',
    '.#...##...#.',
    '.#...##...#.',
    '.#........#.',
    '.##########.',
    '............',
  ],
  Cute.trash: [
    '............',
    '....####....',
    '.##########.',
    '............',
    '..########..',
    '..#.#..#.#..',
    '..#.#..#.#..',
    '..#.#..#.#..',
    '..#.#..#.#..',
    '..#......#..',
    '..########..',
    '............',
  ],
  Cute.copy: [
    '............',
    '.#######....',
    '.#.....#....',
    '.#.########.',
    '.#.#......#.',
    '.#.#......#.',
    '.#.#......#.',
    '.###......#.',
    '...#......#.',
    '...#......#.',
    '...########.',
    '............',
  ],
  Cute.edit: [
    '............',
    '........##..',
    '.......#..#.',
    '......#.#.#.',
    '.....#...#..',
    '....#...#...',
    '...#...#....',
    '..#...#.....',
    '.##..#......',
    '.####.......',
    '.##.........',
    '............',
  ],
  Cute.sound: [
    '............',
    '.....#...#..',
    '....##....#.',
    '.####..#..#.',
    '.#..#...#..#',
    '.#..#...#..#',
    '.#..#...#..#',
    '.#..#...#..#',
    '.####..#..#.',
    '....##....#.',
    '.....#...#..',
    '............',
  ],
  Cute.shop: [
    '............',
    '....####....',
    '...#....#...',
    '...#....#...',
    '.##########.',
    '.#.#....#.#.',
    '.#........#.',
    '.#........#.',
    '.#........#.',
    '.#........#.',
    '.##########.',
    '............',
  ],
  Cute.camera: [
    '............',
    '....####....',
    '...#....#...',
    '############',
    '#..........#',
    '#...####...#',
    '#..#....#..#',
    '#..#....#..#',
    '#...####...#',
    '#..........#',
    '############',
    '............',
  ],
  Cute.share: [
    '............',
    '........##..',
    '.......####.',
    '......#.##..',
    '.##..#......',
    '.####.......',
    '.####.......',
    '.##..#......',
    '......#.##..',
    '.......####.',
    '........##..',
    '............',
  ],
};

const personAdd = [
  '............',
  '...###......',
  '..#####...#.',
  '..#####..###',
  '..#####...#.',
  '...###......',
  '............',
  '.#######....',
  '#########...',
  '#########...',
  '#########...',
  '............',
];
const arrowDown = [
  '............',
  '............',
  '............',
  '............',
  '.##########.',
  '..########..',
  '...######...',
  '....####....',
  '.....##.....',
  '............',
  '............',
  '............',
];
const pixelHeart = [
  '............',
  '.oooo..oood.',
  'owwooooooood',
  'owoooooooood',
  'oooooooooood',
  '.oooooooood.',
  '..oooooood..',
  '...oooood...',
  '....oood....',
  '.....od.....',
  '............',
  '............',
];

/// A picture out of letters: # is [color], the others are in [more].
class PixelArt extends StatelessWidget {
  final List<String> rows;
  final double size;
  final Color color;
  final Map<String, Color> more;
  const PixelArt(
    this.rows, {
    super.key,
    required this.size,
    required this.color,
    this.more = const {},
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _ArtPainter(rows, color, more),
  );
}

class _ArtPainter extends CustomPainter {
  final List<String> rows;
  final Color color;
  final Map<String, Color> more;
  const _ArtPainter(this.rows, this.color, this.more);

  @override
  void paint(Canvas canvas, Size size) =>
      PixelGrid(canvas)
          .art(rows, size.width, (s) => s == '#' ? color : more[s]);

  @override
  bool shouldRepaint(_ArtPainter old) =>
      old.rows != rows || old.color != color || old.more != more;
}
