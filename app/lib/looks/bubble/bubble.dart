import 'dart:math';

import '../../emoji/emoji_art.dart' show paintHeart;
import 'hearts.dart';

import 'package:flutter/material.dart';

import '../../chats/kylo_cover.dart';
import '../../chats/chat_themes.dart';
import '../../core/theme.dart';
import '../../faces/face.dart';
import '../../widgets/cute_icons.dart';
import '../../widgets/dusk_sky.dart';
import '../../widgets/nudge_orb.dart';
import '../../widgets/wordmark.dart';
import '../look_kit.dart';
import 'bubble_page.dart';

/// The first look: round, cute, with the characters.
class BubbleKit extends LookKit {
  const BubbleKit({this.flipped = false});

  @override
  String get family => 'bubble';
  @override
  final bool flipped;
  @override
  String get name => flipped ? 'Bubble dark' : 'Bubble';
  @override
  LookGroup get group => LookGroup.bubble;
  @override
  List<Look> get colours => shownLooks;
  @override
  Skin skin(Look colour) => !flipped
      ? Skin.of(colour)
      : colour == dusk
      ? _night
      : Skin(
          _night.page,
          _night.card,
          _night.ink,
          _night.muted,
          // Links and icons, light enough to read on the dark page.
          Color.lerp(colour.strong, Colors.white, .55)!,
          strong: colour.strong,
          // The page keeps its colour. What was white is dark.
          backdrop: [
            for (final c in colour.page) Color.lerp(c, Colors.black, .22)!,
          ],
          minimal: colour == breeze,
          colour: colour,
          kit: const BubbleKit(flipped: true),
        );

  /// Dusk in the dark. The other colours share its page, cards and ink.
  static const _night = Skin(
    Color(0xFF17132B),
    Color(0xFF262042),
    Color(0xFFF6F3FF),
    Color(0xFFB9B1D8),
    Color(0xFFBDA8FF),
    strong: Color(0xFF6A4BC4),
    backdrop: [Color(0xFF3B1D4E), Color(0xFF0F1738)],
    minimal: true,
    colour: dusk,
    kit: BubbleKit(flipped: true),
  );
  @override
  Color get room => const Color(0xFF2A1B4A);

  @override
  String? get font => null;
  @override
  TextStyle get nameStyle =>
      const TextStyle(fontSize: 25, fontWeight: FontWeight.w800);
  @override
  TextStyle heading(Skin s, double size) => TextStyle(
    color: s.onBackdrop,
    fontSize: size,
    letterSpacing: size * -.02,
    fontWeight: FontWeight.w800,
  );
  @override
  TextStyle rowTitle(Skin s) =>
      TextStyle(color: s.ink, fontSize: 16.5, fontWeight: FontWeight.w600);
  @override
  TextStyle rowNote(Skin s) => TextStyle(color: s.muted, fontSize: 14.5);
  @override
  TextStyle rowTime(Skin s) => TextStyle(color: s.muted, fontSize: 12.5);
  @override
  TextStyle message(Skin s, {required bool mine}) =>
      TextStyle(color: mine ? s.onStrong : s.ink, fontSize: 16.5);
  @override
  String rowName(String name) => name;

  @override
  void icon(Canvas c, Cute icon, Color ink, Color accent, bool filled) =>
      paintCute(c, icon, ink, accent, filled);
  @override
  double corner(double usual) => usual;

  @override
  OutlinedBorder edge(Skin s, double usual, {required bool raised}) =>
      s.pill(usual * 2);
  @override
  ButtonStyle? button(Skin s) => null;
  @override
  ButtonStyle headerButton(Skin s) => IconButton.styleFrom(
    fixedSize: const Size.square(44),
    backgroundColor: s.minimal ? Colors.transparent : const Color(0x33FFFFFF),
  );
  @override
  Color headerInk(Skin s) => s.onBackdrop;
  @override
  ButtonStyle sideButton(Skin s) => IconButton.styleFrom(
    fixedSize: const Size.square(44),
    backgroundColor: s.card,
  );

  @override
  Widget page(
    BuildContext context, {
    required LookPlace place,
    required bool busy,
    required Widget child,
  }) => CustomPaint(
    painter: BubblePage(
      context.skin.backdrop,
      context.skin.colour,
      planet: place == LookPlace.chats && !busy,
    ),
    child: child,
  );

  static const _colors = [
    Orb.rose,
    Orb.sunset,
    Orb.mint,
    Orb.blue,
    Orb.ember,
    Orb.aqua,
  ];

  @override
  Widget mark(BuildContext context, MarkMood mood, double size) => NudgeOrb(
    size: size,
    orb: mood.waiting ? _colors[mood.step % _colors.length] : Orb.aqua,
    mood: mood.waiting
        ? OrbMood.love
        : mood.happy
        ? OrbMood.happy
        : OrbMood.calm,
    blink: mood.open,
  );

  @override
  Widget wordmark(BuildContext context, double width) => CustomPaint(
    size: Size(width, width * 64 / 212),
    painter: const BubbleLettering(),
  );

