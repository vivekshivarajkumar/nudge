import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../faces/face.dart';
import '../../stickers/sticker_view.dart';
import '../../widgets/cute_icons.dart';
import '../line_icons.dart';
import '../look_kit.dart';
import 'hearts.dart';
import 'tones.dart';

const _square = RoundedRectangleBorder();

/// White paper, black rules and one red, all of it square. Everything on the
/// left starts at 16, also the mark. The opposite is black paper.
class SwissKit extends LookKit {
  const SwissKit({this.flipped = false});

  SwissTones get _tones => flipped ? SwissTones.dark : SwissTones.light;
  BorderSide get _line => BorderSide(color: _tones.ink, width: 1.5);

  @override
  String get family => 'swiss';
  @override
  final bool flipped;
  @override
  String get name => flipped ? 'Swiss dark' : 'Swiss';
  @override
  LookGroup get group => LookGroup.work;
  @override
  List<Look> get colours => const [];
  @override
  Skin skin(Look colour) => flipped ? _dark : _light;

  static final _light = _skin(const SwissKit());
  static final _dark = _skin(const SwissKit(flipped: true));
  static Skin _skin(SwissKit kit) {
    final t = kit._tones;
    return Skin(
      t.paper,
      t.grey,
      t.ink,
      t.muted,
      t.red,
      strong: t.ink,
      onStrong: t.paper,
      seen: t.seen,
      onBackdrop: t.ink,
      backdrop: [t.grey, t.grey],
      kit: kit,
    );
  }

  @override
  Color get room => _tones.room;

