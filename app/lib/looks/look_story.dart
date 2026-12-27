import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../emoji/emoji_art.dart';
import '../emoji/emoji_view.dart';
import '../widgets/common.dart';
import '../widgets/cute_icons.dart';
import 'bubble/bubble.dart';
import 'look_kit.dart';

/// What Nudge is, in one short chat: a word, an answer, a nudge that shakes the
/// chat, and a heart back. Drawn in the look of the theme around it.
class LookStory extends StatelessWidget {
  /// 0 is an empty chat, 1 the whole story.
  final Animation<double> play;
  const LookStory(this.play, {super.key});

  static (String name, String ask, String answer, String thanks, String end)
  _of(LookGroup group) => switch (group) {
    LookGroup.couples => (
      'Asha',
      'Reached home?',
      'Just now. Missed you',
      'Same. Call at 9?',
      'Yes please',
    ),
    LookGroup.work => (
      'Meera',
      'Can we move it to 4?',
      '4 works for me',
      'Perfect, thank you',
      'See you there',
    ),
    LookGroup.hackers => (
      'Kabir',
      'build is green again',
      'what was it?',
      'one missing comma',
      'classic',
    ),
    LookGroup.college => (
      'Ravi',
      'Bunking the 9 am?',
      'Already at the canteen',
      'Save me a seat',
      'Two samosas or three?',
    ),
    LookGroup.social => (
      'Divya',
      'The reel crossed 10k!!',
      'Told you!',
      'Part two tonight?',
      'Only if you are in it',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final skin = context.skin, kit = skin.kit;
    final (name, ask, answer, thanks, end) = _of(kit.group);
    double part(double from, double length) =>
        ((play.value - from) / length).clamp(0.0, 1.0);

    // Keeps its place from the start, so nothing jumps.
    Widget said(double from, bool mine, Widget child) => Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: AnimatedBuilder(
        animation: play,
        builder: (_, child) => Opacity(
          opacity: part(from, .06),
          child: Transform.scale(
            scale: .8 + .2 * Curves.easeOutBack.transform(part(from, .12)),
            alignment: mine ? Alignment.bottomRight : Alignment.bottomLeft,
            child: child,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: child,
        ),
      ),
    );
    Widget words(String text, bool mine) => kit.bubble(
      context,
      mine: mine,
      // A bubble may have other colours than the page around it.
      child: Builder(
        builder: (context) =>
            Text(text, style: kit.message(context.skin, mine: mine)),
      ),
    );

    return Material(
      color: skin.page,
      child: kit.chatPage(
        context,
        Column(
          children: [
            kit.chatHeader(
              context,
              Row(
                children: [
                  RoundButton.onColor(Cute.back, tooltip: '', onPressed: () {}),
                  const SizedBox(width: 10),
                  kit.picture(context, Person('orb-mint', name), 42),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Builder(
                      builder: (context) => Text(
                        kit.rowName(name),
                        style: kit
                            .rowTitle(context.skin)
                            .copyWith(color: context.skin.onBackdrop),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: AnimatedBuilder(
                animation: play,
                builder: (_, child) {
                  final shake = part(.44, .15);
                  return Transform.translate(
                    offset: Offset(sin(shake * pi * 6) * 5 * (1 - shake), 0),
                    child: child,
                  );
                },
                child: kit.chatWall(
                  context,
                  wall: [skin.page, skin.page],
                  art: null,
                  child: ListView(
                    reverse: true,
                    physics: const NeverScrollableScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    children: [
                      said(.88, true, words(end, true)),
                      said(
                        .64,
                        false,
                        Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: words(thanks, false),
                            ),
                            Positioned(
                              left: 12,
                              bottom: -4,
                              child: AnimatedBuilder(
                                animation: play,
                                builder: (_, child) => Transform.scale(
                                  scale: Curves.easeOutBack.transform(
                                    part(.76, .1),
                                  ),
                                  child: child,
                                ),
                                child: kit.reaction(
                                  context,
                                  EmojiView(
                                    NudgeEmoji.love.text,
                                    size: 27,
                                    kylo: kit is BubbleKit,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      said(.42, true, kit.nudge(context, mine: true, size: 74)),
                      said(.22, true, words(answer, true)),
                      said(.04, false, words(ask, false)),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 14),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () {},
                    style: kit.stickerButton(skin),
                    icon: CuteIcon(
                      Cute.sticker,
                      size: 28,
                      color: kit.stickerInk(skin),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: kit.field(
                      context,
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 12,
                        ),
                        child: Text(
                          'Message',
                          style: TextStyle(color: skin.muted, fontSize: 17),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