  @override
  Widget sheet(
    BuildContext context, {
    required String title,
    required Widget child,
  }) => Material(
    color: context.skin.page,
    borderRadius: Brand.sheetCorners,
    clipBehavior: Clip.antiAlias,
    child: child,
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
            Divider(
              height: 1,
              indent: 84,
              endIndent: 16,
              color: context.skin.ink.withValues(alpha: .07),
            ),
          ],
        );

  @override
  Widget picture(BuildContext context, Person person, double size) =>
      Face(person.face, size: size);

  @override
  Widget inviteMark(BuildContext context, double size, {Widget? icon}) =>
      CircleAvatar(
        radius: size / 2,
        backgroundColor: context.skin.accent.withValues(alpha: .09),
        child:
            icon ??
            Icon(
              Icons.person_add_alt_1_rounded,
              color: context.skin.accent,
              size: 24,
            ),
      );

  @override
  Widget badge(BuildContext context, int count) => Badge.count(
    count: count,
    largeSize: 20,
    padding: const EdgeInsets.symmetric(horizontal: 7),
    textStyle: Theme.of(context).textTheme.labelMedium!
        .copyWith(fontSize: 12, fontWeight: FontWeight.w700),
    textColor: context.skin.onStrong,
    backgroundColor: context.skin.strong,
  );

  @override
  bool get darkCover => true;
  @override
  Widget cover(BuildContext context, String seed) =>
      CustomPaint(painter: KyloCover(seed));

  @override
  Widget tabBar(
    BuildContext context, {
    required List<HomeTab> tabs,
    required int on,
    required ValueChanged<int> onTap,
  }) {
    final skin = context.skin;
    return Material(
      color: skin.page,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: 4),
        child: Container(
          height: 64,
          decoration: BoxDecoration(
            color: skin.page,
            border: Border(
              top: BorderSide(color: skin.ink.withValues(alpha: .08)),
            ),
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
                    child: _tab(skin, tab, i == on),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tab(Skin skin, HomeTab tab, bool on) {
    final color = on ? skin.accent : skin.muted;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Badge.count(
          count: tab.badge,
          isLabelVisible: tab.badge > 0,
          backgroundColor: skin.strong,
          textColor: skin.onStrong,
          child: tab.icon == Cute.sticker
              ? NudgeOrb(
                  size: 26,
                  orb: Orb.sunset,
                  mood: on ? OrbMood.wink : OrbMood.happy,
                )
              : CuteIcon(
                  tab.icon,
                  size: 25,
                  filled: on,
                  color: color,
                  accent: on ? skin.accent : null,
                ),
        ),
        const SizedBox(height: 3),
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

  /// Bubble only colours the header and the messages, not the whole screen.
  @override
  Widget chatPage(BuildContext context, Widget child) => child;

  @override
  Widget chatHeader(BuildContext context, Widget child) {
    final skin = context.skin;
    return CustomPaint(
      painter: skin.isDusk ? const DuskSky(planet: false) : null,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: skin.isDusk ? null : LinearGradient(colors: skin.backdrop),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
            child: child,
          ),
        ),
      ),
    );
  }

  @override
  ChatSections get chatSections => (
    simple: 'Simple',
    everyday: 'Everyday',
    outdoors: 'Outdoors',
    festivals: 'Festivals',
    hearts: 'Hearts',
  );
  @override
  ChatTheme wallpaper(int index, Skin app) {
    final base = chatThemes[index];
    if (!flipped || base.page == null) return base;
    // Keep dark mode even under a pastel illustration.
    final tint = base.skin?.accent ?? base.page!.last;
    return ChatTheme.styled(
      base.name,
      [Color.lerp(app.page, tint, .1)!, Color.lerp(app.page, tint, .19)!],
      app,
      base.art,
      base.painter(app),
    );
  }

  @override
  Widget bubble(
    BuildContext context, {
    required bool mine,
    required Widget child,
  }) {
    final skin = context.skin;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
      decoration: BoxDecoration(
        color: mine ? skin.strong : skin.card,
        gradient: mine ? skin.actionGradient : null,
        borderRadius: BorderRadius.circular(18).copyWith(
          bottomRight: mine ? const Radius.circular(4) : null,
          bottomLeft: mine ? null : const Radius.circular(4),
        ),
      ),
      child: child,
    );
  }

  @override
  Widget reaction(BuildContext context, Widget child) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
    decoration: BoxDecoration(
      color: context.skin.isLight ? Colors.white : context.skin.card,
      borderRadius: BorderRadius.circular(16),
      boxShadow: const [
        BoxShadow(
          color: Color(0x33000000),
          blurRadius: 5,
          offset: Offset(0, 1.5),
        ),
      ],
    ),
    child: child,
  );

  @override
  Widget nudge(
    BuildContext context, {
    required bool mine,
    required double size,
  }) => HeartMark(
    size: size,
    color: mine ? context.skin.strong : const Color(0xFFFF5C8A),
    face: Colors.white,
  );

  @override
  void heart(Canvas c, Offset at, double r, Color color) =>
      paintHeart(c, at, r, color);
  @override
  void burst(Canvas c, Size size, double t) => bubbleBurst(c, size, t);
  @override
  void shower(Canvas c, Size size, double t) => bubbleShower(c, size, t);
  @override
  Widget typing(BuildContext context, Animation<double> clock) =>
      AnimatedBuilder(
        animation: clock,
        builder: (_, _) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Transform.translate(
                  offset: Offset(
                    0,
                    -6 * max(0, sin((clock.value - i * .16) * 2 * pi)),
                  ),
                  child: CircleAvatar(
                    radius: 4,
                    backgroundColor: context.skin.accent,
                  ),
                ),
              ),
          ],
        ),
      );
  @override
  Widget toggle(BuildContext context, {required bool on}) => Switch(
    value: on,
    activeTrackColor: context.skin.strong,
    activeThumbColor: context.skin.onStrong,
    onChanged: (_) {},
  );

  @override
  ButtonStyle stickerButton(Skin s) => IconButton.styleFrom(
    fixedSize: const Size.square(48),
    backgroundColor: s.strong,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  );
  @override
  Color stickerInk(Skin s) => s.onStrong;

  @override
  Widget field(BuildContext context, Widget child) => Container(
    padding: const EdgeInsets.only(left: 18, right: 4),
    decoration: BoxDecoration(
      color: context.skin.card,
      borderRadius: BorderRadius.circular(25),
    ),
    child: child,
  );
}