  @override
  String get font => 'Archivo';
  @override
  TextStyle get nameStyle => const TextStyle(
    fontFamily: 'Archivo',
    fontSize: 27,
    letterSpacing: -1.2,
    fontWeight: FontWeight.w800,
  );
  @override
  TextStyle heading(Skin s, double size) => TextStyle(
    color: s.onBackdrop,
    fontSize: size,
    letterSpacing: size * -.045,
    fontWeight: FontWeight.w800,
  );
  @override
  TextStyle rowTitle(Skin s) => TextStyle(
    color: s.ink,
    fontSize: 17,
    letterSpacing: -.2,
    fontWeight: FontWeight.w700,
  );
  @override
  TextStyle rowNote(Skin s) => TextStyle(color: s.muted, fontSize: 14.5);
  @override
  TextStyle rowTime(Skin s) => TextStyle(
    color: s.muted,
    fontSize: 13,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
  @override
  TextStyle message(Skin s, {required bool mine}) =>
      TextStyle(color: mine ? s.onStrong : s.ink, fontSize: 16, height: 1.35);
  @override
  String rowName(String name) => name;

  @override
  void icon(Canvas c, Cute icon, Color ink, Color accent, bool filled) =>
      const LineIcons(
        width: 1.7,
        cap: StrokeCap.butt,
        join: StrokeJoin.miter,
      ).paint(c, icon, ink, filled);
  @override
  double corner(double usual) => 0;

  @override
  OutlinedBorder edge(Skin s, double usual, {required bool raised}) =>
      s.pill(usual * 2);
  @override
  ButtonStyle button(Skin s) =>
      FilledButton.styleFrom(shape: _square, side: _line);
  @override
  ButtonStyle headerButton(Skin s) =>
      IconButton.styleFrom(fixedSize: const Size.square(44), shape: _square);
  @override
  Color headerInk(Skin s) => s.onBackdrop;
  @override
  ButtonStyle sideButton(Skin s) => headerButton(s);

  @override
  Widget page(
    BuildContext context, {
    required LookPlace place,
    required bool busy,
    required Widget child,
  }) => ColoredBox(color: _tones.grey, child: child);

  @override
  Widget mark(BuildContext context, MarkMood mood, double size) =>
      CustomPaint(size: Size.square(size), painter: _Mark(mood, _tones));

  @override
  Widget wordmark(BuildContext context, double width) => Text(
    Brand.name,
    textScaler: TextScaler.noScaling,
    style: TextStyle(
      color: _tones.ink,
      fontSize: width * .326,
      height: 1.2,
      letterSpacing: width * -.0152,
      fontWeight: FontWeight.w800,
    ),
  );

  @override
  Widget sheet(
    BuildContext context, {
    required String title,
    required Widget child,
  }) => Material(
    color: context.skin.page,
    shape: Border(top: BorderSide(color: _tones.ink, width: 3)),
    clipBehavior: Clip.hardEdge,
    child: Padding(padding: const EdgeInsets.only(top: 3), child: child),
  );

  @override
  Widget row(
    BuildContext context, {
    required int index,
    required bool last,
    required Widget child,
  }) => index < 0
      ? child
      : DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: _tones.ink)),
          ),
          child: child,
        );

  @override
  Widget picture(BuildContext context, Person person, double size) {
    final own = person.picture(size), t = _tones;
    final (fill, ink) = own != null
        ? (t.paper, t.ink)
        : [
            (t.ink, t.paper),
            (t.paper, t.ink),
            (t.shade, t.ink),
            (SwissTones.block, Colors.white),
          ][person.tint % 4];
    final name = person.name.trim().characters;
    return Container(
      width: size,
      height: size,
      color: fill,
      foregroundDecoration: BoxDecoration(
        border: Border.all(
          color: fill == SwissTones.block ? fill : t.ink,
          width: 1.5,
        ),
      ),
      alignment: own == null ? Alignment.bottomLeft : Alignment.center,
      padding: own == null
          ? EdgeInsets.fromLTRB(size * .1, 0, size * .05, size * .04)
          : null,
      // Stickers come in a circle, which has no place in a square.
      child: own is Face
          ? StickerView(faceBase(person.face), size: size * .84, caption: false)
          : own ??
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.bottomLeft,
                  child: Text(
                    '${person.initial}${name.skip(1).take(1)}'.trimRight(),
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      color: ink,
                      fontSize: size * .46,
                      height: 1.1,
                      letterSpacing: size * -.0185,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
    );
  }

  @override
  Widget inviteMark(BuildContext context, double size, {Widget? icon}) =>
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(border: Border.fromBorderSide(_line)),
        alignment: Alignment.center,
        child:
            icon ??
            CustomPaint(
              size: const Size.square(24),
              painter: _AddPerson(_tones.red),
            ),
      );

  @override
  Widget badge(BuildContext context, int count) => _count(count, 22, 13);

  Widget _count(int count, double size, double letters) => Container(
    constraints: BoxConstraints(minWidth: size, minHeight: size),
    padding: const EdgeInsets.symmetric(horizontal: 4),
    color: SwissTones.block,
    child: Center(
      widthFactor: 1,
      heightFactor: 1,
      child: Text(
        count > 99 ? '99+' : '$count',
        style: TextStyle(
          color: Colors.white,
          fontSize: letters,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );

  @override
  bool get darkCover => true;
  @override
  Widget cover(BuildContext context, String seed) =>
      CustomPaint(painter: _Poster(seed, _tones));

  @override
  Widget tabBar(
    BuildContext context, {
    required List<HomeTab> tabs,
    required int on,
    required ValueChanged<int> onTap,
  }) => DecoratedBox(
    decoration: BoxDecoration(
      color: _tones.paper,
      border: Border(top: BorderSide(color: _tones.ink)),
    ),
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 4),
      child: SizedBox(
        height: 64,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, tab) in tabs.indexed)
              Expanded(
                child: TabTap(
                  tab: tab,
                  on: i == on,
                  onTap: () => onTap(i),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: i == on
                              ? SwissTones.block
                              : Colors.transparent,
                          width: 4,
                        ),
                      ),
                    ),
                    child: _tab(context.skin, tab, i == on),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _tab(Skin skin, HomeTab tab, bool on) {
    final color = on ? skin.ink : skin.muted;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            CuteIcon(tab.icon, size: 23, color: color),
            if (tab.badge > 0)
              Positioned(left: 18, top: -1, child: _count(tab.badge, 16, 11)),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          tab.label,
          maxLines: 1,
          softWrap: false,
          style: TextStyle(
            color: color,
            fontSize: 13,
            fontWeight: on ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ],
    );
  }

  @override
  Widget chatPage(BuildContext context, Widget child) => child;

  @override
  Widget chatHeader(BuildContext context, Widget child) => DecoratedBox(
    decoration: BoxDecoration(
      color: _tones.grey,
      border: Border(bottom: BorderSide(color: _tones.ink, width: 3)),
    ),
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 11),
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
  }) => Container(
    padding: const EdgeInsets.fromLTRB(16, 10, 14, 10),
    color: mine ? _tones.ink : _tones.grey,
    child: child,
  );

  @override
  Widget reaction(BuildContext context, Widget child) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    decoration: BoxDecoration(
      color: _tones.paper,
      border: Border.fromBorderSide(_line),
    ),
    child: child,
  );

  /// A heart on a poster: white on red from you, red on paper to you.
  @override
  Widget nudge(
    BuildContext context, {
    required bool mine,
    required double size,
  }) => CustomPaint(size: Size.square(size), painter: _HeartTile(mine, _tones));

  @override
  void heart(Canvas c, Offset at, double r, Color color) =>
      swissHeart(c, at, r, color);
  @override
  void burst(Canvas c, Size size, double t) => swissBurst(c, size, t, _tones);
  @override
  void shower(Canvas c, Size size, double t) => swissShower(c, size, t, _tones);
  @override
  Widget typing(BuildContext context, Animation<double> clock) =>
      SwissTyping(clock, _tones);
  @override
  Widget toggle(BuildContext context, {required bool on}) =>
      SwissToggle(on, _tones);

  @override
  ButtonStyle stickerButton(Skin s) => IconButton.styleFrom(
    fixedSize: const Size.square(52),
    backgroundColor: SwissTones.block,
    shape: _square,
  );
  @override
  Color stickerInk(Skin s) => Colors.white;

  @override
  Widget field(BuildContext context, Widget child) => Container(
    constraints: const BoxConstraints(minHeight: 52),
    padding: const EdgeInsets.only(left: 16, right: 2),
    decoration: BoxDecoration(
      color: _tones.paper,
      border: Border.fromBorderSide(_line),
    ),
    child: child,
  );
}

