import 'package:flutter/material.dart';

import '../../core/theme.dart';
import '../../faces/photo.dart';
import '../../widgets/cute_icons.dart';
import '../line_icons.dart';
import '../look_kit.dart';
import 'hearts.dart';

const _lime = Color(0xFFD4FF3A);
const _black = Color(0xFF0C0C0E);
const _raised = Color(0xFF1E1E22);
const _grey = Color(0xFFA9A9B0);
const _pink = Color(0xFFFF4FA0);
const _violet = Color(0xFF7C5CFF);
const _orange = Color(0xFFFF5C3A);
const _deep = Color(0xFF5F35EE);
const _loud = 'Unbounded';

const _night = Skin(
  _black,
  _raised,
  Colors.white,
  _grey,
  _lime,
  strong: _lime,
  onStrong: _black,
  onBackdrop: _black,
  backdrop: [_lime, _lime],
  seen: Color(0xFF5B35D6),
  kit: FrontRowKit(),
);
// The same festival by day: pink above, a white page, and violet to write with,
// as lime cannot be read on white.
const _day = Skin(
  Colors.white,
  Color(0xFFF1EFF7),
  _black,
  Color(0xFF605D6C),
  _deep,
  strong: _deep,
  onBackdrop: _black,
  backdrop: [_pink, _pink],
  seen: _lime,
  kit: FrontRowKit(flipped: true),
);

/// Acid lime and near-black, with everybody on a tall tile like a story.
class FrontRowKit extends LookKit {
  const FrontRowKit({this.flipped = false});

  @override
  String get family => 'frontrow';
  @override
  final bool flipped;
  @override
  String get name => flipped ? 'Front row light' : 'Front row';
  @override
  LookGroup get group => LookGroup.social;
  @override
  List<Look> get colours => const [];
  @override
  Skin skin(Look colour) => flipped ? _day : _night;
  @override
  Color get room => flipped ? const Color(0xFFDCD6EC) : const Color(0xFF34343C);

  // What the skin has no name for.
  Color get _theirs =>
      flipped ? const Color(0xFFECE9F4) : const Color(0xFF232329);
  List<Color> get _hearts => flipped
      ? const [_pink, _deep, _orange, _lime]
      : const [_pink, _lime, _violet, _orange];

  @override
  String? get font => 'Figtree';
  @override
  TextStyle get nameStyle => const TextStyle(
    fontFamily: _loud,
    fontSize: 22,
    letterSpacing: -1,
    fontWeight: FontWeight.w900,
  );
  // Unbounded is much wider than other lettering, so it is set smaller.
  @override
  TextStyle heading(Skin s, double size) => TextStyle(
    fontFamily: _loud,
    color: s.onBackdrop,
    fontSize: size * .86,
    letterSpacing: size * -.045,
    fontWeight: FontWeight.w900,
  );
  @override
  TextStyle rowTitle(Skin s) => TextStyle(
    fontFamily: _loud,
    color: s.ink,
    fontSize: 16,
    height: 1.3,
    letterSpacing: -.4,
    fontWeight: FontWeight.w700,
  );
  @override
  TextStyle rowNote(Skin s) =>
      TextStyle(color: s.muted, fontSize: 15, height: 1.3);
  @override
  TextStyle rowTime(Skin s) =>
      TextStyle(color: s.muted, fontSize: 13, height: 1.3);
  @override
  TextStyle message(Skin s, {required bool mine}) => TextStyle(
    color: mine ? s.onStrong : s.ink,
    fontSize: 16,
    height: 1.35,
    fontWeight: mine ? FontWeight.w500 : FontWeight.w400,
  );
  @override
  String rowName(String name) => name;

  // The lime pill shows the chosen tab, so chosen icons stay lines.
  @override
  void icon(Canvas c, Cute icon, Color ink, Color accent, bool filled) =>
      const LineIcons(width: 2.2).paint(c, icon, ink, false);
  @override
  double corner(double usual) => usual * .73;

  @override
  OutlinedBorder edge(Skin s, double usual, {required bool raised}) =>
      s.pill(usual * 2);
  @override
  ButtonStyle? button(Skin s) => FilledButton.styleFrom(
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    textStyle: TextStyle(fontFamily: font, fontWeight: FontWeight.w700),
  );
  @override
  ButtonStyle headerButton(Skin s) => _square(s.page, 44, 16);
  @override
  Color headerInk(Skin s) => s.accent;
  @override
  ButtonStyle sideButton(Skin s) => _square(s.card, 44, 16);

