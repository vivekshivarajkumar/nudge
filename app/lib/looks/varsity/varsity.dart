import 'package:flutter/material.dart';

import '../../chats/pattern_lock.dart';
import '../../core/store.dart';
import '../../core/theme.dart';
import '../../widgets/cute_icons.dart';
import '../line_icons.dart';
import '../look_kit.dart';
import 'felt.dart';
import 'stitches.dart';

const _paper = Color(0xFFFBFAF5), _faint = Color(0x3312284B);

/// A college jacket: navy and crimson wool, felt letters and visible stitches.
class VarsityKit extends LookKit {
  const VarsityKit();

  @override
  String get id => 'varsity';
  @override
  String get name => 'Varsity';
  @override
  LookGroup get group => LookGroup.college;
  @override
  List<Look> get colours => const [];
  @override
  Skin skin(Look colour) => const Skin(
    _paper,
    Color(0xFFF1EDDF),
    navy,
    Color(0xFF4D5C76),
    crimson,
    strong: crimson,
    backdrop: [navy, navy],
    seen: Color(0xFFFFD166),
    kit: VarsityKit(),
  );
  @override
  Color get room => const Color(0xFF0A1830);

  @override
  String? get font => 'Barlow';
  static TextStyle _title(double size, [Color? color]) => TextStyle(
    fontFamily: 'Graduate',
    color: color,
    fontSize: size,
    fontWeight: FontWeight.w400,
  );
  @override
  TextStyle get nameStyle => _title(23);
  @override
  TextStyle heading(Skin s, double size) =>
      // These letters are a lot wider than those of Bubble.
      _title(size * .86, s.onBackdrop);
  @override
  TextStyle rowTitle(Skin s) => _title(17, s.ink);
  @override
  TextStyle rowNote(Skin s) => TextStyle(color: s.muted, fontSize: 16);
  @override
  TextStyle rowTime(Skin s) =>
      TextStyle(color: s.muted, fontSize: 14, fontWeight: FontWeight.w500);
  @override
  TextStyle message(Skin s, {required bool mine}) => TextStyle(
    color: mine ? s.onStrong : s.ink,
    fontSize: 17,
    fontWeight: FontWeight.w500,
  );
  @override
  String rowName(String name) => name;

  @override
  void icon(Canvas c, Cute icon, Color ink, Color accent, bool filled) =>
      const LineIcons(width: 2.2).paint(c, icon, ink, filled);
  @override
  double corner(double usual) => usual > 10 ? 10 : usual;
  @override
  OutlinedBorder edge(Skin s, double usual, {required bool raised}) =>
      SewnBorder(seam: raised ? const Color(0x99A3162E) : _faint);

  @override
  ButtonStyle? button(Skin s) => FilledButton.styleFrom(
    backgroundColor: s.strong,
    foregroundColor: s.onStrong,
    textStyle: _title(13.5),
    shape: SewnBorder(seam: const Color(0x99FFFFFF)),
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
    color: navy,
    // Always there, or the page would lose its state when the lock opens.
    child: CustomPaint(
      painter: !busy || !_roomy(context)
          ? null
          // Where the pattern lock ends and the lowered list begins.
          : Sleeve(
              MediaQuery.paddingOf(context).top +
                  _header +
                  PatternLock.height(StoreScope.of(context)),
            ),
      child: child,
    ),
  );

  /// Whether the words above the lock fit on one line. They push it into the
  /// stripes otherwise.
  static bool _roomy(BuildContext context) =>
      MediaQuery.sizeOf(context).width >=
      MediaQuery.textScalerOf(context).scale(18) * 19;

  /// How high the row with the name is, above the lock.
  static const _header = 62.0;

  @override
  Widget mark(BuildContext context, MarkMood mood, double size) => CustomPaint(
    size: Size.square(size),
    painter: FeltLetter(
      'N',
      mood.waiting
          ? const [
              Felt(gold, navy, gold),
              Felt(crimson, gold, navy),
              Felt(gold, crimson, cream),
            ][mood.step % 3]
          : mood.happy || mood.open > .5
          ? const Felt(crimson, gold, crimson)
          : Felt.mark,
      star: mood.waiting,
    ),
  );

  @override
  Widget wordmark(BuildContext context, double width) => Text(
    Brand.name,
    textScaler: TextScaler.noScaling,
    style: _title(width * 25 / 92, cream).copyWith(letterSpacing: .3),
  );

