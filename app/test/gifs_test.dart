import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/links/giphy.dart';
import 'package:nudge/stickers/added.dart';
import 'package:nudge/stickers/gif_picker.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('bundled GIFs fit encrypted transfer and retain animation', () async {
    expect(searchGifs(''), hasLength(24));
    for (final index in searchGifs('')) {
      final data = await rootBundle.load('assets/gifs/$index.gif');
      final bytes = Uint8List.sublistView(data);
      expect(Files.partsOf(bytes.length), lessThanOrEqualTo(Part.most));
      expect(await shrinkSticker(bytes), same(bytes));
      final codec = await ui.instantiateImageCodec(bytes);
      expect(codec.frameCount, 20);
      for (var i = 0; i < codec.frameCount; i++) {
        final frame = await codec.getNextFrame();
        expect(frame.duration.inMilliseconds, greaterThan(0));
        frame.image.dispose();
      }
      codec.dispose();
    }
  });
  test('local reaction search', () {
    expect(searchGifs('MASS Tamil'), [6]);
    expect(searchGifs('కేక'), [7]);
    expect(searchGifs('சரி'), [12]);
    expect(searchGifs('missing'), isEmpty);
  });
  test('only canonical GIPHY detail links leave the browser', () {
    expect(
      gifLink(
        Uri.parse('https://www.giphy.com/gifs/hello-abc123?tracker=x#test'),
      ).toString(),
      'https://giphy.com/gifs/hello-abc123',
    );
    for (final link in [
      'https://giphy.com/search/happy',
      'https://giphy.com.evil.org/gifs/hello1',
      'https://giphy.com/gifs/abc123/more',
      'http://giphy.com/gifs/hello1',
      'https://bob@giphy.com/gifs/hello1',
      'https://giphy.com/gifs/abc%2Fdef',
    ]) {
      expect(gifLink(Uri.parse(link)), isNull);
    }
  });
}