  static ButtonStyle _square(Color color, double size, double corner) =>
      IconButton.styleFrom(
        fixedSize: Size.square(size),
        backgroundColor: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(corner),
        ),
      );

  @override
  Widget page(
    BuildContext context, {
    required LookPlace place,
    required bool busy,
    required Widget child,
  }) => ColoredBox(
    color: context.skin.backdrop.first,
    child: Stack(
      fit: StackFit.expand,
      children: [
        // Only seen while the card is lowered for the pattern.
        if (place == LookPlace.chats) CustomPaint(painter: _HeyYou(flipped)),
        // Behind the update notice, between the card and the tabs.
        if (!busy)
          Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              width: double.infinity,
              height: 200,
              child: ColoredBox(color: context.skin.page),
            ),
          ),
        child,
      ],
    ),
  );

  @override
  Widget mark(BuildContext context, MarkMood mood, double size) =>
      CustomPaint(size: Size.square(size), painter: _Mark(mood, flipped));

  @override
  Widget wordmark(BuildContext context, double width) => SizedBox(
    width: width,
    child: FittedBox(
      child: Text(
        'nudge',
        textScaler: TextScaler.noScaling,
        style: TextStyle(
          fontFamily: _loud,
          color: context.skin.onBackdrop,
          fontSize: 25,
          height: 1.2,
          letterSpacing: -1.6,
          fontWeight: FontWeight.w900,
        ),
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
    borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
    clipBehavior: Clip.antiAlias,
    child: child,
  );

  @override
  Widget row(
    BuildContext context, {
    required int index,
    required bool last,
    required Widget child,
  }) => Padding(padding: const EdgeInsets.symmetric(vertical: 5), child: child);

  @override
  Widget picture(BuildContext context, Person person, double size) =>
      _Tile(person, size);

  @override
  Widget inviteMark(BuildContext context, double size, {Widget? icon}) =>
      Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: context.skin.card,
          borderRadius: BorderRadius.circular(16),
        ),
        child:
            icon ??
            Icon(
              Icons.person_add_alt_1_outlined,
              color: context.skin.accent,
              size: 25,
            ),
      );

  @override
  Widget badge(BuildContext context, int count) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: context.skin.strong,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      '${count > 99 ? '99+' : count} new',
      maxLines: 1,
      style: TextStyle(
        color: context.skin.onStrong,
        fontSize: 12.5,
        height: 1.25,
        fontWeight: FontWeight.w700,
      ),
    ),
  );

  @override
  bool get darkCover => !flipped;
  @override
  Widget cover(BuildContext context, String seed) =>
      CustomPaint(painter: _FrontRow(Person('', seed).tint, flipped));

  @override
  Widget tabBar(
    BuildContext context, {
    required List<HomeTab> tabs,
    required int on,
    required ValueChanged<int> onTap,
  }) => ColoredBox(
    color: context.skin.page,
    child: SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 14),
      child: Container(
        height: 66,
        margin: const EdgeInsets.fromLTRB(16, 6, 16, 0),
        decoration: BoxDecoration(
          color: context.skin.card,
          borderRadius: BorderRadius.circular(26),
        ),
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
  );

  Widget _tab(BuildContext context, HomeTab tab, bool on) {
    final ink = on ? _black : context.skin.muted;
    return Container(
      margin: const EdgeInsets.all(7),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: on ? _lime : null,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Badge.count(
            count: tab.badge,
            maxCount: 99,
            isLabelVisible: tab.badge > 0,
            backgroundColor: _pink,
            textColor: _black,
            offset: const Offset(9, -5),
            child: CuteIcon(tab.icon, size: 22, color: ink),
          ),
          const SizedBox(height: 2),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                tab.label,
                style: TextStyle(
                  color: ink,
                  fontSize: on ? 14 : 12.5,
                  height: 1.2,
                  fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget chatPage(BuildContext context, Widget child) => child;

  @override
  Widget chatHeader(BuildContext context, Widget child) => ColoredBox(
    color: context.skin.backdrop.first,
    child: SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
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
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
    decoration: BoxDecoration(
      color: mine ? context.skin.strong : _theirs,
      borderRadius: BorderRadius.circular(22),
    ),
    child: child,
  );

  @override
  Widget reaction(BuildContext context, Widget child) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: _pink,
      border: Border.all(color: context.skin.page, width: 3),
      borderRadius: BorderRadius.circular(16),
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
    painter: _Heart(mine ? _lime : _pink, mine ? _black : Colors.white),
  );

  @override
  void heart(Canvas c, Offset at, double r, Color color) =>
      blockHeart(c, at, r, color);
  @override
  void burst(Canvas c, Size size, double t) =>
      speakerBurst(c, size, t, _hearts, _black);
  @override
  void shower(Canvas c, Size size, double t) =>
      crowdShower(c, size, t, _hearts);
  @override
  Widget typing(BuildContext context, Animation<double> clock) => CustomPaint(
    size: const Size(34, 14),
    painter: TypingBars(clock, flipped ? _dayBars : _nightBars),
  );
  static const _nightBars = [_lime, _pink, _orange];
  static const _dayBars = [_deep, _pink, _orange];

  // A tile that slides: small and grey in a hollow track, or big in a loud one.
  @override
  Widget toggle(BuildContext context, {required bool on}) {
    final s = context.skin;
    const time = Duration(milliseconds: 160);
    return AnimatedContainer(
      duration: time,
      width: 52,
      height: 32,
      padding: EdgeInsets.all(on ? 4 : 6),
      alignment: on ? Alignment.centerRight : Alignment.centerLeft,
      decoration: BoxDecoration(
        color: on ? s.strong : s.page,
        border: Border.all(color: on ? s.strong : s.muted, width: 2),
        borderRadius: BorderRadius.circular(12),
      ),
      child: AnimatedContainer(
        duration: time,
        width: on ? 20 : 16,
        decoration: BoxDecoration(
          color: on ? s.onStrong : s.muted,
          borderRadius: BorderRadius.circular(on ? 6 : 5),
        ),
      ),
    );
  }

  @override
  ButtonStyle stickerButton(Skin s) => _square(s.strong, 54, 18);
  @override
  Color stickerInk(Skin s) => s.onStrong;

  @override
  Widget field(BuildContext context, Widget child) => Container(
    constraints: const BoxConstraints(minHeight: 54),
    padding: const EdgeInsets.only(left: 16, right: 4),
    decoration: BoxDecoration(
      color: context.skin.card,
      borderRadius: BorderRadius.circular(20),
    ),
    child: child,
  );
}

/// A tall tile with a photo, a sticker or a letter. A lime ring means news.
class _Tile extends StatelessWidget {
  final Person person;
  final double size;
  const _Tile(this.person, this.size);

  static const _night = [
    (_orange, Color(0xFFFFD0C2)),
    (_violet, Color(0xFFD6CCFF)),
    (_pink, Color(0xFFFFD0E4)),
    (Color(0xFF3A3A42), _grey),
  ];
  // Lime in place of pink, which is the header.
  static const _day = [
    (_orange, Color(0xFFFFE3DA)),
    (_violet, Color(0xFFE4DDFF)),
    (_lime, _black),
    (Color(0xFFDDD3FF), _deep),
  ];

  @override
  Widget build(BuildContext context) {
    final colours = context.skin.kit.flipped ? _day : _night;
    // Big ones stand in a square frame, and fill it.
    final big = size > 70, k = size / 61;
    final w = big ? size : 38 * k, h = big ? size : 50 * k;
    final photo = PhotoRef.parse(person.face) != null;
    final own = person.picture(photo ? h : w);
    final (back, ink) = own == null
        ? colours[person.tint % colours.length]
        : colours.last;
    final tile = ClipRRect(
      borderRadius: BorderRadius.circular(big ? size / 3 : 12 * k),
      child: Container(
        width: w,
        height: h,
        color: back,
        alignment: Alignment.center,
        child: own == null
            ? FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  person.initial,
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(
                    fontFamily: _loud,
                    color: ink,
                    fontSize: h * .6,
                    height: 1,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              )
            : OverflowBox(maxWidth: h, maxHeight: h, child: own),
      ),
    );
    return SizedBox.square(
      dimension: size,
      child: Center(
        child: !person.fresh || big
            ? tile
            : Container(
                width: 49 * k,
                height: size,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: context.skin.backdrop.first,
                    width: 3 * k,
                  ),
                  borderRadius: BorderRadius.circular(17.5 * k),
                ),
                child: tile,
              ),
      ),
    );
  }
}

