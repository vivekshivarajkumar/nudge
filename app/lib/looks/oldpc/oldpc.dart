import 'package:flutter/material.dart';

import '../../chats/chat_themes.dart';
import '../../core/theme.dart';
import '../../widgets/cute_icons.dart';
import '../look_kit.dart';
import 'cover.dart';
import 'hearts.dart';
import 'wallpaper.dart';
import 'pixels.dart';

const _red = Color(0xFFD0230F);
const _pixel = 'Pixelify Sans', _mono = 'VT323';

/// An old computer: grey windows on a teal desktop, and everything in squares.
class OldPcKit extends LookKit {
  const OldPcKit({this.flipped = false});

  @override
  String get family => 'oldpc';
  @override
  final bool flipped;
  @override
  String get name => flipped ? 'Retro dark' : 'Retro';
  @override
  LookGroup get group => LookGroup.retro;
  @override
  List<Look> get colours => const [];
  Pc get _pc => flipped ? Pc.night : Pc.day;
  @override
  Skin skin(Look colour) => flipped ? _night : _day;
  static final _day = _skin(Pc.day, const OldPcKit());
  static final _night = _skin(Pc.night, const OldPcKit(flipped: true));
  static Skin _skin(Pc c, OldPcKit kit) => Skin(
    c.grey,
    c.well.fill!,
    c.ink,
    c.muted,
    c.accent,
    strong: c.title,
    backdrop: [c.desktop, c.desktop],
    kit: kit,
  );
  @override
  Color get room => _pc.room;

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
      ? EdgeBorder(_pc.well)
      // Only dialogs are this round in Bubble.
      : EdgeBorder(_pc.up, window: usual == 28 ? _pc : null);

