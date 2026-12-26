import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/store.dart';

/// Hidden mode opens and closes with a short fade. A new app theme flows out of
/// the place that was tapped.
class HeartReveal extends StatefulWidget {
  final Widget child;
  const HeartReveal({super.key, required this.child});

  /// Makes [change], and lets the new look flow out of [from] over the old.
  static void spread(BuildContext from, VoidCallback change) {
    final reveal = from.findAncestorStateOfType<_HeartRevealState>();
    final box = from.findRenderObject();
    if (reveal != null && box is RenderBox && box.hasSize) {
      final middle = box.localToGlobal(box.size.center(Offset.zero));
      reveal._begin(middle, box.size.shortestSide / 2);
    }
    change();
  }

  @override
  State<HeartReveal> createState() => _HeartRevealState();
}

class _HeartRevealState extends State<HeartReveal>
    with SingleTickerProviderStateMixin {
  final _shot = GlobalKey();
  late final _store = StoreScope.read(context);
  late final _c =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 850),
      )..addStatusListener((s) {
        if (s.isCompleted) setState(_clear);
      });
  ui.Image? _before;
  late bool _open = _store.hiddenOpen;

  /// Where a new theme flows from, and how big it starts. Null for the fade.
  (Offset, double)? _spot;

  void _clear() {
    _before?.dispose();
    _before = null;
  }

  @override
  void initState() {
    super.initState();
    _store.addListener(_changed);
  }

  /// Runs before the screen rebuilds, so the old look can still be captured.
  void _changed() {
    if (_open == _store.hiddenOpen) return;
    _open = _store.hiddenOpen;
    _capture(null);
  }

  void _begin(Offset at, double size) => _capture((at, size));

  void _capture((Offset, double)? spot) {
    if (MediaQuery.disableAnimationsOf(context)) return;
    final box = _shot.currentContext?.findRenderObject();
    if (box is! RenderRepaintBoundary) return;
    var stale = false;
    assert(() {
      stale = box.debugNeedsPaint;
      return true;
    }());
    if (stale) return;
    setState(() {
      _clear();
      _spot = spot;
      _before = box.toImageSync(
        pixelRatio: MediaQuery.devicePixelRatioOf(context),
      );
    });
    _c.duration = Duration(milliseconds: spot == null ? 260 : 950);
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _store.removeListener(_changed);
    _c.dispose();
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(key: _shot, child: widget.child),
        if (_before case final image?)
          AbsorbPointer(
            child: CustomPaint(
              painter: switch (_spot) {
                (final at, final r) => _Spread(image, at, r, _c),
                null => _Fade(image, _c),
              },
            ),
          ),
      ],
    );
  }
}

/// A heart centred on [o], about [r] in each direction.
Path heartPath(Offset o, double r) => Path()
  ..moveTo(o.dx, o.dy + r)
  ..cubicTo(
    o.dx - r * 1.9,
    o.dy - r * .25,
    o.dx - r * .9,
    o.dy - r * 1.35,
    o.dx,
    o.dy - r * .45,
  )
  ..cubicTo(
    o.dx + r * .9,
    o.dy - r * 1.35,
    o.dx + r * 1.9,
    o.dy - r * .25,
    o.dx,
    o.dy + r,
  )
  ..close();

/// The old look fades away, nothing more.
class _Fade extends CustomPainter {
  final ui.Image before;
  final Animation<double> clock;
  _Fade(this.before, this.clock) : super(repaint: clock);

  @override
  void paint(Canvas canvas, Size size) => canvas.drawImageRect(
    before,
    Offset.zero & Size(before.width * 1.0, before.height * 1.0),
    Offset.zero & size,
    Paint()
      ..color = Color.fromRGBO(
        0,
        0,
        0,
        1 - Curves.easeInOut.transform(clock.value),
      ),
  );

  @override
  bool shouldRepaint(_Fade old) => old.before != before;
}

/// The old look with a growing, soft-edged round hole in it. A light runs
/// along the edge.
class _Spread extends CustomPainter {
  final ui.Image before;
  final Offset at;
  final double start;
  final Animation<double> clock;
  _Spread(this.before, this.at, this.start, this.clock) : super(repaint: clock);

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final t = Curves.easeInOutSine.transform(clock.value);
    final far = [
      all.topLeft,
      all.topRight,
      all.bottomLeft,
      all.bottomRight,
    ].map((c) => (c - at).distance).reduce(max);
    // The soft edge has to leave the screen too.
    final soft = 6 + 60 * t;
    final r = ui.lerpDouble(start, far + soft, t)!;
    canvas.saveLayer(all, Paint());
    canvas.drawImageRect(
      before,
      Offset.zero & Size(before.width * 1.0, before.height * 1.0),
      all,
      Paint(),
    );
    canvas.drawRect(
      all,
      Paint()
        ..blendMode = BlendMode.dstOut
        ..shader = ui.Gradient.radial(
          at,
          r,
          const [Colors.black, Colors.black, Colors.transparent],
          [0, max(0, 1 - soft / r), 1],
        ),
    );
    canvas.restore();
    final glow = 26 + 40 * t;
    canvas.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.radial(
          at,
          r + glow / 2,
          [
            const Color(0x00FFFFFF),
            Color.fromRGBO(255, 255, 255, .38 * (1 - t)),
            const Color(0x00FFFFFF),
          ],
          [
            max(0, 1 - glow * 1.5 / (r + glow / 2)),
            1 - glow / 2 / (r + glow / 2),
            1,
          ],
        ),
    );
  }

  @override
  bool shouldRepaint(_Spread old) => old.before != before;
}