/// An N on a tile. Its ring has the colour of the header and only shows on
/// pages. A black one on the header and the changing colours say that there is hidden news.
class _Mark extends CustomPainter {
  final MarkMood mood;
  final bool flipped;
  const _Mark(this.mood, this.flipped);

  @override
  void paint(Canvas c, Size size) {
    final MarkMood(:waiting, :step, :happy, :open) = mood;
    final page = flipped ? _pink : _lime;
    final news = flipped
        ? const [_deep, _orange]
        : const [_pink, _violet, _orange];
    c.scale(size.width / 44);
    RRect box(double grow, double corner) => RRect.fromRectAndRadius(
      const Rect.fromLTRB(6.5, 3, 37.5, 41).inflate(grow),
      Radius.circular(corner),
    );
    final line = Paint()..style = PaintingStyle.stroke;
    c.drawRRect(
      box(2.8, 13),
      line
        ..strokeWidth = 2.2
        ..color = waiting ? _black : page,
    );
    // Opens up: the black tile becomes a black outline.
    final back = waiting ? news[step % news.length] : _black;
    c.drawRRect(box(0, 10.5), Paint()..color = Color.lerp(back, page, open)!);
    if (open > 0) {
      c.drawRRect(
        box(-1.2, 9),
        line
          ..strokeWidth = 2.4 * open
          ..color = _black,
      );
    }
    final lift = happy ? 2.5 : 0.0;
    c.drawPath(
      Path()
        ..moveTo(16, 28.5 + lift)
        ..lineTo(16, 15.5 + lift)
        ..lineTo(28, 28.5 - lift)
        ..lineTo(28, 15.5 - lift),
      line
        ..color = waiting && open < .5
            ? Colors.white
            : Color.lerp(_lime, _black, open)!
        ..strokeWidth = 4.2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_Mark old) =>
      old.flipped != flipped ||
      old.mood.waiting != mood.waiting ||
      old.mood.step != mood.step ||
      old.mood.happy != mood.happy ||
      old.mood.open != mood.open;
}

/// Huge lettering on the page behind, lime on lime or pink on pink.
class _HeyYou extends CustomPainter {
  final bool flipped;
  const _HeyYou(this.flipped);

