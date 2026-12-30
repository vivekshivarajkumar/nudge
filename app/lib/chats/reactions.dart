import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/haptics.dart';
import '../core/theme.dart';
import '../emoji/emoji_art.dart';
import '../emoji/emoji_view.dart';
import '../looks/bubble/bubble.dart';
import '../looks/look_kit.dart';
import '../stickers/emoji_page.dart';

/// Use the same Love heart on the chooser, on the message and in the preview.
Widget reactionIcon(
  BuildContext context,
  String emoji,
  double size, {
  bool play = false,
}) {
  final kit = context.skin.kit;
  final love = NudgeEmoji.of(emoji) == NudgeEmoji.love;
  if (love && kit is! BubbleKit) {
    return Semantics(
      label: NudgeEmoji.love.label,
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: kit.nudge(
            context,
            mine: kit.group != LookGroup.retro,
            size: size * .8,
          ),
        ),
      ),
    );
  }
  // In Bubble the character acts out every quick reaction, Love included.
  return EmojiView(emoji, size: size, play: play, kylo: kit is BubbleKit);
}

/// Five, and yours in place of the last when it is another one.
List<String> _quick(String? mine) {
  final five = [for (final e in NudgeEmoji.quick) e.text];
  return mine == null || five.contains(mine) ? five : [...five.take(4), mine];
}

/// One line under the reactions.
class MessageAction {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const MessageAction(this.icon, this.label, this.onTap);
}

/// Pops up on a pressed message and stays on it: [message] says where it is
/// now, as it moves when the keyboard closes. [onReact] gets an emoji, or
/// an empty text to take [mine] back. Null leaves the emojis out.
Future<void> showReactions(
  BuildContext context, {
  required Rect? Function() message,
  required bool right,
  required String? mine,
  required ValueChanged<String>? onReact,
  required List<MessageAction> actions,
}) {
  Haptics.play(Haptic.tick);
  final theme = Theme.of(context);
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    // An open keyboard stays, so the message does not move away.
    requestFocus: false,
    barrierColor: const Color(0x59000000),
    transitionDuration: const Duration(milliseconds: 160),
    pageBuilder: (dialog, _, _) => Theme(
      data: theme,
      child: _Popup(message, right, mine, onReact, actions),
    ),
  );
}

class _Popup extends StatefulWidget {
  final Rect? Function() where;
  final bool right;
  final String? mine;
  final ValueChanged<String>? onReact;
  final List<MessageAction> actions;
  const _Popup(this.where, this.right, this.mine, this.onReact, this.actions);

  static const _bar = 60.0, _row = 50.0;

  @override
  State<_Popup> createState() => _PopupState();
}

class _PopupState extends State<_Popup> with SingleTickerProviderStateMixin {
  static const _bar = _Popup._bar, _row = _Popup._row;
  bool get right => widget.right;
  String? get mine => widget.mine;
  ValueChanged<String>? get onReact => widget.onReact;
  List<MessageAction> get actions => widget.actions;

  late var message = widget.where() ?? Rect.zero;
  late final Ticker _follow = createTicker((_) {
    final now = widget.where();
    if (now != null && now != message) setState(() => message = now);
  })..start();

  @override
  void initState() {
    super.initState();
    _follow;
  }

  @override
  void dispose() {
    _follow.dispose();
    super.dispose();
  }

  void _choose(BuildContext context, String e) {
    Haptics.play(Haptic.tap);
    Navigator.pop(context);
    onReact!(e == mine ? '' : e);
  }

