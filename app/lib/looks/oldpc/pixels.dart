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

/// Every colour of the look: as it is by day, and at night.
class Pc {
  /// Windows, their dark side, and the dots between chats.
  final Color grey, shade, dots;
  final Color ink, muted, accent;

  /// Title bars and what you send, always under white.
  final Color title;
  final Color desktop, room;

  /// Raised, pressed in, sunken for text, your own messages, a switch that is
  /// on, and the frame inside a dialog.
  final Edge up, down, well, own, lit, frame;

  /// Hearts by letter: yours, theirs, and one that lights up.
  final Map<String, Color> mine, theirs, flash;

  /// The little computer by letter, and its screen.
  final Map<String, Color> computer;
  final Color screen, face;

  /// How far the pictures of friends' pages go towards the night.
  final double dusk;
  const Pc._({
    required this.grey,
    required this.shade,
    required this.dots,
    required this.ink,
    required this.muted,
    required this.accent,
    required this.title,
    required this.desktop,
    required this.room,
    required this.up,
    required this.down,
    required this.well,
    required this.own,
    required this.lit,
    required this.frame,
    required this.mine,
    required this.theirs,
    required this.flash,
    required this.computer,
    required this.screen,
    required this.face,
    required this.dusk,
  });

  /// What a switch slides in. It can be seen on a card too.
  Edge get groove => Edge(lit.light, down.dark, fill: down.fill, sunken: true);

  static const day = Pc._(
    grey: Color(0xFFC9C6BD),
    shade: Color(0xFF55534C),
    dots: Color(0xFF8B887F),
    ink: Color(0xFF111111),
    muted: Color(0xFF3F3F3F),
    accent: Color(0xFF0A2A9C),
    title: Color(0xFF0A2A9C),
    desktop: Color(0xFF0B7D78),
    room: Color(0xFF064A47),
    up: Edge(Colors.white, Color(0xFF55534C), fill: Color(0xFFC9C6BD)),
    down: Edge(
      Colors.white,
      Color(0xFF55534C),
      fill: Color(0xFFE4E2DB),
      sunken: true,
    ),
    well: Edge(
      Color(0xFFF2F0EA),
      Color(0xFF55534C),
      fill: Colors.white,
      sunken: true,
    ),
    own: Edge(Color(0xFF5A78E0), Color(0xFF04113F), fill: Color(0xFF0A2A9C)),
    lit: Edge(
      Color(0xFFC9C6BD),
      Color(0xFF04113F),
      fill: Color(0xFF0A2A9C),
      sunken: true,
    ),
    frame: Edge(Color(0xFFF2F0EA), Color(0xFF55534C), sunken: true),
    mine: {
      'k': Color(0xFF111111),
      'o': Color(0xFF2448C8),
      'd': Color(0xFF04113F),
      'w': Colors.white,
    },
    theirs: {
      'k': Color(0xFF111111),
      'o': Color(0xFFD0230F),
      'd': Color(0xFF7A1208),
      'w': Colors.white,
    },
    flash: {
      'k': Color(0xFFD0230F),
      'o': Colors.white,
      'd': Color(0xFFF7B9B0),
      'w': Colors.white,
    },
    computer: {
      // Not quite white, for it also stands on white cards.
      'W': Color(0xFFECEAE3),
      'G': Color(0xFFC9C6BD),
      'D': Color(0xFF55534C),
      'M': Color(0xFF8B887F),
    },
    screen: Color(0xFF0A2A9C),
    face: Colors.white,
    dusk: 0,
  );

  /// The desktop is as blue as the title bars were, and they are teal.
  static const night = Pc._(
    grey: Color(0xFF3A3934),
    shade: Color(0xFF8B887F),
    dots: Color(0xFF7D7A71),
    ink: Color(0xFFF2F0EA),
    muted: Color(0xFFC4C1B7),
    accent: Color(0xFF52DDD2),
    title: Color(0xFF0B7570),
    desktop: Color(0xFF0A1238),
    room: Color(0xFF050920),
    up: Edge(Color(0xFF85827A), Color(0xFF0B0B0A), fill: Color(0xFF3A3934)),
    down: Edge(
      Color(0xFF85827A),
      Color(0xFF0B0B0A),
      fill: Color(0xFF24231F),
      sunken: true,
    ),
    well: Edge(
      Color(0xFF6A685F),
      Color(0xFF050505),
      fill: Color(0xFF161512),
      sunken: true,
    ),
    own: Edge(Color(0xFF3FB8AF), Color(0xFF032E2C), fill: Color(0xFF0B7570)),
    lit: Edge(
      Color(0xFF85827A),
      Color(0xFF032E2C),
      fill: Color(0xFF0B7570),
      sunken: true,
    ),
    frame: Edge(Color(0xFF6A685F), Color(0xFF0B0B0A), sunken: true),
    mine: {
      'k': Color(0xFFF2F0EA),
      'o': Color(0xFF17A59C),
      'd': Color(0xFF075E59),
      'w': Colors.white,
    },
    theirs: {
      'k': Color(0xFFF2F0EA),
      'o': Color(0xFFE5341F),
      'd': Color(0xFF8E1A0D),
      'w': Colors.white,
    },
    flash: {
      'k': Color(0xFFE5341F),
      'o': Colors.white,
      'd': Color(0xFFF7B9B0),
      'w': Colors.white,
    },
    computer: {
      'W': Color(0xFFA5A298),
      'G': Color(0xFF5E5C54),
      'D': Color(0xFF24231F),
      'M': Color(0xFF45433D),
    },
    screen: Color(0xFF04100F),
    face: Color(0xFF52DDD2),
    dusk: .45,
  );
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

/// One row of a sunken list, with dots under it.
class ListPiece extends CustomPainter {
  final Pc pc;
  final bool first, last;
  const ListPiece(this.pc, {required this.first, required this.last});

  @override
  void paint(Canvas canvas, Size size) {
    pc.well.paint(canvas, Offset.zero & size, top: first, bottom: last);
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
        ..color = pc.dots
        ..strokeWidth = e
        ..isAntiAlias = false,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(ListPiece old) =>
      old.pc != pc || old.first != first || old.last != last;
}

/// The same edges around Material's own buttons and dialogs.
class EdgeBorder extends OutlinedBorder {
  final Edge edge;

  /// With a grey frame, as thick as that of the main window.
  final Pc? window;
  const EdgeBorder(this.edge, {this.window});

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect);
  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) =>
      Path()..addRect(rect.deflate(2));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (window case final pc?) {
      canvas.drawRect(
        rect.deflate(4),
        Paint()
          ..color = pc.grey
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8,
      );
      pc.frame.paint(canvas, rect.deflate(6));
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
  Cute.group: [
    '.........#..',
    '..###....#..',
    '.#...#.#####',
    '.#...#...#..',
    '.#...#...#..',
    '..###.......',
    '........##..',
    '.#####....#.',
    '#.....#...#.',
    '#.....#...#.',
    '#######.###.',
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
  Cute.shield: [
    '.....##.....',
    '.####..####.',
    '.#........#.',
    '.#......#.#.',
    '.#.....##.#.',
    '.#.#..##..#.',
    '.#.####...#.',
    '..#.##...#..',
    '..#......#..',
    '...#....#...',
    '....#..#....',
    '.....##.....',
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
