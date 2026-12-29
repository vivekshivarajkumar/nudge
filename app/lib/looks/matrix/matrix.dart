import 'dart:math';

import 'package:flutter/material.dart';

import '../../chats/chat_themes.dart';
import '../../core/theme.dart';
import '../../faces/face.dart';
import '../../stickers/sticker_view.dart';
import '../../widgets/cute_icons.dart';
import '../line_icons.dart';
import '../look_kit.dart';
import 'hearts.dart';
import 'wallpaper.dart';
import 'rain.dart';
import 'tones.dart';

const _square = RoundedRectangleBorder();

/// A terminal: green on black, or printed on paper when [flipped]. One width
/// for every letter.
class MatrixKit extends LookKit {
  const MatrixKit({this.flipped = false});

  @override
  String get family => 'matrix';
  @override
  final bool flipped;
  @override
  String get name => flipped ? 'Hacker light' : 'Hacker';
  @override
  LookGroup get group => LookGroup.hacker;
  @override
  List<Look> get colours => const [];
  @override
  Skin skin(Look colour) => _tones.skin;
  Tones get _tones => Tones.of(flipped);
  BorderSide get _line => BorderSide(color: _tones.line, width: 1.5);

  @override
  Color get room => _tones.room;

  @override
  String get font => 'JetBrains Mono';
  @override
  TextStyle get nameStyle => const TextStyle(
    fontFamily: 'JetBrains Mono',
    fontSize: 24,
    letterSpacing: -.5,
    fontWeight: FontWeight.w800,
  );

