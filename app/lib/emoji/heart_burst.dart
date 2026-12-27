import 'package:flutter/material.dart';

import '../core/store.dart';
import '../core/theme.dart';
import '../looks/look_kit.dart';

/// Lies over a message and lets the hearts of the look jump out of it, when [Store.hearts] names that message.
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
        child: IgnorePointer(
          child: CustomPaint(painter: _BurstPainter(context.skin.kit, _time)),
        ),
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
  final LookKit kit;
  final Animation<double> time;
  _BurstPainter(this.kit, this.time) : super(repaint: time);

  @override
  void paint(Canvas c, Size size) => kit.burst(c, size, time.value);

  @override
  bool shouldRepaint(_BurstPainter old) => old.kit != kit;
}
