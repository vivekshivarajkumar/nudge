import 'dart:math';

import 'package:flutter/material.dart';

import 'tones.dart';

/// Characters that fall down the screen. JetBrains Mono has no Japanese, so
/// they are drawn here: each stroke is a row of points, x then y, from 0 to 9.
const _signs = [
  '0191,9154,533719', '805315,5359', '5052,1512928549', '1181,5158,0898', //
  '0393,6069,6318', '03938969,504519', '0282,0595,4069', '3014,22827639',
  '3015,2393,636639', '1181,8189,1888', '0393,2026,707539', '1132,0425,196893',
  '11816519,6599', '3015,22827639,3557', '7021,0494,515629',
  '1123,4153,916639', '1181,0494,545629', '3039,3376', '0393,505529',
  '1272,0898', '4151,138318,5559,6688', '11817519,3479', '3118,6198',
  '101898,1482', '11817639', '053298', '0393,5059,2518,7598', '019146,3468',
  '2173,2576,1789', '401888,6598', '805609,2377', '1181,0595,414898',
  '049275,3059', '1171,7178,0898', '1181,8189,1585,1989', '2171,04947639',
  '2026,707539', '303509,606895', '202895', '1181881811', '1411918539',
  '2171792921', '225059', '117175151979', '11717919,1575', '601696,6069',
  '711115757919', '711119797515', '118139', '1171791911,1575', '7971111575',
  '1383,1787', '5258,2585', '5258,2387,8327',
];

/// The same as lines, about 10 by 11, to put anywhere.
final signs = [for (final sign in _signs) _lines(sign)];

Path _lines(String sign) {
  final p = Path();
  for (final stroke in sign.split(',')) {
    for (var i = 0; i < stroke.length; i += 2) {
      final x = int.parse(stroke[i]) * 1.15;
      final y = int.parse(stroke[i + 1]) * 1.2;
      i == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
    }
  }
  return p;
}

/// Columns of [signs] down to [depth], under everything on a header.
class Rain extends CustomPainter {
  final Tones tones;
  final double depth;
  final int seed;

  /// Nothing falls here: words stand on it.
  final Rect? clear;

  /// How bright, from 0 to 1. Faint behind a header.
  final double light;
  const Rain(
    this.tones, {
    required this.depth,
    this.seed = 5,
    this.clear,
    this.light = .32,
  });

  static const _steps = 6;

  /// The strokes by brightness, the heads last. Made once for every size.
  static final _made = <(double, double, int, Rect?), List<Path>>{};

  List<Path> _fall(double width) {
    final r = Random(seed);
    final paths = [for (var i = 0; i <= _steps; i++) Path()];
    for (var x = 6.0; x < width; x += 15) {
      final head = 20 + r.nextDouble() * (depth + 40);
      final long = 6 + r.nextInt(9);
      for (var k = 0; k < long; k++) {
        final y = head - k * 16, sign = signs[r.nextInt(signs.length)];
        if (y < 0 || y > depth) continue;
        if (clear?.overlaps(Rect.fromLTWH(x, y - 12, 12, 13)) ?? false) {
          continue;
        }
        final p = paths[k == 0 ? _steps : (_steps * (1 - k / long)).floor()];
        p.addPath(sign, Offset(x, y - 11));
      }
    }
    return paths;
  }

  @override
  void paint(Canvas c, Size size) {
    c.drawRect(Offset.zero & size, Paint()..color = tones.back);
    if (depth <= 0) return;
    if (_made.length > 24) _made.clear();
    final paths = _made[(size.width, depth, seed, clear)] ??= _fall(size.width);
    c.save();
    c.clipRect(Offset.zero & size);
    for (final (i, p) in paths.indexed) {
      c.drawPath(
        p,
        Paint()
          ..color = i == _steps
              ? tones.bright.withValues(alpha: min(1, light * 1.4))
              : tones.rain.withValues(alpha: light * (.3 + .8 * i / _steps))
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
    }
    c.restore();
  }

  @override
  bool shouldRepaint(Rain old) =>
      old.tones != tones ||
      old.depth != depth ||
      old.seed != seed ||
      old.clear != clear ||
      old.light != light;
}
