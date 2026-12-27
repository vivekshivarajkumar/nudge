import 'dart:math';

import 'package:flutter/material.dart';

import '../core/store.dart';
import 'emoji_art.dart' show paintHeart;
import 'kylo_reaction.dart';

/// Lies over a message and lets the Love reaction jump out of it, big and with
/// little hearts, when [Store.hearts] names that message.
class HeartBurst extends StatefulWidget {
  final String messageId;
  const HeartBurst(this.messageId, {super.key});
  @override
  State<HeartBurst> createState() => _HeartBurstState();
}

class _HeartBurstState extends State<HeartBurst>
    with SingleTickerProviderStateMixin {
  late final _hearts = StoreScope.read(context).hearts;
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  );

  @override
  void initState() {
    super.initState();
    _hearts.addListener(_look);
    // A new message is told to burst before it is on the screen.
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  final _above = OverlayPortalController();
  final _place = LayerLink();

  void _look() {
    final now = _hearts.value;
    if (!mounted || now == null || now.$1 != widget.messageId) return;
    if (DateTime.now().difference(now.$2).inMilliseconds.abs() > 900) return;
    if (MediaQuery.disableAnimationsOf(context)) return;
    _above.show();
    _time.forward(from: 0).whenComplete(() {
      if (mounted) _above.hide();
    });
  }

  @override
  void dispose() {
    _hearts.removeListener(_look);
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => OverlayPortal(
    controller: _above,
    // On top of everything, or the message above would cover it.
    overlayChildBuilder: (_) => Positioned(
      left: 0,
      top: 0,
      width: 180,
      height: 180,
      child: CompositedTransformFollower(
        link: _place,
        showWhenUnlinked: false,
        targetAnchor: Alignment.center,
        followerAnchor: Alignment.center,
        child: IgnorePointer(child: CustomPaint(painter: _BurstPainter(_time))),
      ),
    ),
    child: IgnorePointer(
      child: CompositedTransformTarget(
        link: _place,
        child: const SizedBox.expand(),
      ),
    ),
  );
}

class _BurstPainter extends CustomPainter {
  final Animation<double> time;
  _BurstPainter(this.time) : super(repaint: time);

  static const _colors = [
    Color(0xFFFF4D6D),
    Color(0xFFFF7EB0),
    Color(0xFFFFB3C7),
    Color(0xFFE0123F),
  ];

  @override
  void paint(Canvas c, Size size) {
    final t = time.value;
    if (t == 0 || t == 1) return;
    final fade = t < .7 ? 1.0 : (1 - t) / .3;
    c.save();
    c.translate(size.width / 2, size.height / 2);

    final out = Curves.easeOutCubic.transform(((t - .1) / .9).clamp(0, 1));
    for (var i = 0; i < 12 && t > .1; i++) {
      final a = i / 12 * 2 * pi + (i.isEven ? .2 : 0);
      final far = 52.0 + i % 3 * 17;
      // They fly out, then float up.
      final o = Offset(
        cos(a) * far * out,
        sin(a) * far * .8 * out - t * t * 34,
      );
      final r = (5.0 + i % 3 * 2.5) * min(1, out * 3);
      paintHeart(c, o, r, _colors[i % 4].withValues(alpha: fade));
    }

    final pop = const ElasticOutCurve(.5).transform((t / .6).clamp(0.0, 1.0));
    final s = pop * (t < .7 ? 1 : 1 + (t - .7) * .8);
    c.saveLayer(
      const Rect.fromLTWH(-90, -90, 180, 180),
      Paint()..color = Color.fromRGBO(0, 0, 0, fade),
    );
    c.scale(max(.01, s) * .9);
    c.translate(-58, -62); // the middle of the character
    KyloReaction.love.paint(c, t);
    c.restore();
    c.restore();
  }

  @override
  bool shouldRepaint(_BurstPainter old) => false;
}