  /// Raised, and pressed in while a finger is on it.
  ButtonStyle _raised({double? size, TextStyle? text}) => ButtonStyle(
    fixedSize: size == null ? null : WidgetStatePropertyAll(Size.square(size)),
    backgroundColor: WidgetStatePropertyAll(_pc.grey),
    foregroundColor: WidgetStateProperty.resolveWith(
      (on) => on.contains(WidgetState.disabled) ? _pc.shade : _pc.ink,
    ),
    textStyle: text == null ? null : WidgetStatePropertyAll(text),
    overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    splashFactory: NoSplash.splashFactory,
    elevation: const WidgetStatePropertyAll(0),
    shape: WidgetStateProperty.resolveWith(
      (on) => EdgeBorder(on.contains(WidgetState.pressed) ? _pc.down : _pc.up),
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
  Color headerInk(Skin s) => _pc.ink;
  @override
  ButtonStyle sideButton(Skin s) => _raised(size: 44);

  @override
  Widget page(
    BuildContext context, {
    required LookPlace place,
    required bool busy,
    required Widget child,
  }) => ColoredBox(color: _pc.desktop, child: child);

  @override
  Widget mark(BuildContext context, MarkMood mood, double size) =>
      CustomPaint(size: Size.square(size), painter: _Computer(mood, _pc));

  @override
  Widget wordmark(BuildContext context, double width) => Text(
    Brand.name,
    textScaler: TextScaler.noScaling,
    style: _title(width * 31 / 92, Colors.white),
  );

  /// A window: a title bar, and the grey below it.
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
      _pc.up,
      padding: const EdgeInsets.all(4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flat(
            _pc.title,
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
                  ExcludeSemantics(
                    child: EdgeBox(
                      _pc.up,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 3,
                      ),
                      child: PixelArt(arrowDown, size: 16, color: _pc.ink),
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

  /// The chats are pieces of one list, sunk into the window.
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
            painter: ListPiece(_pc, first: index == 0, last: last),
            child: Material(type: MaterialType.transparency, child: child),
          ),
        );

  static const _tiles = [
    Color(0xFFC93A18),
    Color(0xFF0A2A9C),
    Color(0xFF0B7D78),
    Color(0xFF8A1F6E),
    Color(0xFF2F6B1E),
    Color(0xFF6B4A12),
  ];

  @override
  Widget picture(BuildContext context, Person person, double size) =>
      SizedBox.square(
        dimension: size,
        child: EdgeBox(
          _pc.well,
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
  Widget inviteMark(BuildContext context, double size, {Widget? icon}) =>
      SizedBox.square(
        dimension: size,
        child: EdgeBox(
          _pc.up,
          child: Center(
            child: icon ?? PixelArt(personAdd, size: 24, color: _pc.accent),
          ),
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
  bool get darkCover => true;
  @override
  Widget cover(BuildContext context, String seed) =>
      CustomPaint(painter: PixelCover(seed, _pc.dusk));

  @override
  Widget tabBar(
    BuildContext context, {
    required List<HomeTab> tabs,
    required int on,
    required ValueChanged<int> onTap,
  }) => EdgeBox(
    _pc.up,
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
    final ink = on ? _pc.accent : _pc.ink;
    return SizedBox(
      height: 56,
      child: EdgeBox(
        on ? _pc.down : _pc.up,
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
      ColoredBox(color: _pc.grey, child: child);

  @override
  Widget chatHeader(BuildContext context, Widget child) => Flat(
    _pc.title,
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
        child: child,
      ),
    ),
  );

  @override
  ChatSections get chatSections => (
    simple: 'Desktop',
    everyday: 'Programs',
    outdoors: 'Screensavers',
    festivals: 'Arcade',
    hearts: 'Extra lives',
  );
  @override
  ChatTheme wallpaper(int index, Skin app) => desktopWallpaper(index, app);

  @override
  Widget bubble(
    BuildContext context, {
    required bool mine,
    required Widget child,
  }) => EdgeBox(
    mine ? _pc.own : _pc.well,
    padding: const EdgeInsets.fromLTRB(15, 10, 15, 10),
    child: child,
  );

  @override
  Widget reaction(BuildContext context, Widget child) => EdgeBox(
    _pc.up,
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
    more: mine ? _pc.mine : _pc.theirs,
  );

  @override
  void heart(Canvas c, Offset at, double r, Color color) =>
      pixelHeartAt(c, at, r, color);
  @override
  void burst(Canvas c, Size size, double t) => pixelBurst(c, size, t, _pc);
  @override
  void shower(Canvas c, Size size, double t) => pixelShower(c, size, t, _pc);
  @override
  Widget typing(BuildContext context, Animation<double> clock) =>
      CustomPaint(size: const Size(34, 14), painter: LoadingBar(clock, _pc));
  @override
  Widget toggle(BuildContext context, {required bool on}) =>
      PixelToggle(on, _pc);

  @override
  ButtonStyle stickerButton(Skin s) => _raised(size: 54);
  @override
  Color stickerInk(Skin s) => _pc.ink;

  @override
  Widget field(BuildContext context, Widget child) => EdgeBox(
    _pc.well,
    padding: const EdgeInsets.fromLTRB(16, 3, 4, 3),
    child: child,
  );
}

/// A little computer. Its screen says how it feels.
class _Computer extends CustomPainter {
  final MarkMood mood;
  final Pc pc;
  const _Computer(this.mood, this.pc);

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
        : pc.screen;
    final face = mood.waiting
        ? _news
        : mood.open > .5
        ? _asked
        : mood.happy
        ? _happy
        : _calm;
    final colors = {
      ...pc.computer,
      'S': screen,
      'L': mood.waiting || mood.happy ? _red : const Color(0xFF2F8F2A),
      '#': mood.waiting ? Colors.white : pc.face,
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
      old.pc != pc ||
      old.mood.waiting != mood.waiting ||
      old.mood.step != mood.step ||
      old.mood.happy != mood.happy ||
      old.mood.open > .5 != mood.open > .5;
}