  @override
  Widget sheet(
    BuildContext context, {
    required String title,
    required Widget child,
  }) => Material(
    color: _paper,
    clipBehavior: Clip.hardEdge,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const ColoredBox(color: crimson, child: SizedBox(height: 6)),
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              child,
              const Positioned(
                left: 0,
                right: 0,
                top: 5,
                height: 2,
                child: IgnorePointer(
                  child: CustomPaint(painter: Seam(Color(0x88A3162E))),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  @override
  Widget row(
    BuildContext context, {
    required int index,
    required bool last,
    required Widget child,
  }) => last || index < 0
      ? child
      : Column(
          children: [
            child,
            const CustomPaint(
              size: Size(double.infinity, 2),
              painter: Seam(_faint),
            ),
          ],
        );

  @override
  Widget picture(BuildContext context, Person person, double size) {
    final photo = person.picture(size);
    if (photo == null) {
      return CustomPaint(
        size: Size.square(size),
        painter: FeltLetter(
          person.initial,
          Felt.people[person.tint % Felt.people.length],
        ),
      );
    }
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(10)),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: gold, width: 2),
      ),
      child: photo,
    );
  }

  @override
  Widget inviteMark(BuildContext context, double size) => Container(
    width: size,
    height: size,
    decoration: ShapeDecoration(shape: SewnBorder(seam: crimson, inset: 1)),
    child: const Center(
      child: CustomPaint(size: Size.square(24), painter: _PersonAdd()),
    ),
  );

  @override
  Widget badge(BuildContext context, int count) =>
      _count(count, 28, 14, crimson);
  static Widget _count(int count, double height, double text, Color color) =>
      CustomPaint(
        painter: Burst(color),
        child: Container(
          height: height,
          constraints: BoxConstraints(minWidth: height),
          padding: EdgeInsets.symmetric(horizontal: height * .29),
          child: Center(
            widthFactor: 1,
            child: Text(
              count > 99 ? '99+' : '$count',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                color: color == gold ? navy : Colors.white,
                fontSize: text,
                height: 1,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      );

  @override
  Widget cover(BuildContext context, String seed) =>
      CustomPaint(painter: SleeveCover(seed));

  @override
  Widget tabBar(
    BuildContext context, {
    required List<HomeTab> tabs,
    required int on,
    required ValueChanged<int> onTap,
  }) => ColoredBox(
    color: navy,
    child: Row(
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
                    bottom: BorderSide(
                      color: i == on ? crimson : navy,
                      width: 5,
                    ),
                  ),
                ),
                child: SafeArea(
                  top: false,
                  minimum: const EdgeInsets.only(bottom: 8),
                  child: SizedBox(height: 58, child: _tab(tab, i == on)),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _tab(HomeTab tab, bool on) {
    final ink = on ? Colors.white : const Color(0xFFB9C4D8);
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: CuteIcon(tab.icon, size: 24, color: ink),
              ),
              if (tab.badge > 0)
                Positioned(
                  left: 15,
                  top: 0,
                  child: _count(tab.badge, 18, 11, gold),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Text(tab.label, style: _title(13, ink)),
        ],
      ),
    );
  }

  @override
  Widget chatPage(BuildContext context, Widget child) =>
      ColoredBox(color: _paper, child: child);

  @override
  Widget chatHeader(BuildContext context, Widget child) => DecoratedBox(
    decoration: const BoxDecoration(
      color: navy,
      border: Border(bottom: BorderSide(color: crimson, width: 6)),
    ),
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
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
    padding: const EdgeInsets.fromLTRB(15, 11, 15, 11),
    decoration: Patch(
      color: mine ? crimson : Colors.white,
      seam: mine ? const Color(0xAAFFFFFF) : const Color(0x8812284B),
      edge: mine ? null : navy,
    ),
    child: child,
  );

  @override
  Widget reaction(BuildContext context, Widget child) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: gold,
      border: Border.all(color: navy, width: 2),
      borderRadius: BorderRadius.circular(8),
    ),
    child: child,
  );

  @override
  Widget nudge(
    BuildContext context, {
    required bool mine,
    required double size,
  }) => CustomPaint(
    size: Size.square(size),
    painter: FeltHeart(
      mine ? const Felt(navy, cream, crimson) : const Felt(navy, gold, crimson),
    ),
  );

  @override
  ButtonStyle stickerButton(Skin s) => IconButton.styleFrom(
    fixedSize: const Size.square(54),
    backgroundColor: navy,
    shape: SewnBorder(seam: const Color(0x66FFFFFF)),
  );
  @override
  Color stickerInk(Skin s) => Colors.white;

  @override
  Widget field(BuildContext context, Widget child) => Container(
    padding: const EdgeInsets.fromLTRB(14, 1, 2, 1),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: navy, width: 2),
      borderRadius: BorderRadius.circular(10),
    ),
    child: child,
  );
}

class _PersonAdd extends CustomPainter {
  const _PersonAdd();

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = crimson
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(const Offset(9.5, 8), 4, pen);
    canvas.drawPath(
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
  bool shouldRepaint(_PersonAdd old) => false;
}
