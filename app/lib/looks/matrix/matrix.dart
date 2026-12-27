import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../faces/face.dart';
import '../../stickers/sticker_view.dart';
import '../../widgets/cute_icons.dart';
import '../line_icons.dart';
import '../look_kit.dart';
import 'rain.dart';

const _green = Color(0xFF39FF6E);
const _pale = Color(0xFFE6FFEC);
const _black = Rain.dark;
const _onGreen = Color(0xFF021006);
const _line = BorderSide(color: _green, width: 1.5);
const _square = RoundedRectangleBorder();

/// A terminal: green on black, one width for every letter.
class MatrixKit extends LookKit {
  const MatrixKit();

  @override
  String get id => 'matrix';
  @override
  String get name => 'Matrix';
  @override
  LookGroup get group => LookGroup.hackers;
  @override
  List<Look> get colours => const [];
  @override
  Skin skin(Look colour) => const Skin(
    Color(0xFF030F07),
    Color(0xFF06210F),
    Color(0xFFB6FFC8),
    Color(0xFF4FBF72),
    _green,
    strong: _green,
    onStrong: _onGreen,
    seen: Color(0xFF00532A),
    onBackdrop: _green,
    backdrop: [_black, _black],
    kit: MatrixKit(),
  );
  @override
  Color get room => const Color(0xFF07170C);

  @override
  String get font => 'JetBrains Mono';
  @override
  TextStyle get nameStyle => const TextStyle(
    fontFamily: 'JetBrains Mono',
    fontSize: 24,
    letterSpacing: -.5,
    fontWeight: FontWeight.w800,
  );

  /// On its own black, as characters fall behind it.
  @override
  TextStyle heading(Skin s, double size) => TextStyle(
    color: s.onBackdrop,
    backgroundColor: _black,
    fontSize: size * .88,
    letterSpacing: -.5,
    fontWeight: FontWeight.w800,
  );
  @override
  TextStyle rowTitle(Skin s) =>
      TextStyle(color: s.ink, fontSize: 16, fontWeight: FontWeight.w700);
  @override
  TextStyle rowNote(Skin s) => TextStyle(color: s.muted, fontSize: 13.5);
  @override
  TextStyle rowTime(Skin s) => TextStyle(color: s.muted, fontSize: 12.5);
  @override
  TextStyle message(Skin s, {required bool mine}) => TextStyle(
    color: mine ? s.onStrong : s.ink,
    fontSize: 14.5,
    height: 1.35,
    fontWeight: mine ? FontWeight.w500 : null,
  );
  @override
  String rowName(String name) => '~/$name';

