// flutter test --no-pub tool/render_lingo_test.dart
// Writes preview sheets of the Tamil and Hindi art.
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' show Canvas;
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/stickers/art/lingo_art.dart';
import 'package:nudge/stickers/sticker_data.dart';

import 'render_art_test.dart' show renderSheet;

void main() {
  Directory('build/art').createSync(recursive: true);
  test('lingo sheets', () async {
    final out = Platform.environment['LINGO_OUT'] ?? 'build/art';
    final art = lingoArt.values.toList();
    const three = [0.0, .3, .55];
    await renderSheet(
      '$out/lingo_ta.png',
      art.take(4).toList(),
      cell: 300,
      times: three,
    );
    await renderSheet(
      '$out/lingo_ta2.png',
      art.skip(4).take(4).toList(),
      cell: 300,
      times: three,
    );
    await renderSheet(
      '$out/lingo_hi.png',
      art.skip(8).take(4).toList(),
      cell: 300,
      times: three,
    );
    await renderSheet(
      '$out/lingo_hi2.png',
      art.skip(12).take(4).toList(),
      cell: 300,
      times: three,
    );
    for (final i in [0, 1]) {
      await renderSheet(
        '$out/lingo_te$i.png',
        art.skip(16 + 6 * i).take(6).toList(),
        cell: 230,
        times: three,
      );
    }
    await renderSheet('$out/lingo_70.png', art, cell: 70, times: const [0, .5]);
    await renderSheet('$out/lingo_36.png', art, cell: 36, times: const [0]);
  });

  test('covers every Tamil, Hindi and Telugu sticker', () {
    final ids = [
      for (final pack in packs)
        for (final s in pack.stickers)
          if (RegExp('^(ta|hi|te)_').hasMatch(s.id)) s.id,
    ];
    expect(lingoArt.keys, unorderedEquals(ids));
  });

  test('every frame stays inside the frame', () async {
    final bad = <String>[];
    for (final s in lingoArt.entries) {
      var l = 400, tp = 400, r = 0, b = 0;
      for (var i = 0; i < 16; i++) {
        final rec = ui.PictureRecorder();
        // Room around the sticker, so overflow shows up.
        s.value(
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
        '${s.key}: x ${l / 2 - 50}..${r / 2 - 49.5} y ${tp / 2 - 50}..${b / 2 - 49.5}',
      );
      if (l / 2 - 50 < 2 || r / 2 - 49.5 > 98 || tp / 2 - 50 < 2)
        bad.add(s.key);
    }
    expect(bad, isEmpty);
  });
}
