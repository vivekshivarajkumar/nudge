import 'package:flutter/material.dart';

import '../chats/theme_art.dart' show SymbolPainter;
import '../core/haptics.dart';
import '../core/store.dart';
import '../core/theme.dart';

/// The colours of the look that is on, in the header of Chats. A tap changes
/// the app at once; there are more than fit, so they can be swiped.
class ColourStrip extends StatefulWidget {
  final List<Look> all;
  const ColourStrip(this.all, {super.key});

  @override
  State<ColourStrip> createState() => _ColourStripState();
}

class _ColourStripState extends State<ColourStrip> {
  final _chosen = GlobalKey();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_chosen.currentContext case final c?) {
        Scrollable.ensureVisible(c, alignment: .5);
      }
    });
  }

  void _pick(Look look) {
    Haptics.play(Haptic.tick);
    StoreScope.read(context).saveProfile((p) => p.look = looks.indexOf(look));
  }

  @override
  Widget build(BuildContext context) {
    final on = StoreScope.of(context).look;
    // The edges fade, so that it shows there are more.
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (r) => const LinearGradient(
        colors: [
          Colors.transparent,
          Colors.black,
          Colors.black,
          Colors.transparent,
        ],
        stops: [0, .12, .88, 1],
      ).createShader(r),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          children: [
            for (final look in widget.all)
              Semantics(
                key: look == on ? _chosen : null,
                button: true,
                selected: look == on,
                label: look.name,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _pick(look),
                  child: SizedBox(
                    width: 40,
                    height: 48,
                    child: Center(child: _dot(look, look == on)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _dot(Look look, bool on) => AnimatedContainer(
    duration: const Duration(milliseconds: 160),
    width: on ? 34 : 28,
    height: on ? 34 : 28,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: look.page,
      ),
      border: Border.all(
        color: Colors.white.withValues(alpha: on ? 1 : .55),
        width: on ? 2.5 : 1.5,
      ),
    ),
    child: CustomPaint(painter: SymbolPainter(look, faint: 1)),
  );
}
