import 'dart:math';

import 'package:flutter/widgets.dart';

import '../core/models.dart';

/// Shown only for a friend whose code this phone scanned itself. Nothing a
/// friend sends can make it appear.
class VerifiedTick extends StatelessWidget {
  final double size;
  const VerifiedTick({super.key, this.size = 17});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Verified by you',
    child: CustomPaint(size: Size.square(size), painter: const _Tick()),
  );
}

/// A name with the tick right behind it, however long the name is.
class FriendName extends StatelessWidget {
  final Chat chat;
  final TextStyle? style;
  final double tick;

  /// The name as a look writes it, when that is not simply the name.
  final String? name;
  const FriendName(
    this.chat, {
    super.key,
    this.name,
    this.style,
    this.tick = 17,
  });

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: Text(
          name ?? chat.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: style,
        ),
      ),
      if (chat.verified) ...[
        SizedBox(width: tick * .28),
        VerifiedTick(size: tick),
      ],
    ],
  );
}

class _Tick extends CustomPainter {
  const _Tick();

  static final _badge = () {
    final path = Path();
    for (var i = 0; i <= 144; i++) {
      final a = i / 144 * 2 * pi, r = 45 + 4.2 * cos(a * 10);
      i == 0
          ? path.moveTo(r * cos(a), r * sin(a))
          : path.lineTo(r * cos(a), r * sin(a));
    }
    return path..close();
  }();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(size.shortestSide / 100);
    canvas.drawPath(
      _badge,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF35B4FF), Color(0xFF0A6CFF)],
        ).createShader(const Rect.fromLTRB(-50, -50, 50, 50)),
    );
    canvas.drawPath(
      Path()
        ..moveTo(-20, 2)
        ..lineTo(-6, 16)
        ..lineTo(21, -14),
      Paint()
        ..color = const Color(0xFFFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = 11,
    );
  }

  @override
  bool shouldRepaint(_Tick old) => false;
}
