import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/picture.dart';
import 'package:nudge/stickers/added.dart';

/// A tiny GIF that claims to be [w] by [h].
Uint8List gif(int w, int h) => Uint8List.fromList([
  ...'GIF89a'.codeUnits,
  ...[w & 255, w >> 8, h & 255, h >> 8, 0x80, 0, 0, 255, 0, 0, 0, 0, 255],
  for (var i = 0; i < 2; i++) ...[
    ...[0x21, 0xF9, 4, 4, 5, 0, 0, 0],
    ...[0x2C, 0, 0, 0, 0, 1, 0, 1, 0, 0, 2, 2, 0x44, 1, 0],
  ],
  0x3B,
]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a small file that claims to be huge is never decoded', () async {
    final before = ProcessInfo.currentRss;
    for (final bomb in [gif(12000, 12000), gif(60000, 10), gif(10, 60000)]) {
      expect(await isSafePicture(bomb), isFalse);
      expect(await shrinkSticker(bomb), isNull);
    }
    expect(ProcessInfo.maxRss - before, lessThan(200 << 20));
  });

  test('ordinary stickers pass, nonsense does not', () async {
    expect(await isSafePicture(gif(480, 480)), isTrue);
    expect(await shrinkSticker(gif(480, 480)), gif(480, 480));
    final webp = File('../sticker-packs/tamil/tamil_1.webp').readAsBytesSync();
    expect(await isSafePicture(webp), isTrue);
    expect(await isSafePicture(Uint8List(0)), isFalse);
    expect(await isSafePicture(Uint8List.fromList([1, 2, 3])), isFalse);
  });
}
