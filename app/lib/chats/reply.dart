import '../stickers/added.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/alerts.dart';
import '../core/models.dart';
import '../core/haptics.dart';
import '../core/theme.dart';
import '../emoji/emoji_view.dart';
import '../stickers/sticker_view.dart';

/// Swipe a message to the right to answer it.
class SwipeToReply extends StatefulWidget {
  final VoidCallback? onReply;
  final Widget child;
  const SwipeToReply({super.key, required this.onReply, required this.child});
  @override
  State<SwipeToReply> createState() => _SwipeToReplyState();
}

class _SwipeToReplyState extends State<SwipeToReply> {
  static const _far = 56.0;
  var _x = 0.0, _held = false;

  void _move(DragUpdateDetails d) {
    final x = (_x + d.delta.dx).clamp(0.0, _far + 14);
    if (_x < _far && x >= _far) Haptics.play(Haptic.tick);
    setState(() {
      _held = true;
      _x = x;
    });
  }

  void _end({bool reply = true}) {
    if (reply && _x >= _far) widget.onReply!();
    setState(() {
      _held = false;
      _x = 0;
    });
  }

  @override
  Widget build(BuildContext context) => widget.onReply == null
      ? widget.child
      : GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragUpdate: _move,
          onHorizontalDragEnd: (_) => _end(),
          onHorizontalDragCancel: () => _end(reply: false),
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              Opacity(
                opacity: (_x / _far).clamp(0, 1),
                child: Icon(
                  Icons.reply_rounded,
                  color: context.skin.accent,
                  size: 28,
                ),
              ),
              AnimatedContainer(
                duration: Duration(milliseconds: _held ? 0 : 180),
                curve: Curves.easeOut,
                transform: Matrix4.translationValues(_x, 0, 0),
                child: widget.child,
              ),
            ],
          ),
        );
}

/// The message being answered, small. Only its id travels, so each phone shows
/// its own copy and nobody can put words in your mouth.
class Quote extends StatelessWidget {
  final Message? message;
  final Chat chat;

  /// Sits inside one of your own coloured bubbles.
  final bool onColor;
  const Quote(
    this.message,
    this.chat, {
    super.key,
    this.onColor = false,
    this.onTap,
  });

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = _content(context);
    if (onTap == null) return content;
    return Semantics(
      button: true,
      label: 'Show original message',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: content,
      ),
    );
  }

  Widget _content(BuildContext context) {
    final skin = context.skin, m = message;
    final ink = onColor ? skin.onStrong : skin.ink;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 7),
      decoration: BoxDecoration(
        color: onColor
            ? skin.onStrong.withValues(alpha: .2)
            : Color.alphaBlend(skin.ink.withValues(alpha: .07), skin.card),
        borderRadius: skin.round(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (m != null)
                  Text(
                    chat.author(m),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: onColor ? skin.onStrong : skin.accent,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                Text.rich(
                  TextSpan(
                    children: emojiSpans(switch (m?.kind) {
                      null => 'This message was deleted',
                      _ when m?.blurred == true => 'Blurred message',
                      MsgKind.nudge => 'Heart nudge',
                      MsgKind.sticker => 'Sticker',
                      _ => Alerts.describe(m!),
                    }, 18),
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: ink, fontSize: 14),
                ),
              ],
            ),
          ),
          if (m?.kind == MsgKind.added && !m!.blurred) ...[
            const SizedBox(width: 10),
            AddedSticker(m.body, size: 40),
          ],
          if (m?.kind == MsgKind.sticker && !m!.blurred) ...[
            const SizedBox(width: 10),
            StickerView(m.body, size: 40),
          ],
        ],
      ),
    );
  }
}