/// A red square with an N. Hidden news turns it black, with a red corner. While
/// the lock is open the N lies on its side.
class _Mark extends CustomPainter {
  final MarkMood mood;
  final SwissTones tones;
  const _Mark(this.mood, this.tones);

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 40);
    // Three units of air put the square on the same line as the pictures.
    const box = Rect.fromLTRB(3, 3, 37, 37);
    final paper = mood.waiting && mood.step.isOdd;
    c.drawRect(
      box,
      Paint()
        ..color = !mood.waiting
            ? SwissTones.block
            : paper
            ? tones.paper
            : tones.ink,
    );
    if (paper) {
      c.drawRect(
        box.deflate(1),
        Paint()
          ..color = tones.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
    c.save();
    c.translate(20, 20);
    c.rotate(mood.open * pi / 2);
    c.scale(mood.happy ? 1 : .85);
    c.drawPath(
      Path()..addPolygon(const [
        Offset(-9, 10),
        Offset(-9, -10),
        Offset(-4.5, -10),
        Offset(4.5, 3),
        Offset(4.5, -10),
        Offset(9, -10),
        Offset(9, 10),
        Offset(4.5, 10),
        Offset(-4.5, -3),
        Offset(-4.5, 10),
      ], true),
      Paint()
        ..color = paper
            ? SwissTones.block
            : mood.waiting
            ? tones.paper
            : Colors.white,
    );
    c.restore();
    if (mood.waiting) {
      c.drawRect(
        const Rect.fromLTWH(28, 0, 12, 12),
        Paint()..color = SwissTones.block,
      );
    }
  }

  @override
  bool shouldRepaint(_Mark old) =>
      old.tones != tones ||
      old.mood.waiting != mood.waiting ||
      old.mood.step != mood.step ||
      old.mood.happy != mood.happy ||
      old.mood.open != mood.open;
}

class _AddPerson extends CustomPainter {
  final Color color;
  const _AddPerson(this.color);

  @override
  void paint(Canvas c, Size size) {
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7;
    c.drawCircle(const Offset(9.5, 8), 4, pen);
    c.drawPath(
      Path()
        ..moveTo(2.5, 20.5)
        ..cubicTo(2.5, 16.7, 5.5, 14.8, 9.5, 14.8)
        ..cubicTo(13.5, 14.8, 16.5, 16.7, 16.5, 20.5)
        ..moveTo(19, 7)
        ..lineTo(19, 13)
        ..moveTo(16, 10)
        ..lineTo(22, 10),
      pen,
    );
  }

  @override
  bool shouldRepaint(_AddPerson old) => old.color != color;
}

class _HeartTile extends CustomPainter {
  final bool mine;
  final SwissTones tones;
  const _HeartTile(this.mine, this.tones);

  @override
  void paint(Canvas c, Size size) {
    final box = Offset.zero & size;
    c.drawRect(box, Paint()..color = mine ? SwissTones.block : tones.paper);
    if (!mine) {
      c.drawRect(
        box.deflate(.75),
        Paint()
          ..color = tones.ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }
    c.drawPath(
      lineHeart(box.deflate(size.width * .22)),
      Paint()..color = mine ? Colors.white : SwissTones.block,
    );
  }

  @override
  bool shouldRepaint(_HeartTile old) => old.mine != mine || old.tones != tones;
}

/// Blocks on a grid of six by three. The top stays dark, as the time and the
/// back button on it are white.
class _Poster extends CustomPainter {
  final String seed;
  final SwissTones tones;
  const _Poster(this.seed, this.tones);

  @override
  void paint(Canvas c, Size size) {
    final r = Random(Person('', seed).tint);
    final w = size.width / 6, h = size.height / 3;
    c.drawRect(Offset.zero & size, Paint()..color = tones.ground);
    void block(int x, int y, int wide, int high, Color color) => c.drawRect(
      Rect.fromLTWH(x * w, y * h, wide * w, high * h),
      Paint()
        ..color = color
        ..isAntiAlias = false,
    );
    final red = 2 + r.nextInt(3);
    block(red, 0, 2, 3, tones.stripe);
    block(0, 2, 1 + r.nextInt(red - 1), 1, tones.shade);
    block(red - 1, 2, 1, 1, Colors.white);
    if (red < 4) block(5, 1 + r.nextInt(2), 1, 1, Colors.white);
    // Blocks can have the colour of the page below.
    c.drawRect(
      Rect.fromLTRB(0, size.height - 3, size.width, size.height),
      Paint()..color = tones.ink,
    );
  }

  @override
  bool shouldRepaint(_Poster old) => old.seed != seed || old.tones != tones;
}
