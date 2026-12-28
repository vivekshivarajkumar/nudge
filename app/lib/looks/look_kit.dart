import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../faces/creature.dart';
import '../faces/face.dart';
import '../faces/photo.dart';
import '../stickers/sticker_data.dart';
import '../widgets/cute_icons.dart';
import '../widgets/nudge_orb.dart';
import 'bubble/bubble.dart';

/// Who a look is for. The chooser shows them in this order.
enum LookGroup {
  couples('Couples'),
  work('Work'),
  hackers('Hackers'),
  college('College'),
  social('Social');

  final String label;
  const LookGroup(this.label);
}

/// The three tabs. They share one page behind them.
enum LookPlace { chats, stickers, profile }

/// How the mark beside "Nudge" feels. It is the door to hidden chats, so every
/// look shows [waiting] clearly: hidden news is there.
class MarkMood {
  final bool waiting;

  /// Counts up while [waiting], to change colours with.
  final int step;

  /// Somebody wrote just now.
  final bool happy;

  /// 0 closed, 1 while the pattern or hidden mode is open.
  final double open;
  const MarkMood({
    this.waiting = false,
    this.step = 0,
    this.happy = false,
    this.open = 0,
  });
}

class HomeTab {
  final Cute icon;
  final String label;
  final int badge;
  const HomeTab(this.icon, this.label, {this.badge = 0});
}

/// Somebody to draw a picture of.
class Person {
  final String face, name;

  /// Something new from them, in the chat list.
  final bool fresh;
  const Person(this.face, this.name, {this.fresh = false});

  String get initial =>
      name.trim().isEmpty ? '?' : name.trim().characters.first.toUpperCase();

  /// Always the same for a name. Use it to pick one of a look's colours.
  int get tint => name.codeUnits.fold(7, (a, c) => (a * 31 + c) & 0xffffff);

  /// Their own photo, creature or sticker, [size] wide and high. Null when they only have
  /// one of the built-in characters: draw [initial] then. Those belong to
  /// Bubble alone.
  Widget? picture(double size) {
    if (PhotoRef.parse(face) case final photo?) {
      return PhotoView(photo, size: size, round: false);
    }
    if (creatureOf(face) case (final creature, final color)?) {
      return ColoredBox(
        color: color,
        child: CreatureView(creature, size: size),
      );
    }
    return !isFace(face) || isAvatar(face)
        ? null
        : isSticker(faceBase(face))
        ? Face(face, size: size)
        : null;
  }
}

/// Everything a look must have. There is one file per look, and nothing here
/// has a default: add a part, and the build names every look that lacks it.
///
/// Read README.md in this folder before you add a look or a part.
abstract class LookKit {
  const LookKit();

  // ── Who it is ────────────────────────────────────────────────────────────

  /// The name of its folder. A look and its opposite share it.
  String get family;

  /// The opposite of the first look of this [family]: the same shapes, icons
  /// and lettering, with light and dark changed around.
  bool get flipped;

  /// Saved on phones. Never change it.
  String get id => flipped ? '$family-flip' : family;
  String get name;
  LookGroup get group;

  /// Colours to choose from inside this look. Empty for most.
  List<Look> get colours;

  /// Its colours. [colour] is one of [colours], or anything when there are none.
  Skin skin(Look colour);

  /// Behind the cards of the chooser.
  Color get room;

  // ── Lettering ────────────────────────────────────────────────────────────

  /// For everything that sets no other. Null is the phone's own.
  String? get font;

  /// Its name in the chooser. The colour is set for you.
  TextStyle get nameStyle;

  /// Titles of screens, and your name on Profile.
  TextStyle heading(Skin s, double size);
  TextStyle rowTitle(Skin s);
  TextStyle rowNote(Skin s);
  TextStyle rowTime(Skin s);

  /// What people write to each other.
  TextStyle message(Skin s, {required bool mine});

  /// A name in the chat list. Add to it, but never change its letters: people
  /// must be able to spot a copied name.
  String rowName(String name);

  // ── Shapes ───────────────────────────────────────────────────────────────

  /// Draws on a 24 by 24 grid. Every [Cute] must come out.
  void icon(Canvas c, Cute icon, Color ink, Color accent, bool filled);

  /// Turns today's corner into this look's: 0 for square looks.
  double corner(double usual);

  /// The edge of a box that has the corner [usual] in Bubble: [raised] for
  /// dialogs and for buttons on the coloured page, otherwise for cards.
  OutlinedBorder edge(Skin s, double usual, {required bool raised});

  /// Filled buttons everywhere. Null keeps Material's pill.
  ButtonStyle? button(Skin s);

  /// Buttons on the coloured header, and the icon in them.
  ButtonStyle headerButton(Skin s);
  Color headerInk(Skin s);

  /// Small buttons on the page, such as Share.
  ButtonStyle sideButton(Skin s);

  // ── Home ─────────────────────────────────────────────────────────────────

  /// Behind the whole screen, under the status bar and the tabs too.
  /// [busy] while something is drawn on the page itself, as the pattern lock is.
  Widget page(
    BuildContext context, {
    required LookPlace place,
    required bool busy,
    required Widget child,
  });

