import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../chats/theme_art.dart' show SymbolPainter;
import '../core/haptics.dart';
import '../core/store.dart';
import '../core/theme.dart';

/// The button beside "New group": a dot of many colours. It lowers the chats
/// to show [ColourDrop]. While that is open it is an arrow up, and the only
/// way to close it.
class ColourButton extends StatelessWidget {
  final List<Look> all;
  final bool open;
  final VoidCallback onTap;
  const ColourButton(
    this.all, {
    super.key,
    required this.open,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final skin = context.skin, ink = skin.kit.headerInk(skin);
    final some = [for (final look in all.take(7)) look.page.first];
    return IconButton(
      tooltip: open ? 'Close colours' : 'Colours',
      style: skin.kit.headerButton(skin),
      onPressed: () {
        Haptics.play(Haptic.tick);
        onTap();
      },
      icon: SizedBox.square(
        dimension: 24,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: open ? ink : null,
            gradient: open
                ? null
                : SweepGradient(colors: [...some, some.first]),
            border: Border.all(color: ink, width: 2),
          ),
          child: open
              ? Icon(
                  Icons.keyboard_arrow_up_rounded,
                  size: 20,
                  color: skin.backdrop.last,
                )
              : null,
        ),
      ),
    );
  }
}

/// The colours of the look, one in the middle and its neighbours beside it,
/// on the page behind the lowered chats. Swipe, or tap a neighbour, and the
/// colour spreads over the app from the middle. See [ColourSpread].
class ColourDrop extends StatefulWidget {
  /// Room it needs above the lowered card.
  static const height = 222.0;
  final List<Look> all;
  const ColourDrop(this.all, {super.key});

  @override
  State<ColourDrop> createState() => _ColourDropState();
}

class _ColourDropState extends State<ColourDrop> {
  static const _dot = 104.0;
  final _row = GlobalKey();
  late int _on = max(0, widget.all.indexOf(StoreScope.read(context).look));
  late final _pages = PageController(initialPage: _on, viewportFraction: .36);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _pick(int i) {
    final store = StoreScope.read(context), look = widget.all[i];
    setState(() => _on = i);
    if (store.look == look) return;
    Haptics.play(Haptic.tick);
    void change() => store.saveProfile((p) => p.look = looks.indexOf(look));
    final row = _row.currentContext?.findRenderObject();
    final spread = ColourSpread.maybeOf(context);
    if (spread == null || row is! RenderBox) return change();
    spread.run(row.localToGlobal(row.size.center(Offset.zero)), change);
  }

  void _go(int i) => _pages.animateToPage(
    i,
    duration: const Duration(milliseconds: 320),
    curve: Curves.easeOutCubic,
  );

  @override
  Widget build(BuildContext context) {
    final ink = context.skin.onBackdrop, all = widget.all;
    // No box of its own: it sits on the coloured page behind the chat card.
    return SizedBox(
      height: ColourDrop.height,
      child: Column(
        children: [
          const SizedBox(height: 16),
          SizedBox(
            key: _row,
            height: _dot + 16,
            child: PageView.builder(
              controller: _pages,
              itemCount: all.length,
              onPageChanged: _pick,
              itemBuilder: (context, i) => Center(
                child: AnimatedBuilder(
                  animation: _pages,
                  builder: (context, child) {
                    final at = _pages.position.haveDimensions
                        ? _pages.page ?? _on.toDouble()
                        : _on.toDouble();
                    final away = min(1.0, (at - i).abs());
                    return Opacity(
                      opacity: 1 - .35 * away,
                      child: Transform.scale(
                        scale: 1 - .42 * away,
                        child: child,
                      ),
                    );
                  },
                  child: Semantics(
                    button: true,
                    selected: i == _on,
                    label: all[i].name,
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _go(i),
                      child: _circle(all[i], ink),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 180),
            child: Text(
              all[_on].name,
              key: ValueKey(_on),
              maxLines: 1,
              style: TextStyle(
                color: ink,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Where this colour is among the others.
          ExcludeSemantics(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < all.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _on ? 16 : 6,
                    height: 6,
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: ink.withValues(alpha: i == _on ? 1 : .4),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _circle(Look look, Color ink) => Container(
    width: _dot,
    height: _dot,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: look.page,
      ),
      border: Border.all(color: ink, width: 3),
      boxShadow: const [
        BoxShadow(color: Color(0x33000000), blurRadius: 14, spreadRadius: 1),
      ],
    ),
    child: CustomPaint(painter: SymbolPainter(look, faint: 1)),
  );
}

/// Lets a new colour spread over everything inside it, as a growing circle.
/// Home puts it around its tabs. Without one, a colour changes at once.
class ColourSpread extends StatefulWidget {
  final Widget child;
  const ColourSpread({super.key, required this.child});

  static ColourSpreadState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<ColourSpreadState>();

  @override
  State<ColourSpread> createState() => ColourSpreadState();
}

class ColourSpreadState extends State<ColourSpread>
    with SingleTickerProviderStateMixin {
  final _shot = GlobalKey();
  late final _c =
      AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 620),
      )..addStatusListener((s) {
        if (s.isCompleted) setState(_clear);
      });
  ui.Image? _before;
  var _from = Offset.zero;

  /// True while a new colour is still spreading.
  bool get spreading => _before != null;

  void _clear() {
    _before?.dispose();
    _before = null;
  }

  /// Makes the [change], and lets what it draws spread from [from], a place
  /// on the screen. The old picture is taken before the screen rebuilds.
  void run(Offset from, VoidCallback change) {
    final box = _shot.currentContext?.findRenderObject();
    ui.Image? old;
    if (!MediaQuery.disableAnimationsOf(context) &&
        box is RenderRepaintBoundary) {
      var stale = false;
      assert(() {
        stale = box.debugNeedsPaint;
        return true;
      }());
      if (!stale) {
        old = box.toImageSync(
          pixelRatio: MediaQuery.devicePixelRatioOf(context),
        );
        _from = box.globalToLocal(from);
      }
    }
    change();
    if (old == null) return;
    setState(() {
      _clear();
      _before = old;
    });
    _c.forward(from: 0);
  }

  @override
  void dispose() {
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
        // The next swipe must not have to wait for this one.
        if (_before case final image?)
          IgnorePointer(child: CustomPaint(painter: _Spread(image, _from, _c))),
      ],
    );
  }
}

/// The old picture, with a growing hole that shows the new one.
class _Spread extends CustomPainter {
  final ui.Image before;
  final Offset from;
  final Animation<double> clock;
  _Spread(this.before, this.from, this.clock) : super(repaint: clock);

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    final far = [
      all.topLeft,
      all.topRight,
      all.bottomLeft,
      all.bottomRight,
    ].map((corner) => (corner - from).distance).reduce(max);
    final r = far * Curves.easeInOutCubic.transform(clock.value);
    canvas.clipPath(
      Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(all)
        ..addOval(Rect.fromCircle(center: from, radius: r)),
    );
    canvas.drawImageRect(
      before,
      Offset.zero & Size(before.width * 1.0, before.height * 1.0),
      all,
      Paint(),
    );
  }

  @override
  bool shouldRepaint(_Spread old) => old.before != before || old.from != from;
}
