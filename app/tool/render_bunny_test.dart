// flutter test --no-pub tool/render_bunny_test.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/stickers/art/bunny_bear_art.dart';

import 'render_art_test.dart' show renderSheet;

const _out = 'build/art';

void main() {
  Directory('build/art').createSync(recursive: true);
  final art = [for (final s in bunnyBearStickers) s.art!];
  test('sheets', () async {
    await renderSheet('$_out/bunny_a.png', art.sublist(0, 4), cell: 300);
    await renderSheet('$_out/bunny_b.png', art.sublist(4, 8), cell: 300);
    await renderSheet('$_out/bunny_c.png', art.sublist(8), cell: 300);
    // Small size: three stickers side by side per row.
    void row(Canvas c, int at, double t) => art[(at + t * 3).round()](c, 0);
    await renderSheet(
      '$_out/bunny_70.png',
      [for (var i = 0; i < 12; i += 3) (c, t) => row(c, i, t)],
      cell: 70,
      times: const [0, 1 / 3, 2 / 3],
    );
  });
  test('art stays inside 2..98 all through the loop', () async {
    for (final s in bunnyBearStickers) {
      var box = [200, 200, 0, 0];
      for (var i = 0; i < 24; i++) {
        final rec = ui.PictureRecorder();
        final c = Canvas(rec)
          ..scale(2)
          ..translate(20, 20);
        s.art!(c, i / 24);
        final im = await rec.endRecording().toImage(280, 280);
        final Uint8List d = (await im.toByteData())!.buffer.asUint8List();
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
      final ok = box[0] >= 2 && box[1] >= 2 && box[2] < 98 && box[3] < 98;
      expect(ok, isTrue, reason: '${s.id} $box');
    }
  });
}