  /// The logo beside the name. A tap opens hidden chats.
  Widget mark(BuildContext context, MarkMood mood, double size);
  Widget wordmark(BuildContext context, double width);

  /// What the chats, packs or settings lie on. [title] is for looks with a
  /// title bar. Clips its [child].
  Widget sheet(
    BuildContext context, {
    required String title,
    required Widget child,
  });

  /// Around one chat, or the invite when [index] is -1.
  Widget row(
    BuildContext context, {
    required int index,
    required bool last,
    required Widget child,
  });
  Widget picture(BuildContext context, Person person, double size);

  /// In place of a picture beside "Invite your people", and with another
  /// [icon] in the row above it.
  Widget inviteMark(BuildContext context, double size, {Widget? icon});
  Widget badge(BuildContext context, int count);

  /// The wide picture at the top of a friend's page, which fills its box. The
  /// same [seed] always gives the same picture.
  Widget cover(BuildContext context, String seed);

  /// Whether [cover] is dark, for the clock and battery on it.
  bool get darkCover;

  /// Put every tab in a [TabTap].
  Widget tabBar(
    BuildContext context, {
    required List<HomeTab> tabs,
    required int on,
    required ValueChanged<int> onTap,
  });

  // ── In a chat ────────────────────────────────────────────────────────────

  /// Behind a whole chat: header, messages and message box.
  Widget chatPage(BuildContext context, Widget child);

  /// Around the back button, name and actions. Keep out of the status bar.
  Widget chatHeader(BuildContext context, Widget child);

  /// Around the scrolling messages. [wall] is the wallpaper Bubble draws.
  Widget chatWall(
    BuildContext context, {
    required List<Color> wall,
    required CustomPainter? art,
    required Widget child,
  });

  /// Around text and voice messages, padding included.
  Widget bubble(
    BuildContext context, {
    required bool mine,
    required Widget child,
  });
  Widget reaction(BuildContext context, Widget child);

  /// The heart of a nudge, [size] wide and high.
  Widget nudge(
    BuildContext context, {
    required bool mine,
    required double size,
  });

  /// One small heart around [at], about [r] in each direction.
  void heart(Canvas c, Offset at, double r, Color color);

  /// Hearts jump out of a message, which is in the middle of [size], a square
  /// of 180. [t] goes from 0 to 1 in 1.25 seconds. Draw nothing at 0 and at 1.
  void burst(Canvas c, Size size, double t);

  /// Hearts all over the chat when a nudge fight ends. [t] goes from 0 to 1 in
  /// 3.2 seconds. Draw nothing at 0 and at 1. No `saveLayer` per heart.
  void shower(Canvas c, Size size, double t);

  /// What moves while a friend is typing, about 34 wide and 14 high. [clock]
  /// goes round every 1.1 seconds.
  Widget typing(BuildContext context, Animation<double> clock);

  /// A switch in a list of settings, 52 by 32. [ToggleRow] takes the taps.
  Widget toggle(BuildContext context, {required bool on});

  /// Opens the stickers, and the icon in it.
  ButtonStyle stickerButton(Skin s);
  Color stickerInk(Skin s);

  /// Around the message box itself.
  Widget field(BuildContext context, Widget child);
}

/// A setting that is on or off, with the switch of the look.
class ToggleRow extends StatelessWidget {
  final Widget leading, title;
  final Widget? subtitle;
  final bool value;
  final EdgeInsetsGeometry? padding;
  final ValueChanged<bool>? onChanged;
  const ToggleRow({
    super.key,
    required this.leading,
    required this.title,
    this.subtitle,
    required this.value,
    this.padding,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      toggled: value,
      child: ListTile(
        contentPadding: padding,
        leading: leading,
        title: title,
        subtitle: subtitle,
        enabled: onChanged != null,
        trailing: ExcludeSemantics(
          child: IgnorePointer(
            child: context.skin.kit.toggle(context, on: value),
          ),
        ),
        onTap: () => onChanged?.call(!value),
      ),
    ),
  );
}

/// One of the characters in Bubble, the look's own mark everywhere else.
class LookFigure extends StatelessWidget {
  final double size;
  final Orb orb;
  final OrbMood mood;
  final double gaze;
  const LookFigure({
    super.key,
    required this.size,
    this.orb = Orb.aqua,
    this.mood = OrbMood.calm,
    this.gaze = 1,
  });

  @override
  Widget build(BuildContext context) => context.skin.kit is BubbleKit
      ? NudgeOrb(size: size, orb: orb, mood: mood, gaze: gaze)
      : ExcludeSemantics(
          child: context.skin.kit.mark(context, const MarkMood(), size),
        );
}

/// Makes a tab out of what a look draws: tap, size and what is read aloud.
class TabTap extends StatelessWidget {
  final HomeTab tab;
  final bool on;
  final VoidCallback onTap;
  final Widget child;
  const TabTap({
    super.key,
    required this.tab,
    required this.on,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: on,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: child,
      ),
    ),
  );
}
