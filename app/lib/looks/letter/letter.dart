import 'dart:math';

import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../widgets/cute_icons.dart';
import '../line_icons.dart';
import '../look_kit.dart';
import 'letter_art.dart';
import 'letter_parts.dart';

/// Love letter: a burgundy envelope, the letter in it, stamps and sealing wax.
class LetterKit extends LookKit {
  const LetterKit();

  @override
  String get id => 'letter';
  @override
  String get name => 'Love letter';
  @override
  LookGroup get group => LookGroup.couples;
  @override
  List<Look> get colours => const [];
  @override
  Skin skin(Look colour) => const Skin(
    letterPaper,
    Color(0xFFF6E2E2),
    Color(0xFF4A0F20),
    Color(0xFF7D4351),
    Color(0xFF8D1531),
    strong: Color(0xFF741833),
    backdrop: [Color(0xFF74223A), Color(0xFF8D2742)],
    seen: Color(0xFFFFCF8A),
    kit: LetterKit(),
  );
  @override
  Color get room => const Color(0xFF3B0D1C);

  @override
  String? get font => 'Newsreader';
  @override
  TextStyle get nameStyle =>
      const TextStyle(fontFamily: 'Pinyon Script', fontSize: 40, height: 1.1);
  @override
  TextStyle heading(Skin s, double size) => TextStyle(
    color: s.onBackdrop,
    fontFamily: 'Pinyon Script',
    // This script is small for its size.
    fontSize: size * 1.42,
    height: 1.1,
  );
  @override
  TextStyle rowTitle(Skin s) => TextStyle(
    color: s.ink,
    fontSize: 20,
    height: 1.3,
    letterSpacing: -.2,
    fontWeight: FontWeight.w600,
  );
  @override
  TextStyle rowNote(Skin s) => TextStyle(
    color: s.muted,
    fontFamily: 'Caveat',
    fontSize: 22,
    height: 25 / 22,
    fontWeight: FontWeight.w500,
  );
  @override
  TextStyle rowTime(Skin s) => TextStyle(
    color: s.muted,
    fontSize: 14,
    height: 1.3,
    fontStyle: FontStyle.italic,
  );
  @override
  TextStyle message(Skin s, {required bool mine}) =>
      TextStyle(color: mine ? s.onStrong : s.ink, fontSize: 18, height: 1.3);
  @override
  String rowName(String name) => name;

  static const _icons = LineIcons(width: 1.6);
  @override
  void icon(Canvas c, Cute icon, Color ink, Color accent, bool filled) =>
      _icons.paint(c, icon, ink, filled);

  /// Paper has corners.
  @override
  double corner(double usual) => min(usual, 2);

  @override
  OutlinedBorder edge(Skin s, double usual, {required bool raised}) =>
      raised ? const DeckleBorder() : s.pill(usual * 2);
  @override
  ButtonStyle? button(Skin s) => FilledButton.styleFrom(
    shape: const DeckleBorder(),
    textStyle: const TextStyle(
      fontFamily: 'Newsreader',
      fontSize: 17,
      fontWeight: FontWeight.w600,
    ),
  );
  @override
  ButtonStyle headerButton(Skin s) =>
      IconButton.styleFrom(fixedSize: const Size.square(44));
  @override
  Color headerInk(Skin s) => s.onBackdrop;
  @override
  ButtonStyle sideButton(Skin s) =>
      IconButton.styleFrom(fixedSize: const Size.square(44));