  @override
  void icon(Canvas c, Cute icon, Color ink, Color accent, bool filled) =>
      const LineIcons(
        width: 1.6,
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

  /// The frame is only for the button on Home: a chat has three in a row.
  @override
  ButtonStyle headerButton(Skin s) =>
      IconButton.styleFrom(
        fixedSize: const Size.square(44),
        backgroundColor: _black,
        shape: _square,
      ).copyWith(
        foregroundBuilder: (context, _, child) => Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration:
              context.findAncestorWidgetOfExactType<_ChatHeader>() != null
              ? null
              : const BoxDecoration(border: Border.fromBorderSide(_line)),
          child: child,
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      );
  @override
  Color headerInk(Skin s) => s.onBackdrop;
  @override
  ButtonStyle sideButton(Skin s) =>
      IconButton.styleFrom(fixedSize: const Size.square(44), shape: _square);

  @override
  Widget page(
    BuildContext context, {
    required LookPlace place,
    required bool busy,
    required Widget child,
  }) {
    final top = MediaQuery.paddingOf(context).top;
    return CustomPaint(
      painter: switch (place) {
        // From the mark to the arrow after the name.
        LookPlace.chats => Rain(
          depth: top + 62,
          clear: Rect.fromLTRB(0, top + 4, 176, top + 62),
        ),
        LookPlace.stickers => Rain(depth: top + 84),
        // Your ID stands on the page there.
        LookPlace.profile => Rain(depth: top + 14),
      },
      child: child,
    );
  }

  @override
  Widget mark(BuildContext context, MarkMood mood, double size) =>
      CustomPaint(size: Size.square(size), painter: _Prompt(mood));

  @override
  Widget wordmark(BuildContext context, double width) => Container(
    color: _black,
    padding: EdgeInsets.symmetric(horizontal: width * .04),
    child: Text.rich(
      const TextSpan(
        text: 'nudge',
        children: [
          TextSpan(
            text: '_',
            style: TextStyle(color: _pale),
          ),
        ],
      ),
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        color: _green,
        fontSize: width * .27,
        height: 1.25,
        letterSpacing: width * -.0054,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  @override
  Widget sheet(
    BuildContext context, {
    required String title,
    required Widget child,
  }) => Material(
    color: context.skin.page,
    shape: const Border(top: _line),
    clipBehavior: Clip.hardEdge,
    child: Padding(padding: const EdgeInsets.only(top: 1.5), child: child),
  );

  @override
  Widget row(
    BuildContext context, {
    required int index,
    required bool last,
    required Widget child,
  }) => last || index < 0
      ? child
      : CustomPaint(
          foregroundPainter: const _Dashes(Color(0xFF1F6B38), 1),
          child: child,
        );

  @override
  Widget picture(BuildContext context, Person person, double size) {
    final own = person.picture(size);
    if (own == null) {
      return CustomPaint(
        size: Size.square(size),
        painter: _Fingerprint(person.tint),
      );
    }
    return Container(
      width: size,
      height: size,
      color: const Color(0xFF04190B),
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: const Color(0xFF1F8F45), width: 1.5),
      ),
      alignment: Alignment.center,
      // Stickers come in a circle, which has no place in a square.
      child: own is Face
          ? StickerView(faceBase(person.face), size: size * .84, caption: false)
          : own,
    );
  }

  @override
  Widget inviteMark(BuildContext context, double size) => SizedBox.square(
    dimension: size,
    child: const CustomPaint(
      painter: _Dashes(_green, 1.5, all: true),
      child: Center(
        child: CustomPaint(size: Size.square(24), painter: _AddPerson()),
      ),
    ),
  );

  @override
  Widget badge(BuildContext context, int count) => _count(count, 13);

  Widget _count(int count, double letters) => Container(
    color: _green,
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    child: Text(
      '[${count > 99 ? '99+' : count}]',
      style: TextStyle(
        color: _onGreen,
        fontSize: letters,
        height: 1.3,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  @override
  Widget cover(BuildContext context, String seed) => LayoutBuilder(
    builder: (_, box) => CustomPaint(
      painter: Rain(
        depth: box.maxHeight,
        seed: Person('', seed).tint,
        light: .62,
      ),
    ),
  );

  @override
  Widget tabBar(
    BuildContext context, {
    required List<HomeTab> tabs,
    required int on,
    required ValueChanged<int> onTap,
  }) => DecoratedBox(
    decoration: const BoxDecoration(
      color: _black,
      border: Border(top: _line),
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
                  child: _tab(context.skin, tab, i == on),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _tab(Skin skin, HomeTab tab, bool on) {
    final style = TextStyle(
      color: on ? skin.accent : skin.muted,
      fontSize: 13,
      fontWeight: on ? FontWeight.w800 : FontWeight.w500,
    );
    // Not read aloud: "selected" already is.
    Widget bracket(String b) => ExcludeSemantics(child: Text(b, style: style));
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            CuteIcon(tab.icon, size: 22, color: style.color!),
            if (tab.badge > 0)
              Positioned(left: 20, top: -3, child: _count(tab.badge, 10.5)),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            children: [
              if (on) bracket('['),
              Text(tab.label, maxLines: 1, softWrap: false, style: style),
              if (on) bracket(']'),
            ],
          ),
        ),
      ],
    );
  }

  @override
  Widget chatPage(BuildContext context, Widget child) => child;

  @override
  Widget chatHeader(BuildContext context, Widget child) => _ChatHeader(child);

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
    padding: EdgeInsets.fromLTRB(mine ? 16 : 13, 10, 14, 10),
    decoration: BoxDecoration(
      color: mine ? _green : context.skin.card,
      border: mine
          ? null
          : const Border(left: BorderSide(color: _green, width: 3)),
    ),
    child: child,
  );

  @override
  Widget reaction(BuildContext context, Widget child) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    decoration: BoxDecoration(
      color: context.skin.page,
      border: const Border.fromBorderSide(_line),
    ),
    child: child,
  );

  @override
  Widget nudge(
    BuildContext context, {
    required bool mine,
    required double size,
  }) => CustomPaint(size: Size.square(size), painter: _PixelHeart(mine));

  @override
  ButtonStyle stickerButton(Skin s) => IconButton.styleFrom(
    fixedSize: const Size.square(52),
    shape: _square,
    side: _line,
  );
  @override
  Color stickerInk(Skin s) => s.accent;

  @override
  Widget field(BuildContext context, Widget child) => Container(
    constraints: const BoxConstraints(minHeight: 52),
    padding: const EdgeInsets.only(left: 16, right: 2),
    decoration: const BoxDecoration(
      color: _black,
      border: Border.fromBorderSide(_line),
    ),
    child: child,
  );
}

class _ChatHeader extends StatelessWidget {
  final Widget child;
  const _ChatHeader(this.child);

  @override
  Widget build(BuildContext context) => CustomPaint(
    // Only behind the time: a name can be as wide as the screen.
    painter: Rain(depth: MediaQuery.paddingOf(context).top + 2, seed: 9),
    foregroundPainter: const _Under(),
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
        child: child,
      ),
    ),
  );
}

class _Under extends CustomPainter {
  const _Under();

  @override
  void paint(Canvas c, Size size) => c.drawRect(
    Rect.fromLTRB(0, size.height - 1.5, size.width, size.height),
    Paint()..color = _green,
  );

  @override
  bool shouldRepaint(_Under old) => false;
}