  Future<void> _more(BuildContext context) async {
    final e = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SizedBox(
          height: 340,
          child: EmojiPage(onPick: (e) => Navigator.pop(sheet, e)),
        ),
      ),
    );
    if (e != null && context.mounted) _choose(context, e);
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final size = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final menu = actions.length * _row + 12;
    final high = safe.top + 8, bar = onReact == null ? 0.0 : _bar + 8;
    final keys = MediaQuery.viewInsetsOf(context).bottom;
    final low = size.height - max(safe.bottom, keys) - 12;
    // The emojis sit right on the message and the menu is below it. Near the
    // bottom the menu goes above the emojis, never between them and the message.
    var below = message.bottom + 10;
    var top = message.top - bar;
    if (below + menu > low) {
      final above = top - 8 - menu;
      if (above >= high) {
        below = above;
      } else {
        below = low - menu;
        top = min(top, below - bar);
      }
    }
    top = max(high, top);
    return Stack(
      children: [
        if (onReact != null)
          Positioned(
            top: top,
            left: right ? null : 12,
            right: right ? 12 : null,
            child: _Pop(
              from: right ? Alignment.bottomRight : Alignment.bottomLeft,
              child: Material(
                color: skin.isLight ? Colors.white : skin.card,
                elevation: 8,
                shadowColor: const Color(0x66000000),
                shape: context.skin.pill(56),
                clipBehavior: Clip.none,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    children: [
                      for (final (i, e) in _quick(mine).indexed)
                        _Bouncy(
                          e,
                          after: i,
                          on: e == mine,
                          onTap: () => _choose(context, e),
                        ),
                      IconButton(
                        tooltip: 'More emojis',
                        onPressed: () => _more(context),
                        style: IconButton.styleFrom(
                          backgroundColor: skin.ink.withValues(alpha: .07),
                          fixedSize: const Size.square(38),
                          minimumSize: const Size.square(38),
                          padding: EdgeInsets.zero,
                        ),
                        icon: Icon(Icons.add_rounded, color: skin.muted),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        Positioned(
          top: below,
          left: right ? null : 12,
          right: right ? 12 : null,
          width: 200,
          child: _Pop(
            from: Alignment(right ? 1 : -1, below < message.top ? 1 : -1),
            child: Material(
              color: skin.isLight ? Colors.white : skin.card,
              elevation: 8,
              shadowColor: const Color(0x66000000),
              borderRadius: context.skin.round(20),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    for (final a in actions)
                      InkWell(
                        onTap: () {
                          Navigator.pop(context);
                          a.onTap();
                        },
                        child: SizedBox(
                          height: _row,
                          child: Row(
                            children: [
                              const SizedBox(width: 18),
                              Icon(a.icon, color: skin.ink, size: 23),
                              const SizedBox(width: 14),
                              Text(
                                a.label,
                                style: TextStyle(
                                  color: skin.ink,
                                  fontSize: 16.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Grows out of the message.
class _Pop extends StatelessWidget {
  final Alignment from;
  final Widget child;
  const _Pop({required this.from, required this.child});

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder(
    tween: Tween(begin: .3, end: 1.0),
    duration: const Duration(milliseconds: 260),
    curve: Curves.easeOutBack,
    builder: (_, t, child) => Transform.scale(
      scale: t,
      alignment: from,
      child: Opacity(opacity: ((t - .3) / .5).clamp(0, 1), child: child),
    ),
    child: child,
  );
}

/// An emoji that jumps in like a bubble, one after the other, and swells
/// under the finger.
class _Bouncy extends StatefulWidget {
  final String emoji;
  final int after;
  final bool on;
  final VoidCallback onTap;
  const _Bouncy(
    this.emoji, {
    required this.after,
    required this.on,
    required this.onTap,
  });
  @override
  State<_Bouncy> createState() => _BouncyState();
}

class _BouncyState extends State<_Bouncy> {
  var _down = false;

  @override
  Widget build(BuildContext context) {
    final wait = widget.after * 45.0, all = wait + 620;
    return Semantics(
      button: true,
      selected: widget.on,
      label: 'React ${widget.emoji}',
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onTap,
        child: TweenAnimationBuilder(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: Duration(milliseconds: all.round()),
          curve: Interval(wait / all, 1, curve: const ElasticOutCurve(.55)),
          builder: (_, t, child) => Transform.translate(
            offset: Offset(0, 26 * (1 - t)),
            child: Transform.scale(scale: t.clamp(0, 2), child: child),
          ),
          child: AnimatedScale(
            scale: _down ? 1.45 : 1,
            alignment: Alignment.bottomCenter,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutBack,
            child: Container(
              width: 52,
              height: _Popup._bar - 8,
              alignment: Alignment.center,
              decoration: widget.on
                  ? BoxDecoration(
                      color: context.skin.accent.withValues(alpha: .2),
                      shape: BoxShape.circle,
                    )
                  : null,
              child: reactionIcon(context, widget.emoji, 50, play: true),
            ),
          ),
        ),
      ),
    );
  }
}

/// What stays on the corner of a message.
class ReactionChip extends StatelessWidget {
  final String? mine, theirs;

  /// Of the people in a group.
  final Iterable<String> all;
  const ReactionChip(this.mine, this.theirs, {super.key, this.all = const []});

  @override
  Widget build(BuildContext context) {
    final both = {?theirs, ...all, ?mine}.take(5);
    final n = all.length + (mine == null ? 0 : 1);
    return TweenAnimationBuilder(
      key: ValueKey('${both.join()}$n'), // jumps again when it changes
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 620),
      curve: const ElasticOutCurve(.5),
      builder: (_, t, child) =>
          Transform.scale(scale: t.clamp(0, 2), child: child),
      child: context.skin.kit.reaction(
        context,
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final e in both) reactionIcon(context, e, 27),
            if (all.isNotEmpty && n > 1)
              Padding(
                padding: const EdgeInsets.only(left: 4, right: 3),
                child: Text('$n', style: context.skin.rowNote),
              ),
          ],
        ),
      ),
    );
  }
}
