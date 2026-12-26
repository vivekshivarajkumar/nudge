// flutter test --no-pub tool/render_couple_test.dart
// Writes preview sheets of the couple pack.
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' show Canvas;
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/stickers/art/couple_art.dart';

import 'render_art_test.dart' show renderSheet;

void main() {
  Directory('build/art').createSync(recursive: true);
  test('couple sheets', () async {
    final out = Platform.environment['COUPLE_OUT'] ?? 'build/art';
    final only = Platform.environment['COUPLE_ONLY']?.split(',');
    final art = [
      for (final s in coupleStickers)
        if (only == null || only.contains(s.id)) s.art!,
    ];
    if (only != null) {
      await renderSheet(
        '$out/couple_look.png',
        art,
        cell: 380,
        times: const [0, .3, .55],
      );
      return;
    }
    await renderSheet('$out/couple_a.png', art.take(5).toList());
    await renderSheet('$out/couple_b.png', art.skip(5).toList());
    await renderSheet('$out/couple_70.png', art, cell: 70);
  });

  test('every frame stays inside the frame', () async {
    final bad = <String>[];
    for (final s in coupleStickers) {
      var l = 400, tp = 400, r = 0, b = 0;
      for (var i = 0; i < 16; i++) {
        final rec = ui.PictureRecorder();
        // Room around the sticker, so overflow shows up.
        s.art!(
          Canvas(rec)
            ..scale(2)
            ..translate(50, 50),
          i / 16,
        );
        final img = await rec.endRecording().toImage(400, 400);
        final px = (await img.toByteData())!;
        for (var y = 0; y < 400; y++) {
          for (var x = 0; x < 400; x++) {
            if (px.getUint8((y * 400 + x) * 4 + 3) > 90) {
              l = min(l, x);
              r = max(r, x);
              tp = min(tp, y);
              b = max(b, y);
            }
          }
        }
        img.dispose();
      }
      // ignore: avoid_print
      print(
        '${s.id}: x ${l / 2 - 50}..${r / 2 - 49.5} y ${tp / 2 - 50}..${b / 2 - 49.5}',
      );
      if (l / 2 - 50 < 2 || r / 2 - 49.5 > 98 || tp / 2 - 50 < 2) bad.add(s.id);
    }
    expect(bad, isEmpty);
  });
}