/// A prompt in a box. Hidden news lights the whole box and shows an "!". The
/// arrow points down while the lock is open.
class _Prompt extends CustomPainter {
  final MarkMood mood;
  const _Prompt(this.mood);

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 44);
    const box = Rect.fromLTRB(1.75, 1.75, 42.25, 42.25);
    final ink = Paint()..color = mood.waiting ? _onGreen : _green;
    c.drawRect(
      box,
      Paint()
        ..color = !mood.waiting
            ? _black
            : mood.step.isOdd
            ? _pale
            : _green,
    );
    c.drawRect(
      box,
      Paint()
        ..color = _green
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    c.save();
    c.translate(mood.happy ? 18 : 15.5, 22);
    c.rotate(mood.open * pi / 2);
    c.drawPath(
      Path()
        ..moveTo(-4.5, -9)
        ..lineTo(4.5, 0)
        ..lineTo(-4.5, 9),
      Paint()
        ..color = ink.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.5,
    );
    c.restore();
    if (mood.waiting) {
      c.drawRect(const Rect.fromLTWH(28, 12, 4.5, 13), ink);
      c.drawRect(const Rect.fromLTWH(28, 28, 4.5, 4.5), ink);
    } else {
      c.drawRect(Rect.fromLTWH(mood.happy ? 26 : 23, 28, 11, 4), ink);
    }
  }

  @override
  bool shouldRepaint(_Prompt old) =>
      old.mood.waiting != mood.waiting ||
      old.mood.step != mood.step ||
      old.mood.happy != mood.happy ||
      old.mood.open != mood.open;
}

/// A small tile made from a name, like the picture of a key.
class _Fingerprint extends CustomPainter {
  final int tint;
  const _Fingerprint(this.tint);

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 53);
    const box = Rect.fromLTRB(.75, .75, 52.25, 52.25);
    c.drawRect(box, Paint()..color = const Color(0xFF04190B));
    c.drawRect(
      box,
      Paint()
        ..color = const Color(0xFF1F8F45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    final r = Random(tint);
    for (var y = 0; y < 6; y++) {
      for (var x = 0; x < 3; x++) {
        if (r.nextDouble() > .58) continue;
        final ink = Paint()
          ..color = _green.withValues(alpha: const [1.0, .7, .45][r.nextInt(3)])
          ..isAntiAlias = false;
        for (final at in [x, 5 - x]) {
          c.drawRect(Rect.fromLTWH(at * 7 + 6, y * 7 + 6, 6, 6), ink);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Fingerprint old) => old.tint != tint;
}

/// A dashed line under a row, or around a box when [all] sides have one.
class _Dashes extends CustomPainter {
  final Color color;
  final double width;
  final bool all;
  const _Dashes(this.color, this.width, {this.all = false});

  @override
  void paint(Canvas c, Size size) {
    final pen = Paint()
      ..color = color
      ..strokeWidth = width;
    final p = Path();
    void side(Offset from, Offset to) {
      final long = (to - from).distance;
      // An odd number of parts, so that both ends have ink.
      final parts = (long / 3 / 2).round() * 2 + 1;
      for (var i = 0; i < parts; i += 2) {
        final a = Offset.lerp(from, to, i / parts)!;
        final b = Offset.lerp(from, to, (i + 1) / parts)!;
        p
          ..moveTo(a.dx, a.dy)
          ..lineTo(b.dx, b.dy);
      }
    }

    final r = (Offset.zero & size).deflate(width / 2);
    side(
      all ? r.bottomLeft : Offset(0, r.bottom),
      all ? r.bottomRight : Offset(size.width, r.bottom),
    );
    if (all) {
      side(r.topLeft, r.topRight);
      side(r.topLeft, r.bottomLeft);
      side(r.topRight, r.bottomRight);
    }
    c.drawPath(p, pen..style = PaintingStyle.stroke);
  }

  @override
  bool shouldRepaint(_Dashes old) =>
      old.color != color || old.width != width || old.all != all;
}

class _AddPerson extends CustomPainter {
  const _AddPerson();

  @override
  void paint(Canvas c, Size size) {
    final pen = Paint()
      ..color = _green
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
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
  bool shouldRepaint(_AddPerson old) => false;
}

/// A heart of blocks: lit when it is yours, an outline when it is theirs.
class _PixelHeart extends CustomPainter {
  final bool mine;
  const _PixelHeart(this.mine);

  static const _rows = [
    ' ##   ## ',
    '#### ####',
    '#########',
    '#########',
    ' ####### ',
    '  #####  ',
    '   ###   ',
    '    #    ',
  ];

  @override
  void paint(Canvas c, Size size) {
    final step = size.width / 9;
    bool on(int x, int y) =>
        y >= 0 && y < 8 && x >= 0 && x < 9 && _rows[y][x] == '#';
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 9; x++) {
        if (!on(x, y)) continue;
        final inside =
            on(x - 1, y) && on(x + 1, y) && on(x, y - 1) && on(x, y + 1);
        c.drawRect(
          Rect.fromLTWH(x * step, (y + .5) * step, step * .86, step * .86),
          Paint()..color = mine || !inside ? _green : const Color(0xFF145C2B),
        );
      }
    }
  }

  @override
  bool shouldRepaint(_PixelHeart old) => old.mine != mine;
}