  /// On its own ground, as characters fall behind it.
  @override
  TextStyle heading(Skin s, double size) => TextStyle(
    color: s.onBackdrop,
    backgroundColor: s.backdrop.first,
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
        backgroundColor: s.backdrop.first,
        shape: _square,
      ).copyWith(
        foregroundBuilder: (context, _, child) => Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration:
              context.findAncestorWidgetOfExactType<_ChatHeader>() != null
              ? null
              : BoxDecoration(border: Border.fromBorderSide(_line)),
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
          _tones,
          depth: top + 62,
          clear: Rect.fromLTRB(0, top + 4, 176, top + 62),
        ),
        LookPlace.stickers => Rain(_tones, depth: top + 84),
        // Your ID stands on the page there.
        LookPlace.profile => Rain(_tones, depth: top + 14),
      },
      child: child,
    );
  }

  @override
  Widget mark(BuildContext context, MarkMood mood, double size) =>
      CustomPaint(size: Size.square(size), painter: _Prompt(mood, _tones));

  @override
  Widget wordmark(BuildContext context, double width) => Container(
    color: _tones.back,
    padding: EdgeInsets.symmetric(horizontal: width * .04),
    child: Text.rich(
      TextSpan(
        text: 'nudge',
        children: [
          TextSpan(
            text: '_',
            style: TextStyle(color: _tones.bright),
          ),
        ],
      ),
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        color: _tones.line,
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
    shape: Border(top: _line),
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
      : CustomPaint(foregroundPainter: _Dashes(_tones.dash, 1), child: child);

  @override
  Widget picture(BuildContext context, Person person, double size) {
    final own = person.picture(size);
    if (own == null) {
      return CustomPaint(
        size: Size.square(size),
        painter: _Fingerprint(person.tint, _tones),
      );
    }
    return Container(
      width: size,
      height: size,
      color: _tones.tile,
      foregroundDecoration: BoxDecoration(
        border: Border.all(color: _tones.tileEdge, width: 1.5),
      ),
      alignment: Alignment.center,
      // Stickers come in a circle, which has no place in a square.
      child: own is Face
          ? StickerView(faceBase(person.face), size: size * .84, caption: false)
          : own,
    );
  }

  @override
  Widget inviteMark(BuildContext context, double size, {Widget? icon}) =>
      SizedBox.square(
        dimension: size,
        child: CustomPaint(
          painter: _Dashes(_tones.line, 1.5, all: true),
          child: Center(
            child:
                icon ??
                CustomPaint(
                  size: Size.square(24),
                  painter: _AddPerson(_tones.line),
                ),
          ),
        ),
      );

  @override
  Widget badge(BuildContext context, int count) => _count(count, 13);

  Widget _count(int count, double letters) => Container(
    color: _tones.line,
    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
    child: Text(
      '[${count > 99 ? '99+' : count}]',
      style: TextStyle(
        color: _tones.skin.onStrong,
        fontSize: letters,
        height: 1.3,
        fontWeight: FontWeight.w800,
      ),
    ),
  );

  @override
  bool get darkCover => !flipped;
  @override
  Widget cover(BuildContext context, String seed) => LayoutBuilder(
    builder: (_, box) => CustomPaint(
      painter: Rain(
        _tones,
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
    decoration: BoxDecoration(
      color: _tones.back,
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
  Widget chatHeader(BuildContext context, Widget child) =>
      _ChatHeader(child, _tones);

  @override
  ChatSections get chatSections => (
    simple: 'Terminal',
    everyday: 'Processes',
    outdoors: 'Network',
    festivals: 'Signals',
    hearts: 'Heartbeat',
  );
  @override
  ChatTheme wallpaper(int index, Skin app) => terminalWallpaper(index, app);

  @override
  Widget bubble(
    BuildContext context, {
    required bool mine,
    required Widget child,
  }) => Container(
    padding: EdgeInsets.fromLTRB(mine ? 16 : 13, 10, 14, 10),
    decoration: BoxDecoration(
      color: mine ? _tones.line : context.skin.card,
      border: mine
          ? null
          : Border(left: BorderSide(color: _tones.line, width: 3)),
    ),
    child: child,
  );

  @override
  Widget reaction(BuildContext context, Widget child) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6),
    decoration: BoxDecoration(
      color: context.skin.page,
      border: Border.fromBorderSide(_line),
    ),
    child: child,
  );

  @override
  Widget nudge(
    BuildContext context, {
    required bool mine,
    required double size,
  }) =>
      CustomPaint(size: Size.square(size), painter: _PixelHeart(mine, _tones));

  @override
  void heart(Canvas c, Offset at, double r, Color color) =>
      pixelHeart(c, at, r, color);
  @override
  void burst(Canvas c, Size size, double t) => codeBurst(c, size, t, _tones);
  @override
  void shower(Canvas c, Size size, double t) => codeShower(c, size, t, _tones);
  @override
  Widget typing(BuildContext context, Animation<double> clock) => CustomPaint(
    size: const Size(34, 14),
    painter: CodeTyping(clock, context.skin.accent),
  );
  @override
  Widget toggle(BuildContext context, {required bool on}) => CustomPaint(
    size: const Size(52, 32),
    painter: BitSwitch(context.skin, on),
  );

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
    decoration: BoxDecoration(
      color: _tones.back,
      border: Border.fromBorderSide(_line),
    ),
    child: child,
  );
}

class _ChatHeader extends StatelessWidget {
  final Widget child;
  final Tones tones;
  const _ChatHeader(this.child, this.tones);

  @override
  Widget build(BuildContext context) => CustomPaint(
    // Only behind the time: a name can be as wide as the screen.
    painter: Rain(tones, depth: MediaQuery.paddingOf(context).top + 2, seed: 9),
    foregroundPainter: _Under(tones.line),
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
  final Color color;
  const _Under(this.color);

  @override
  void paint(Canvas c, Size size) => c.drawRect(
    Rect.fromLTRB(0, size.height - 1.5, size.width, size.height),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(_Under old) => old.color != color;
}

/// A prompt in a box. Hidden news lights the whole box and shows an "!". The
/// arrow points down while the lock is open.
class _Prompt extends CustomPainter {
  final MarkMood mood;
  final Tones tones;
  const _Prompt(this.mood, this.tones);

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 44);
    const box = Rect.fromLTRB(1.75, 1.75, 42.25, 42.25);
    final ink = Paint()
      ..color = mood.waiting ? tones.skin.onStrong : tones.line;
    c.drawRect(
      box,
      Paint()
        ..color = !mood.waiting
            ? tones.back
            : mood.step.isOdd
            ? tones.bright
            : tones.line,
    );
    c.drawRect(
      box,
      Paint()
        ..color = tones.line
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
      old.tones != tones ||
      old.mood.waiting != mood.waiting ||
      old.mood.step != mood.step ||
      old.mood.happy != mood.happy ||
      old.mood.open != mood.open;
}

/// A small tile made from a name, like the picture of a key.
class _Fingerprint extends CustomPainter {
  final int tint;
  final Tones tones;
  const _Fingerprint(this.tint, this.tones);

  @override
  void paint(Canvas c, Size size) {
    c.scale(size.width / 53);
    const box = Rect.fromLTRB(.75, .75, 52.25, 52.25);
    c.drawRect(box, Paint()..color = tones.tile);
    c.drawRect(
      box,
      Paint()
        ..color = tones.tileEdge
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    final r = Random(tint);
    for (var y = 0; y < 6; y++) {
      for (var x = 0; x < 3; x++) {
        if (r.nextDouble() > .58) continue;
        final ink = Paint()
          ..color = tones.line.withValues(
            alpha: const [1.0, .7, .45][r.nextInt(3)],
          )
          ..isAntiAlias = false;
        for (final at in [x, 5 - x]) {
          c.drawRect(Rect.fromLTWH(at * 7 + 6, y * 7 + 6, 6, 6), ink);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Fingerprint old) =>
      old.tint != tint || old.tones != tones;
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
  final Color color;
  const _AddPerson(this.color);

  @override
  void paint(Canvas c, Size size) {
    final pen = Paint()
      ..color = color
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
  bool shouldRepaint(_AddPerson old) => old.color != color;
}

/// A heart of blocks: lit when it is yours, an outline when it is theirs.
class _PixelHeart extends CustomPainter {
  final bool mine;
  final Tones tones;
  const _PixelHeart(this.mine, this.tones);

  @override
  void paint(Canvas c, Size size) {
    final step = size.width / 9;
    bool on(int x, int y) =>
        y >= 0 && y < 8 && x >= 0 && x < 9 && heartRows[y][x] == '#';
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 9; x++) {
        if (!on(x, y)) continue;
        final inside =
            on(x - 1, y) && on(x + 1, y) && on(x, y - 1) && on(x, y + 1);
        c.drawRect(
          Rect.fromLTWH(x * step, (y + .5) * step, step * .86, step * .86),
          Paint()..color = mine || !inside ? tones.line : tones.hollow,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_PixelHeart old) => old.mine != mine || old.tones != tones;
}
