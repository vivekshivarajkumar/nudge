import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../looks/look_kit.dart';
import '../main.dart' show ClearBars;
import '../widgets/dusk_sky.dart';
import '../widgets/wordmark.dart';

/// Nudge opens in the chosen theme: its logo lands, gets a nudge, and the name
/// joins it. Bubble has its own opening, with its friends.
class ThemeOpening extends StatelessWidget {
  static const time = Duration(milliseconds: 1700);

  final Animation<double> clock;
  const ThemeOpening(this.clock, {super.key});

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: skin.bars.clear,
      child: AnimatedBuilder(
        animation: clock,
        builder: (context, name) {
          double part(double from, double to, Curve curve) => curve.transform(
            ((clock.value - from) / (to - from)).clamp(0.0, 1.0),
          );
          // Android shows one plain colour before this, the same for everybody.
          final page = part(0, .18, Curves.easeOut);
          final land = part(.06, .32, Curves.easeOutBack);
          final nudge = part(.3, .66, Curves.linear);
          final word = part(.5, .72, Curves.easeOutCubic);
          final shake = sin(nudge * pi * 6) * (1 - nudge);
          return Material(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    for (final c in skin.backdrop)
                      Color.lerp(DuskSky.launch, c, page)!,
                  ],
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Transform.translate(
                    offset: Offset(shake * 9, -40 * word),
                    child: Transform.rotate(
                      angle: shake * .12,
                      child: Transform.scale(
                        scale: land,
                        child: skin.kit.mark(
                          context,
                          MarkMood(happy: nudge > 0 && nudge < 1),
                          96,
                        ),
                      ),
                    ),
                  ),
                  Transform.translate(
                    offset: Offset(0, 68 - 14 * word),
                    child: Opacity(opacity: word, child: name),
                  ),
                ],
              ),
            ),
          );
        },
        child: const Wordmark(width: 150),
      ),
    );
  }
}
