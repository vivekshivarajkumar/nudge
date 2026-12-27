import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../widgets/cute_icons.dart';
import '../look_kit.dart';
import 'cover.dart';
import 'pixels.dart';

const _blue = Color(0xFF0A2A9C), _teal = Color(0xFF0B7D78);
const _ink = Color(0xFF111111), _red = Color(0xFFD0230F);
const _pixel = 'Pixelify Sans', _mono = 'VT323';

/// An old computer: grey windows on a teal desktop, and everything in squares.
class OldPcKit extends LookKit {
  const OldPcKit();

  @override
  String get id => 'oldpc';
  @override
  String get name => 'Old PC';
  @override
  LookGroup get group => LookGroup.hackers;
  @override
  List<Look> get colours => const [];
  @override
  Skin skin(Look colour) => const Skin(
    Edge.grey,
    Colors.white,
    _ink,
    Color(0xFF3F3F3F),
    _blue,
    strong: _blue,
    backdrop: [_teal, _teal],
    kit: OldPcKit(),
  );
  @override
  Color get room => const Color(0xFF064A47);

  @override
  String? get font => _mono;
  @override
  TextStyle get nameStyle => _title(25);

  /// Heavier than this, a C closes up and reads as an O.
  static TextStyle _title(double size, [Color? color]) => TextStyle(
    fontFamily: _pixel,
    color: color,
    fontSize: size,
    fontWeight: FontWeight.w400,
    fontVariations: const [FontVariation('wght', 400)],
  );

  /// VT323 is drawn small. Our copy of the file is a quarter larger (800 units
  /// to the em, not 1000), so that sizes the app sets itself can be read.
  static TextStyle _plain(double size, Color color) => TextStyle(
    fontFamily: _mono,
    color: color,
    fontSize: size * .8,
    height: 1.44,
    fontWeight: FontWeight.w400,
  );
  @override
  TextStyle heading(Skin s, double size) => _title(size, s.onBackdrop);
  @override
  TextStyle rowTitle(Skin s) => _title(18, s.ink);
  @override
  TextStyle rowNote(Skin s) => _plain(19, s.muted);
  @override
  TextStyle rowTime(Skin s) => _plain(18, s.muted);
  @override
  TextStyle message(Skin s, {required bool mine}) =>
      _plain(21, mine ? s.onStrong : s.ink);
  @override
  String rowName(String name) => name;

  @override
  void icon(Canvas c, Cute icon, Color ink, Color accent, bool filled) =>
      paintPixelIcon(c, icon, ink, filled);
  @override
  double corner(double usual) => 0;
  @override
  OutlinedBorder edge(Skin s, double usual, {required bool raised}) => !raised
      ? const EdgeBorder(Edge.well)
      // Only dialogs are this round in Bubble.
      : EdgeBorder(Edge.up, window: usual == 28);

  /// Raised, and pressed in while a finger is on it.
  static ButtonStyle _raised({
    Color ink = _ink,
    double? size,
    TextStyle? text,
  }) => ButtonStyle(
    fixedSize: size == null ? null : WidgetStatePropertyAll(Size.square(size)),
    backgroundColor: const WidgetStatePropertyAll(Edge.grey),
    foregroundColor: WidgetStateProperty.resolveWith(
      (on) => on.contains(WidgetState.disabled) ? Edge.shade : ink,
    ),
    textStyle: text == null ? null : WidgetStatePropertyAll(text),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    splashFactory: NoSplash.splashFactory,
    elevation: const WidgetStatePropertyAll(0),
    shape: WidgetStateProperty.resolveWith(
      (on) =>
          EdgeBorder(on.contains(WidgetState.pressed) ? Edge.down : Edge.up),
    ),
    backgroundBuilder: (_, on, child) => Transform.translate(
      offset: on.contains(WidgetState.pressed)
          ? const Offset(1, 1)
          : Offset.zero,
      child: child,
    ),
  );
  @override
  ButtonStyle? button(Skin s) => _raised(text: _title(16));
  @override
  ButtonStyle headerButton(Skin s) => _raised(size: 44);
  @override
  Color headerInk(Skin s) => _ink;
  @override
  ButtonStyle sideButton(Skin s) => _raised(size: 44);

  @override
  Widget page(
    BuildContext context, {
    required LookPlace place,
    required bool busy,
    required Widget child,
  }) => ColoredBox(color: _teal, child: child);

  @override
  Widget mark(BuildContext context, MarkMood mood, double size) =>
      CustomPaint(size: Size.square(size), painter: _Computer(mood));

