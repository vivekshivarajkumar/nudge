import 'package:flutter/material.dart';

import '../../chats/theme_art.dart';
import '../../core/theme.dart';
import '../../widgets/dusk_sky.dart';

/// The coloured page, with the symbol of its colour drawn faintly all over.
class BubblePage extends CustomPainter {
  final List<Color> colors;

  /// Null in hidden mode: no drawings then.
  final Look? look;
  final bool planet;
  const BubblePage(this.colors, this.look, {this.planet = false});

  @override
  void paint(Canvas canvas, Size size) {
    final all = Offset.zero & size, look = this.look;
    if (look == dusk) return DuskSky(planet: planet).paint(canvas, size);
    final horizontal = look == breeze;
    canvas.drawRect(
      all,
      Paint()
        ..shader = LinearGradient(
          begin: horizontal ? Alignment.centerLeft : Alignment.topCenter,
          end: horizontal ? Alignment.centerRight : Alignment.bottomCenter,
          colors: colors,
        ).createShader(all),
    );
    if (look != null && !horizontal) paintSymbols(canvas, size, look, .13);
  }

  @override
  bool shouldRepaint(BubblePage o) =>
      o.planet != planet || o.look != look || o.colors[0] != colors[0];
}
