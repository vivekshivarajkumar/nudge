// Renders drawing functions to a PNG so they can be looked at.
// flutter test --no-pub tool/render_NAME_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// One row per drawing, one column per moment of its loop.
Future<void> renderSheet(
  String path,
  List<void Function(Canvas, double)> art, {
  double cell = 260,
  List<double> times = const [0, .2, .45, .7],
  Color background = const Color(0xFFF3E3E8),
}) async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  final w = cell * times.length, h = cell * art.length;
  c.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = background);
  for (final (row, draw) in art.indexed) {
    for (final (col, t) in times.indexed) {
      c.save();
      c.translate(col * cell, row * cell);
      c.scale(cell / 100);
      draw(c, t);
      c.restore();
    }
  }
  final image = await rec.endRecording().toImage(w.round(), h.round());
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  test('helper only', () {});
}