  @override
  Widget wordmark(BuildContext context, double width) => Text(
    Brand.name,
    textScaler: TextScaler.noScaling,
    style: _title(width * 31 / 92, Colors.white),
  );

  /// A window: a blue title bar, and the grey below it.
  @override
  Widget sheet(
    BuildContext context, {
    required String title,
    required Widget child,
  }) => Padding(
    // Small phones need the room for the names of packs.
    padding: MediaQuery.sizeOf(context).width < 360
        ? const EdgeInsets.fromLTRB(2, 0, 2, 8)
        : const EdgeInsets.fromLTRB(8, 0, 8, 8),
    child: EdgeBox(
      Edge.up,
      padding: const EdgeInsets.all(4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flat(
            _blue,
            child: Container(
              constraints: const BoxConstraints(minHeight: 32),
              padding: const EdgeInsets.only(left: 10, right: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: _title(17, Colors.white),
                    ),
                  ),
                  // Part of the drawing: every window has one.
                  const ExcludeSemantics(
                    child: EdgeBox(
                      Edge.up,
                      padding: EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                      child: PixelArt(arrowDown, size: 16, color: _ink),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Material(
              type: MaterialType.transparency,
              clipBehavior: Clip.hardEdge,
              child: child,
            ),
          ),
        ],
      ),
    ),
  );

  /// The chats are pieces of one white list, sunk into the window.
  @override
  Widget row(
    BuildContext context, {
    required int index,
    required bool last,
    required Widget child,
  }) => index < 0
      ? child
      : Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: CustomPaint(
            painter: ListPiece(first: index == 0, last: last),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        );

  static const _tiles = [
    Color(0xFFC93A18),
    _blue,
    _teal,
    Color(0xFF8A1F6E),
    Color(0xFF2F6B1E),
    Color(0xFF6B4A12),
  ];

  @override
  Widget picture(BuildContext context, Person person, double size) =>
      SizedBox.square(
        dimension: size,
        child: EdgeBox(
          Edge.well,
          padding: const EdgeInsets.all(4),
          child:
              person.picture(size - 8) ??
              Flat(
                _tiles[person.tint % _tiles.length],
                child: Center(
                  child: Text(
                    person.initial,
                    textScaler: TextScaler.noScaling,
                    style: _title(size * .56, Colors.white).copyWith(height: 1),
                  ),
                ),
              ),
        ),
      );

  @override
  Widget inviteMark(BuildContext context, double size) => SizedBox.square(
    dimension: size,
    child: const EdgeBox(
      Edge.up,
      child: Center(child: PixelArt(personAdd, size: 24, color: _blue)),
    ),
  );

  @override
  Widget badge(BuildContext context, int count) => _count(count, 24, 20);
  static Widget _count(int count, double height, double text) => Flat(
    _red,
    child: Container(
      constraints: BoxConstraints(minWidth: height),
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      child: Center(
        widthFactor: 1,
        child: Text(
          count > 99 ? '99+' : '$count',
          textScaler: TextScaler.noScaling,
          style: _plain(text, Colors.white).copyWith(height: 1),
        ),
      ),
    ),
  );

  @override
  Widget cover(BuildContext context, String seed) =>
      CustomPaint(painter: PixelCover(seed));

  @override
  Widget tabBar(
    BuildContext context, {
    required List<HomeTab> tabs,
    required int on,
    required ValueChanged<int> onTap,
  }) => EdgeBox(
    Edge.up,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(5, 8, 5, 6),
        child: Row(
          children: [
            for (final (i, tab) in tabs.indexed)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: TabTap(
                    tab: tab,
                    on: i == on,
                    onTap: () => onTap(i),
                    child: _tab(tab, i == on),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _tab(HomeTab tab, bool on) {
    final ink = on ? _blue : _ink;
    return SizedBox(
      height: 56,
      child: EdgeBox(
        on ? Edge.down : Edge.up,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                children: [
                  CuteIcon(tab.icon, size: 22, color: ink),
                  const SizedBox(width: 7),
                  Text(tab.label, style: _plain(20, ink)),
                ],
              ),
            ),
            if (tab.badge > 0)
              Positioned(top: -3, right: -5, child: _count(tab.badge, 17, 16)),
          ],
        ),
      ),
    );
  }

  @override
  Widget chatPage(BuildContext context, Widget child) =>
      ColoredBox(color: Edge.grey, child: child);

  @override
  Widget chatHeader(BuildContext context, Widget child) => Flat(
    _blue,
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
        child: child,
      ),
    ),
  );

  @override
  Widget chatWall(
    BuildContext context, {
    required List<Color> wall,
    required CustomPainter? art,
    required Widget child,
  }) => child;

  @override
  Widget bubble(
    BuildContext context, {
    required bool mine,
    required Widget child,
  }) => EdgeBox(
    mine ? Edge.blue : Edge.well,
    padding: const EdgeInsets.fromLTRB(15, 10, 15, 10),
    child: child,
  );

  @override
  Widget reaction(BuildContext context, Widget child) => EdgeBox(
    Edge.up,
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    child: child,
  );

  @override
  Widget nudge(
    BuildContext context, {
    required bool mine,
    required double size,
  }) => PixelArt(
    pixelHeart,
    size: size,
    color: Colors.white,
    more: mine ? _mineHeart : _theirHeart,
  );
  static const _mineHeart = {
    'o': Color(0xFF2448C8),
    'd': Color(0xFF04113F),
    'w': Colors.white,
  };
  static const _theirHeart = {
    'o': _red,
    'd': Color(0xFF7A1208),
    'w': Colors.white,
  };

  @override
  ButtonStyle stickerButton(Skin s) => _raised(size: 54);
  @override
  Color stickerInk(Skin s) => _ink;

  @override
  Widget field(BuildContext context, Widget child) => EdgeBox(
    Edge.well,
    padding: const EdgeInsets.fromLTRB(16, 3, 4, 3),
    child: child,
  );
}

