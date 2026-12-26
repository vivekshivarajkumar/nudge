import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/links/giphy.dart';
import 'package:nudge/links/gif_card.dart';

void main() {
  test('only standalone GIPHY links become GIF cards', () {
    final link = GiphyLink.find(
      'https://giphy.com/gifs/hello-abc123?tracking=1',
    )!;
    expect(
      link.media.toString(),
      'https://media.giphy.com/media/abc123/200.gif',
    );
    expect(link.page.toString(), 'https://giphy.com/gifs/hello-abc123');
    expect(
      GiphyLink.find('https://media2.giphy.com/media/abc123/giphy.gif')!.media,
      link.media,
    );
    for (final text in [
      'look https://giphy.com/gifs/hello-abc123',
      'https://giphy.com/gifs/hello-abc123 with caption',
      'https://media.giphy.com.invalid/media/abc123/giphy.gif',
      'https://example.org/a.gif',
      'http://media.giphy.com/media/abc123/giphy.gif',
    ]) {
      expect(GiphyLink.find(text), isNull);
    }
  });
  testWidgets('chat waits for a tap before loading a GIF', (t) async {
    final gif = GiphyLink.find('https://giphy.com/gifs/hello-abc123')!;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: GifCard(gif))));
    expect(find.byType(Image), findsNothing);
    await t.tap(find.text('Play GIF'));
    await t.pump();
    expect(
      t.widget<Image>(find.byType(Image)).image,
      NetworkImage(gif.media.toString()),
    );
    await t.pumpWidget(const SizedBox());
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
