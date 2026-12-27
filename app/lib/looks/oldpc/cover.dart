import 'dart:math';

import 'package:flutter/material.dart';

import 'pixels.dart';

/// Hills under a sky in big squares. The seed picks the hour and the hills.
class PixelCover extends CustomPainter {
  final String seed;

  /// How much night is mixed into it.
  final double dusk;
  const PixelCover(this.seed, this.dusk);

  // Sky from top to bottom, sun or moon, far hills, near hills.
  static const _hours = [
    [0xFF0A2A9C, 0xFF2448C8, 0xFF5A78E0, 0xFFFFFFFF, 0xFF0B7D78, 0xFF064A47],
    [0xFF4A1259, 0xFF8A1F6E, 0xFFC93A18, 0xFFFFC23C, 0xFF3A1147, 0xFF1D0A2B],
    [0xFF064A47, 0xFF0B7D78, 0xFF3FA79C, 0xFFF2F0EA, 0xFF2F6B1E, 0xFF174010],
    [0xFF04113F, 0xFF0A1F6B, 0xFF27348F, 0xFFF2F0EA, 0xFF101B4F, 0xFF050B26],
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final random = Random(
      seed.codeUnits.fold<int>(11, (a, c) => a * 31 + c & 0xffffff),
    );
    final of = _hours[random.nextInt(_hours.length)];
    // The sun or the moon stays as light as it is.
    Color color(int i) => dusk == 0 || i == 3
        ? Color(of[i])
        : Color.lerp(Color(of[i]), const Color(0xFF050920), dusk)!;
    canvas.clipRect(Offset.zero & size);
    final g = PixelGrid(canvas), s = g.wide(6);
    final across = (size.width / s).ceil(), down = (size.height / s).ceil();
    void put(int x, int y, int w, int h, Color c) =>
        g.box(x * s, y * s, (x + w) * s, (y + h) * s, c);

    // Three colours, with squares of both where they meet.
    put(0, 0, across, down, color(0));
    for (final (i, from) in [(1, down * 3 ~/ 10), (2, down * 6 ~/ 10)]) {
      put(0, from, across, down - from, color(i));
      for (var x = 0; x < across; x += 2) {
        put(x, from - 1, 1, 1, color(i));
        put(x + 1, from, 1, 1, color(i - 1));
        if (x % 4 == 0) put(x, from - 3, 1, 1, color(i));
      }
    }
    for (var i = 0; i < 14; i++) {
      put(random.nextInt(across), random.nextInt(down ~/ 3), 1, 1, color(3));
    }
    // Right of the friend's picture, away from the back button.
    final x = across * 3 ~/ 4 + random.nextInt(5);
    final y = down * 3 ~/ 10;
    put(x + 1, y, 5, 7, color(3));
    put(x, y + 1, 7, 5, color(3));

    for (final (i, base, high) in [(4, .72, 4.0), (5, .86, 3.0)]) {
      final shift = random.nextDouble() * 9, wave = 5 + random.nextDouble() * 5;
      for (var x = 0; x < across; x++) {
        final top = (down * base + sin(x / wave + shift) * high).round();
        put(x, top, 1, down - top + 1, color(i));
      }
    }
  }

  @override
  bool shouldRepaint(PixelCover old) => old.seed != seed || old.dusk != dusk;
}
