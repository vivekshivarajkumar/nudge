import '../emoji/emoji_view.dart';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/updates.dart';
import 'cute_icons.dart';

/// Says that a new version is there, above the tabs and never over a chat.
class UpdateBar extends StatelessWidget {
  final Updates updates;
  const UpdateBar(this.updates, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (context, _) {
      final u = updates.offer, part = updates.part;
      return AnimatedSize(
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        alignment: Alignment.bottomCenter,
        child: u == null || updates.hidden
            ? const SizedBox(width: double.infinity)
            : _bar(context, u, part),
      );
    },
  );

  Widget _bar(BuildContext context, Update u, double? part) {
    final skin = context.skin, ready = updates.ready != null;
    final (title, line) = part != null
        ? ('Downloading ${(part * 100).floor()}%', 'You can keep chatting.')
        : ready
        ? (
            'Nudge ${u.version} is ready',
            'Installing takes a few seconds. Your chats stay.',
          )
        : ('Nudge ${u.version} is here', u.notes);
    return Padding(
      key: const ValueKey('update'),
      padding: const EdgeInsets.fromLTRB(12, 6, 16, 10),
      child: TweenAnimationBuilder(
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 800),
        curve: const ElasticOutCurve(.7),
        builder: (_, t, child) => Transform.scale(
          scale: t.clamp(0, 2),
          alignment: Alignment.bottomLeft,
          child: child,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SizedBox.square(
              dimension: 74,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (part != null)
                    SizedBox.square(
                      dimension: 72,
                      child: CircularProgressIndicator(
                        value: part,
                        strokeWidth: 5,
                        strokeCap: StrokeCap.round,
                        color: skin.strong,
                        backgroundColor: skin.ink.withValues(alpha: .1),
                      ),
                    ),
                  EmojiView.ours(
                    updates.problem != null
                        ? '🥺'
                        : part != null
                        ? '😋'
                        : ready
                        ? '🥳'
                        : '😊',
                    size: part == null ? 72 : 54,
                    play: true,
                  ),
                ],
              ),
            ),
            CustomPaint(size: const Size(9, 34), painter: _Tail(skin.card)),
            Expanded(
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 6, 12),
                decoration: BoxDecoration(
                  color: skin.card,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              color: skin.ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            updates.problem ?? line,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: skin.muted, fontSize: 13.5),
                          ),
                        ],
                      ),
                    ),
                    if (part == null) ...[
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: ready ? updates.install : updates.download,
                        style: FilledButton.styleFrom(
                          backgroundColor: skin.strong,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                        ),
                        child: Text(ready ? 'Install' : 'Update'),
                      ),
                      IconButton(
                        tooltip: 'Not now',
                        onPressed: updates.hide,
                        icon: CuteIcon(Cute.close, size: 18, color: skin.muted),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Joins the speech bubble to the one who is speaking.
class _Tail extends CustomPainter {
  final Color color;
  _Tail(this.color);

  @override
  void paint(Canvas c, Size size) => c.drawPath(
    Path()
      ..moveTo(size.width + 1, 0)
      ..quadraticBezierTo(size.width * .6, 10, 0, 13)
      ..quadraticBezierTo(size.width * .7, 18, size.width + 1, 18)
      ..close(),
    Paint()..color = color,
  );

  @override
  bool shouldRepaint(_Tail old) => old.color != color;
}