  @override
  void paint(Canvas c, Size size) {
    c.clipRect(Offset.zero & size);
    for (final (word, x, y) in const [
      ('hey', -14.0, 300.0),
      ('you', 60.0, 440.0),
    ]) {
      final text = TextPainter(
        text: TextSpan(
          text: word,
          style: TextStyle(
            fontFamily: _loud,
            color: flipped ? const Color(0xFFFF75B5) : const Color(0xFFC0EC1E),
            fontSize: 150,
            letterSpacing: -8,
            fontWeight: FontWeight.w900,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(
        c,
        Offset(
          x,
          y - text.computeDistanceToActualBaseline(TextBaseline.alphabetic),
        ),
      );
      text.dispose();
    }
  }

  @override
  bool shouldRepaint(_HeyYou old) => old.flipped != flipped;
}

/// The top of a friend's page: a row of tiles, of which the heights follow
/// from the friend.
class _FrontRow extends CustomPainter {
  final int seed;
  final bool flipped;
  const _FrontRow(this.seed, this.flipped);

  @override
  void paint(Canvas c, Size size) {
    c.clipRect(Offset.zero & size);
    c.drawColor(flipped ? _pink : _raised, BlendMode.src);
    final colours = flipped
        ? const [_lime, _violet, _orange, _deep]
        : const [_lime, _violet, _pink, _orange];
    const n = 7;
    final w = size.width / n;
    var r = seed;
    for (var i = 0; i < n; i++) {
      r = (r * 1103515245 + 12345) & 0x7fffffff;
      // Low enough to stay under the status bar.
      final top = size.height * (.42 + (r >> 8) % 30 / 100);
      c.drawRRect(
        RRect.fromLTRBR(
          i * w + 3,
          top,
          (i + 1) * w - 3,
          size.height + 30,
          Radius.circular(w * .32),
        ),
        Paint()..color = colours[(seed + i) % colours.length],
      );
    }
  }

  @override
  bool shouldRepaint(_FrontRow old) =>
      old.seed != seed || old.flipped != flipped;
}

/// A nudge: a heart on a tile.
class _Heart extends CustomPainter {
  final Color back, heart;
  const _Heart(this.back, this.heart);

  @override
  void paint(Canvas c, Size size) {
    final s = size.width;
    c.drawRRect(
      RRect.fromLTRBR(s * .08, 0, s * .92, s, Radius.circular(s * .3)),
      Paint()..color = back,
    );
    c.drawPath(
      lineHeart(Rect.fromLTRB(s * .23, s * .27, s * .77, s * .76)),
      Paint()..color = heart,
    );
  }

  @override
  bool shouldRepaint(_Heart old) => old.back != back;
}
