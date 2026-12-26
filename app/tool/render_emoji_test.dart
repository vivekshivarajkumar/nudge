import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/emoji/emoji_art.dart';

/// Draws every emoji for looking at: OUT=/folder flutter test this file.
void main() {
  test('sheet', () async {
    final out = Platform.environment['OUT']!;
    for (final (n, t) in [0.0, .12, .3].indexed) {
      final r = PictureRecorder(), c = Canvas(r);
      c.drawRect(
        const Rect.fromLTWH(0, 0, 1560, 1040),
        Paint()..color = const Color(0xFFF3E4E9),
      );
      for (final (i, e) in NudgeEmoji.values.indexed) {
        c.save();
        c.translate(i % 6 * 260 + 30, i ~/ 6 * 260 + 40);
        c.scale(2);
        paintEmoji(c, e, t);
        c.restore();
      }
      final image = await r.endRecording().toImage(1560, 1040);
      final png = await image.toByteData(format: ImageByteFormat.png);
      File('$out/emoji$n.png').writeAsBytesSync(png!.buffer.asUint8List());
    }
  });
}