  @override
  Widget page(
    BuildContext context, {
    required LookPlace place,
    required bool busy,
    required Widget child,
  }) => ColoredBox(
    color: const Color(0xFF8D2742),
    child: Art(
      'letter-page',
      paintLiner,
      // Covers the printed hearts while there is something to read on them.
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 260),
        color: const Color(0xFF8A2641).withValues(alpha: busy ? .85 : 0),
        child: child,
      ),
    ),
  );

  @override
  Widget mark(BuildContext context, MarkMood mood, double size) =>
      Seal(size, mood: mood);

  @override
  Widget wordmark(BuildContext context, double width) => SizedBox(
    width: width * 1.2,
    height: width * .52,
    child: OverflowBox(
      maxWidth: double.infinity,
      maxHeight: double.infinity,
      alignment: Alignment.centerLeft,
      child: Text(
        Brand.name,
        softWrap: false,
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          color: context.skin.onBackdrop,
          fontFamily: 'Pinyon Script',
          fontSize: width / 2,
          height: 1.05,
        ),
      ),
    ),
  );

  @override
  Widget sheet(
    BuildContext context, {
    required String title,
    required Widget child,
  }) => Stack(
    fit: StackFit.expand,
    children: [
      const RepaintBoundary(child: Art('letter-sheet', paintSheet)),
      Padding(
        // Just under the torn edge.
        padding: const EdgeInsets.only(top: 15),
        child: ClipRect(
          child: Material(type: MaterialType.transparency, child: child),
        ),
      ),
    ],
  );

  /// As far apart as the folds of the letter want them. The last one ends
  /// above the pocket.
  @override
  Widget row(
    BuildContext context, {
    required int index,
    required bool last,
    required Widget child,
  }) => Padding(
    padding: index < 0
        ? const EdgeInsets.only(top: 6, bottom: 30)
        : const EdgeInsets.symmetric(vertical: 7.5),
    child: child,
  );

  @override
  Widget picture(BuildContext context, Person person, double size) =>
      Stamp(person, size);

  @override
  Widget inviteMark(BuildContext context, double size) => CustomPaint(
    size: Size.square(size),
    painter: EmptyStamp(context.skin.accent),
  );

  @override
  Widget badge(BuildContext context, int count) => SizedBox(
    width: 32,
    height: 28,
    child: OverflowBox(maxWidth: 38, maxHeight: 38, child: WaxDrop(count, 38)),
  );

  @override
  Widget cover(BuildContext context, String seed) => Art(
    'letter-pocket',
    (c, size, art) => paintCover(c, size, art, seed),
    on: seed,
    child: Align(
      alignment: const Alignment(0, -.02),
      child: Transform.translate(
        offset: const Offset(0, -10),
        child: const Seal(46),
      ),
    ),
  );

  @override
  Widget tabBar(
    BuildContext context, {
    required List<HomeTab> tabs,
    required int on,
    required ValueChanged<int> onTap,
  }) => Stack(
    clipBehavior: Clip.none,
    children: [
      // The pocket reaches up over the letter.
      const Positioned(
        top: -pocketPoint,
        left: 0,
        right: 0,
        bottom: 0,
        child: IgnorePointer(
          child: RepaintBoundary(child: Art('letter-pocket', paintPocket)),
        ),
      ),
      SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 4),
        child: SizedBox(
          height: 68,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, tab) in tabs.indexed)
                Expanded(
                  child: TabTap(
                    tab: tab,
                    on: i == on,
                    onTap: () => onTap(i),
                    child: _tab(context, tab, i == on),
                  ),
                ),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _tab(BuildContext context, HomeTab tab, bool on) {
    final ink = on ? Colors.white : const Color(0xFFF0C3CB);
    return Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            CuteIcon(tab.icon, size: 24, filled: false, color: ink),
            if (tab.badge > 0)
              Positioned(left: 15, top: -11, child: WaxDrop(tab.badge, 26)),
          ],
        ),
        const SizedBox(height: 2),
        Container(
          padding: const EdgeInsets.only(bottom: 1),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: on ? ink : Colors.transparent,
                width: 1.5,
              ),
            ),
          ),
          child: Text(
            tab.label,
            maxLines: 1,
            softWrap: false,
            textScaler: MediaQuery.textScalerOf(context)
                .clamp(maxScaleFactor: 1.3),
            style: TextStyle(
              color: ink,
              fontSize: 16,
              height: 1.2,
              fontWeight: on ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
        const SizedBox(height: 3),
      ],
    );
  }

  /// How high the name and buttons over a chat are, and where the flap behind
  /// them turns to a point. Whole numbers, so that its two parts meet.
  static double _header(BuildContext context) =>
      max(56, MediaQuery.textScalerOf(context).scale(46)).ceilToDouble();
  static double _flapEdge(BuildContext context) =>
      MediaQuery.paddingOf(context).top.ceilToDouble() + _header(context) + 8;

  /// The flap is drawn twice: behind the header, and its point again over the
  /// messages, which slide in under it.
  @override
  Widget chatPage(BuildContext context, Widget child) {
    final edge = _flapEdge(context);
    // The strip to write on, as high as the message box over it.
    final strip = 70 + MediaQuery.paddingOf(context).bottom;
    return ColoredBox(
      color: letterPaper,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: Art(
              'letter-chat',
              (c, size, art) => paintChatPaper(c, size, art, strip),
              on: strip,
              child: Art(
                'letter-pocket',
                (c, size, art) => paintFlap(c, size, art, edge, over: false),
                on: edge,
              ),
            ),
          ),
          child,
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: edge + 80,
            child: IgnorePointer(
              child: RepaintBoundary(
                child: Art(
                  'letter-pocket',
                  (c, size, art) => paintFlap(c, size, art, edge, over: true),
                  on: edge,
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Padding(
                      padding: EdgeInsets.only(top: edge + 14),
                      child: const Seal(43),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget chatHeader(BuildContext context, Widget child) => SizedBox(
    height: _flapEdge(context),
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        _flapEdge(context) - _header(context) - 4,
        12,
        4,
      ),
      child: child,
    ),
  );

  /// The paper is already there. Messages fade out below the seal, with less
  /// room for that when the stickers or the keyboard are open.
  @override
  Widget chatWall(
    BuildContext context, {
    required List<Color> wall,
    required CustomPainter? art,
    required Widget child,
  }) => LayoutBuilder(
    builder: (context, box) {
      final top = (box.maxHeight * .12).clamp(12.0, 50.0);
      return Stack(
        fit: StackFit.expand,
        children: [
          Padding(
            padding: EdgeInsets.only(top: top),
            child: child,
          ),
          Positioned(
            top: top,
            left: 0,
            right: 0,
            height: 16,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [letterPaper, letterPaper.withValues(alpha: 0)],
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  @override
  Widget bubble(
    BuildContext context, {
    required bool mine,
    required Widget child,
  }) => CustomPaint(
    painter: Slip(mine: mine),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 9, 14, 9),
      child: child,
    ),
  );

  /// Nothing around it: a heart lies on the paper.
  @override
  Widget reaction(BuildContext context, Widget child) => child;

  @override
  Widget nudge(
    BuildContext context, {
    required bool mine,
    required double size,
  }) => WaxHeart(size, mine: mine);

  @override
  ButtonStyle stickerButton(Skin s) =>
      IconButton.styleFrom(fixedSize: const Size.square(48));
  @override
  Color stickerInk(Skin s) => s.accent;

  /// A line to write on.
  @override
  Widget field(BuildContext context, Widget child) => Container(
    padding: const EdgeInsets.only(left: 12, right: 4),
    decoration: BoxDecoration(
      border: Border(
        bottom: BorderSide(color: context.skin.accent.withValues(alpha: .53)),
      ),
    ),
    child: child,
  );
}
