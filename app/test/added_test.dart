import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/stickers/added.dart';

Future<Uint8List> picture(int w, int h) async {
  final r = ui.PictureRecorder();
  Canvas(r).drawCircle(Offset(w / 2, h / 2), h / 3, Paint());
  final png = await (await r.endRecording().toImage(
    w,
    h,
  )).toByteData(format: ui.ImageByteFormat.png);
  return png!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('pictures are made small enough, and other files refused', () async {
    final small = (await shrinkSticker(await picture(3000, 1500)))!;
    final image = await decodeImageFromList(small);
    expect((image.width, image.height), (512, 256));
    expect(Files.partsOf(small.length), lessThanOrEqualTo(Part.most));
    expect(await shrinkSticker(Uint8List.fromList(List.filled(900, 7))), null);
    expect(await shrinkSticker(Uint8List(0)), null);
    // Says it is a GIF, but is not.
    expect(await shrinkSticker(Uint8List.fromList('GIF89a..'.codeUnits)), null);
  });

  test('a sticker from a friend must point at a file properly', () {
    final id = '0a' * 16;
    expect(AddedRef.parse('$id|3')!.parts, 3);
    for (final no in ['', id, '$id|0', '$id|21', '../../x|1', '$id|1|1']) {
      expect(AddedRef.parse(no), isNull, reason: no);
    }
  });
}
