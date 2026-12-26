import '../widgets/dusk_sky.dart';

import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/store.dart';
import '../core/theme.dart';
import 'theme_art.dart';

/// App themes, on the page behind the lowered card. The one in the middle is
/// yours: swipe, and the page takes its colours.
class LookPicker extends StatefulWidget {
  /// Marks the middle, where a new theme flows out of.
  final GlobalKey middle;
  const LookPicker({super.key, required this.middle});

  @override
  State<LookPicker> createState() => _LookPickerState();
}

class _LookPickerState extends State<LookPicker> {
  static const _slot = 70.0;
  late final _store = StoreScope.read(context);
  late int _at = max(
    0,
    shownLooks.indexOf(looks[_store.profile.look % looks.length]),
  );
  PageController? _pages;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final part = _slot / MediaQuery.sizeOf(context).width;
    if (_pages?.viewportFraction == part) return;
    _pages?.dispose();
    _pages = PageController(initialPage: _at, viewportFraction: part);
  }

  @override
  void dispose() {
    _pages!.dispose();
    super.dispose();
  }

  void _go(int i) => _pages!.animateToPage(
    i,
    duration: const Duration(milliseconds: 320),
    curve: Curves.easeOutCubic,
  );

  /// Wherever the swipe ends, the nearest one slides to the middle and is used.
  bool _ended(ScrollEndNotification n) {
    final page = _pages!.page!, near = page.round();
    if ((page - near).abs() > .01) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _go(near);
      });
      return true;
    }
    final look = looks.indexOf(shownLooks[near]);
    if (look != _store.profile.look) {
      _store.saveProfile((p) => p.look = look);
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.end,
    children: [
      // All of the page can be swiped, not only the row of marks.
      Expanded(
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            SizedBox.square(key: widget.middle, dimension: 84),
            NotificationListener<ScrollEndNotification>(
              onNotification: _ended,
              child: PageView.builder(
                controller: _pages,
                pageSnapping: false,
                physics: const BouncingScrollPhysics(),
                itemCount: shownLooks.length,
                onPageChanged: (i) {
                  Haptics.play(Haptic.tick);
                  setState(() => _at = i);
                },
                itemBuilder: (_, i) => Align(
                  alignment: Alignment.bottomCenter,
                  child: SizedBox(
                    height: 84,
                    child: Semantics(
                      container: true,
                      button: true,
                      selected: i == _at,
                      label: shownLooks[i].name,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () => _go(i),
                        child: AnimatedBuilder(
                          animation: _pages!,
                          builder: (_, _) {
                            final p = _pages!;
                            final page = p.position.hasContentDimensions
                                ? p.page!
                                : _at.toDouble();
                            final near = 1 - (page - i).abs().clamp(0.0, 1.0);
                            return _Button(shownLooks[i], near);
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 6),
      SizedBox(
        height: 24,
        child: ExcludeSemantics(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 160),
            child: Text(
              shownLooks[_at].name,
              key: ValueKey(_at),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 22),
    ],
  );
}

class _Button extends StatelessWidget {
  final Look look;

  /// 1 in the middle, 0 for the others.
  final double near;
  const _Button(this.look, this.near);

  @override
  Widget build(BuildContext context) => Center(
    child: OverflowBox(
      maxWidth: 80,
      maxHeight: 80,
      child: Container(
        width: 52 + 24 * near,
        height: 52 + 24 * near,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              for (final c in look.page) Color.lerp(c, Colors.white, near)!,
            ],
          ),
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: .2 * near),
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: CustomPaint(painter: SymbolPainter(look, faint: 1 - near)),
      ),
    ),
  );
}

/// The switch above the themes.
class NightSwitch extends StatelessWidget {
  const NightSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    return SizedBox(
      height: 56,
      child: MergeSemantics(
        child: Row(
          children: [
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Auto night',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Dark from 8 pm to 6 am',
                    style: TextStyle(color: Color(0xE6FFFFFF), fontSize: 14),
                  ),
                ],
              ),
            ),
            Switch(
              value: store.profile.autoNight,
              activeThumbColor: store.skin.strong,
              activeTrackColor: Colors.white,
              inactiveThumbColor: Colors.white,
              inactiveTrackColor: const Color(0x33FFFFFF),
              trackOutlineColor: const WidgetStatePropertyAll(Colors.white),
              onChanged: (v) => store.saveProfile((p) => p.autoNight = v),
            ),
          ],
        ),
      ),
    );
  }
}