/// A little computer. Its screen says how it feels.
class _Computer extends CustomPainter {
  final MarkMood mood;
  const _Computer(this.mood);

  static const _case = [
    '......................',
    '..WWWWWWWWWWWWWWWWWD..',
    '..WGGGGGGGGGGGGGGGGD..',
    '..WGSSSSSSSSSSSSSSGD..',
    '..WGSSSSSSSSSSSSSSGD..',
    '..WGSSSSSSSSSSSSSSGD..',
    '..WGSSSSSSSSSSSSSSGD..',
    '..WGSSSSSSSSSSSSSSGD..',
    '..WGSSSSSSSSSSSSSSGD..',
    '..WGSSSSSSSSSSSSSSGD..',
    '..WGSSSSSSSSSSSSSSGD..',
    '..WGSSSSSSSSSSSSSSGD..',
    '..WGGGGGGGGGGGGGLLGD..',
    '..WDDDDDDDDDDDDDDDDD..',
    '........MMMMMM........',
    '........MMMMMM........',
    '....WWWWWWWWWWWWWD....',
    '....WGGGGGGGGGGGGD....',
    '....DDDDDDDDDDDDDD....',
    '......................',
    '......................',
    '......................',
  ];
  static const _calm = [
    '...##....##...',
    '...##....##...',
    '..............',
    '...#......#...',
    '...##....##...',
    '....######....',
  ];
  static const _happy = [
    '...##....##...',
    '..#..#..#..#..',
    '..............',
    '...########...',
    '....######....',
    '.....####.....',
  ];
  // What is drawn on the page is a secret, as a password is.
  static const _asked = [
    '..............',
    '..##..##..##..',
    '..##..##..##..',
    '..............',
    '..##########..',
    '..............',
  ];
  static const _news = [
    '...###..###...',
    '..##########..',
    '..##########..',
    '...########...',
    '.....####.....',
    '......##......',
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final screen = mood.waiting
        ? const [_red, Color(0xFF8A1F6E), Color(0xFFB34700)][mood.step % 3]
        : _blue;
    final face = mood.waiting
        ? _news
        : mood.open > .5
        ? _asked
        : mood.happy
        ? _happy
        : _calm;
    final colors = {
      // Not quite white, for it also stands on white cards.
      'W': const Color(0xFFECEAE3),
      'G': Edge.grey,
      'D': Edge.shade,
      'M': const Color(0xFF8B887F),
      'S': screen,
      'L': mood.waiting || mood.happy ? _red : const Color(0xFF2F8F2A),
      '#': Colors.white,
    };
    PixelGrid(canvas).art(
      [
        for (final (y, row) in _case.indexed)
          y < 4 || y > 9
              ? row
              : row.replaceRange(4, 18, face[y - 4].replaceAll('.', 'S')),
      ],
      size.width,
      (s) => colors[s],
    );
  }

  @override
  bool shouldRepaint(_Computer old) =>
      old.mood.waiting != mood.waiting ||
      old.mood.step != mood.step ||
      old.mood.happy != mood.happy ||
      old.mood.open > .5 != mood.open > .5;
}
