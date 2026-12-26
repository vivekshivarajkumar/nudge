// flutter test --no-pub tool/render_everyday_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/stickers/art/everyday_art.dart';

import 'render_art_test.dart' show renderSheet;

const _out = 'build/art';

void main() {
  Directory('build/art').createSync(recursive: true);
  final art = everydayArt.values.toList();
  test('sheets', () async {
    await renderSheet('$_out/everyday_a.png', art.sublist(0, 5), cell: 280);
    await renderSheet('$_out/everyday_b.png', art.sublist(5, 10), cell: 280);
    await renderSheet('$_out/everyday_c.png', art.sublist(10), cell: 280);
    // All of them, still, at avatar size.
    await renderSheet(
      '$_out/everyday_36.png',
      [
        for (final row in [0, 7]) (c, t) => art[row + (t * 7).round()](c, 0),
      ],
      cell: 36,
      times: [for (var i = 0; i < 7; i++) i / 7],
    );
  });
  test('art stays inside 2..98 all through the loop', () async {
    final bad = <String>[];
    for (final MapEntry(key: id, value: draw) in everydayArt.entries) {
      final box = [200, 200, 0, 0];
      for (var i = 0; i < 24; i++) {
        final rec = ui.PictureRecorder();
        final c = Canvas(rec)
          ..scale(2)
          ..translate(20, 20);
        draw(c, i / 24);
        final im = await rec.endRecording().toImage(280, 280);
        final d = (await im.toByteData())!.buffer.asUint8List();
        for (var y = 0; y < 280; y++) {
          for (var x = 0; x < 280; x++) {
            if (d[(y * 280 + x) * 4 + 3] < 140) continue;
            final X = x ~/ 2 - 20, Y = y ~/ 2 - 20;
            if (X < box[0]) box[0] = X;
            if (Y < box[1]) box[1] = Y;
            if (X > box[2]) box[2] = X;
            if (Y > box[3]) box[3] = Y;
          }
        }
      }
      if (box[0] < 2 || box[1] < 2 || box[2] >= 98 || box[3] >= 98) {
        bad.add('$id $box');
      }
    }
    expect(bad, isEmpty);
  });
}