/// The coloured page, with the symbol of its theme drawn faintly all over.
/// While the themes are out, a new one flows from [from] over the old.
class LookPage extends StatefulWidget {
  final List<Color> colors;
  final Look look;
  final bool open;
  final GlobalKey? from;
  final Widget child;

  /// Without the drawings, for hidden mode.
  final bool plain, planet;
  const LookPage({
    super.key,
    required this.colors,
    required this.look,
    this.open = false,
    this.from,
    this.plain = false,
    this.planet = false,
    required this.child,
  });

  @override
  State<LookPage> createState() => _LookPageState();
}

class _LookPageState extends State<LookPage>
    with SingleTickerProviderStateMixin {
  late final _flow = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 620),
  );
  late (List<Color>, Look) _old = (widget.colors, widget.look);
  Offset _from = Offset.zero;

  @override
  void didUpdateWidget(LookPage was) {
    super.didUpdateWidget(was);
    final same =
        was.colors[0] == widget.colors[0] && was.colors[1] == widget.colors[1];
    if (same) return;
    final spot = widget.from?.currentContext?.findRenderObject();
    final here = context.findRenderObject();
    if (!widget.open ||
        MediaQuery.disableAnimationsOf(context) ||
        spot is! RenderBox ||
        here is! RenderBox) {
      _flow.value = 1;
      return;
    }
    _old = (was.colors, was.look);
    _from = here.globalToLocal(
      spot.localToGlobal(spot.size.center(Offset.zero)),
    );
    _flow.forward(from: 0);
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _PagePainter(
      _old,
      (widget.colors, widget.look),
      _from,
      _flow,
      widget.plain,
      widget.planet,
    ),
    child: widget.child,
  );
}

class _PagePainter extends CustomPainter {
  final (List<Color>, Look) old, now;
  final Offset from;
  final Animation<double> flow;
  final bool plain, planet;
  _PagePainter(
    this.old,
    this.now,
    this.from,
    this.flow,
    this.plain,
    this.planet,
  ) : super(repaint: flow);

  void _page(Canvas canvas, Rect all, (List<Color>, Look) page) {
    if (page.$2 == dusk && !plain) {
      DuskSky(
        night: page.$1.first != dusk.top,
        planet: planet,
      ).paint(canvas, all.size);
      return;
    }
    final horizontal = page.$2 == breeze && !plain;
    canvas.drawRect(
      all,
      Paint()
        ..shader = LinearGradient(
          begin: horizontal ? Alignment.centerLeft : Alignment.topCenter,
          end: horizontal ? Alignment.centerRight : Alignment.bottomCenter,
          colors: page.$1,
        ).createShader(all),
    );
    if (!plain && page.$2 != breeze) {
      paintSymbols(canvas, all.size, page.$2, .13);
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size;
    if (flow.value == 1) return _page(canvas, all, now);
    _page(canvas, all, old);
    final t = Curves.easeOutCubic.transform(flow.value);
    final far = [
      all.topLeft,
      all.topRight,
      all.bottomLeft,
      all.bottomRight,
    ].map((c) => (c - from).distance).reduce(max);
    const soft = 90.0;
    final r = ui.lerpDouble(38, far + soft, t)!;
    canvas.saveLayer(all, Paint());
    _page(canvas, all, now);
    canvas.drawRect(
      all,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.radial(
          from,
          r,
          const [Colors.black, Colors.black, Colors.transparent],
          [0, max(0, 1 - soft / r), 1],
        ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PagePainter o) =>
      o.planet != planet ||
      o.plain != plain ||
      o.now != now ||
      o.old != old ||
      o.from != from;
}
