import 'package:flutter/material.dart';

import '../core/identity.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../looks/look_kit.dart';
import '../looks/bubble/bubble.dart';

typedef GroupedChat = ({Chat chat, Widget? heading, bool last});

/// Keep the pinned/recent order within each section and between equal-sized
/// sections. Null is for chats with no displayed identity, '' is the profile.
List<GroupedChat> groupedChatRows(Store store, List<Chat> visible) {
  final groups = <String?, ({SeenAs? person, List<Chat> chats, int order})>{};
  for (final chat in visible) {
    final person = store.displayedIdentity(chat)?.person;
    final group = groups[person?.localId] ??= (
      person: person,
      chats: <Chat>[],
      order: groups.length,
    );
    group.chats.add(chat);
  }
  final sections = groups.values.toList()
    ..sort((a, b) {
      final bySize = a.chats.length.compareTo(b.chats.length);
      return bySize != 0 ? bySize : a.order.compareTo(b.order);
    });
  return [
    for (final (index, section) in sections.indexed)
      for (final (i, chat) in section.chats.indexed)
        (
          chat: chat,
          heading: i == 0
              ? _Heading(section.person, section.chats.length, index)
              : null,
          last: i == section.chats.length - 1,
        ),
  ];
}

class _Heading extends StatelessWidget {
  final SeenAs? person;
  final int count, index;
  const _Heading(this.person, this.count, this.index);

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    const accents = [
      Color(0xff8d76ed),
      Color(0xff1ab69d),
      Color(0xffef8b59),
      Color(0xffd765a3),
    ];
    final color = skin.kit is BubbleKit
        ? accents[index % accents.length]
        : skin.accent;
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 18, 6),
        child: Row(
          children: [
            Container(
              width: 4,
              height: 20,
              decoration: BoxDecoration(
                color: color,
                borderRadius: skin.round(3),
              ),
            ),
            const SizedBox(width: 9),
            if (person case final p?) ...[
              skin.kit.picture(context, Person(p.face, p.name), 26),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Stack(
                alignment: AlignmentDirectional.centerStart,
                children: [
                  Divider(color: color.withValues(alpha: .28), height: 1),
                  ColoredBox(
                    color: skin.page,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 10),
                      child: Text(
                        person?.name ?? 'Other chats',
                        style: skin.rowTitle.copyWith(fontSize: 15),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Text(
              count == 1 ? '1 chat' : '$count chats',
              style: skin.rowNote.copyWith(fontSize: 12, color: skin.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class IdentityButton extends StatelessWidget {
  final bool grouped;
  final double gap;
  final VoidCallback onTap;
  const IdentityButton({
    super.key,
    required this.grouped,
    required this.gap,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final bubble = skin.kit is BubbleKit;
    return SizedBox.square(
      dimension: 50,
      child: Stack(
        alignment: Alignment.center,
        clipBehavior: Clip.none,
        children: [
          if (bubble)
            Positioned(
              left: -19,
              right: -19,
              top: 4,
              bottom: -gap - 1,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: grouped ? 1 : 0),
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 210),
                curve: Curves.easeOutCubic,
                builder: (_, amount, _) =>
                    CustomPaint(painter: _Drop(skin.page, amount)),
              ),
            ),
          IconButton(
            tooltip: grouped ? 'Show recent chats' : 'Group by identity',
            style: bubble
                ? IconButton.styleFrom(minimumSize: const Size.square(48))
                : skin.kit.headerButton(skin),
            onPressed: onTap,
            icon: Icon(
              grouped ? Icons.close_rounded : Icons.layers_outlined,
              size: 23,
              color: grouped && bubble ? skin.ink : skin.kit.headerInk(skin),
            ),
          ),
        ],
      ),
    );
  }
}

/// The shoulders meet the sheet horizontally. The crown wraps the close
/// button at its original position, without changing the header layout.
class _Drop extends CustomPainter {
  final Color color;
  final double amount;
  const _Drop(this.color, this.amount);

  @override
  void paint(Canvas canvas, Size size) {
    if (amount == 0) return;
    final h = (size.height - 1) * amount;
    canvas.translate(size.width / 2, size.height - 1);
    final path = Path()
      ..moveTo(-44, 0)
      ..cubicTo(-12, 0, -32, -h, 0, -h)
      ..cubicTo(32, -h, 12, 0, 44, 0)
      ..lineTo(44, 1)
      ..lineTo(-44, 1)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_Drop old) => old.amount != amount || old.color != color;
}
