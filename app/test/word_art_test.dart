import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/text/word_art.dart';

Widget host(Widget child, {bool still = false}) => MediaQuery(
  data: MediaQueryData(disableAnimations: still),
  child: Directionality(
    textDirection: TextDirection.ltr,
    child: Center(child: child),
  ),
);

void main() {
  test('style names are the ones sent over the network', () {
    expect(WordStyle.values.map((s) => s.name), [
      'love', 'party', 'night', 'laugh', 'angry', //
      'sorry', 'hello', 'wow', 'chill', 'neon',
    ]);
  });

  group('suggestions', () {
    const best = {
      'HELLO': WordStyle.hello,
      'hiiii': WordStyle.hello,
      'namaste': WordStyle.hello,
      'வணக்கம்': WordStyle.hello,
      'नमस्ते': WordStyle.hello,
      'love you': WordStyle.love,
      'LOVE YOU': WordStyle.love,
      'Loveeee uuu': WordStyle.love,
      'miss u': WordStyle.love,
      'प्यार': WordStyle.love,
      'அன்பே': WordStyle.love,
      '❤️': WordStyle.love,
      'good night': WordStyle.night,
      'Good night da': WordStyle.night,
      'இனிய இரவு': WordStyle.night,
      'शुभ रात्रि': WordStyle.night,
      'sorry': WordStyle.sorry,
      'sorry!!': WordStyle.sorry,
      'माफ़ करो': WordStyle.sorry,
      'மன்னிச்சிடு': WordStyle.sorry,
      'not happy': WordStyle.sorry,
      'happy birthday': WordStyle.party,
      'haha': WordStyle.laugh,
      'hehehe': WordStyle.laugh,
      '😂': WordStyle.laugh,
      'why?': WordStyle.wow,
      'OMG': WordStyle.wow,
      'you did?!': WordStyle.wow,
      'BUS CAME': WordStyle.wow,
      'i hate you': WordStyle.angry,
      'ok cool': WordStyle.chill,
    };
    for (final MapEntry(key: text, value: style) in best.entries) {
      test('"$text" is ${style.name}', () {
        final got = suggestWordStyles(text);
        expect(got.first, style);
        expect(got.toSet(), hasLength(3));
        expect(suggestWordStyles(text), got);
      });
    }

    test('nothing for blank, long or many-line text', () {
      for (final t in ['', '   ', 'a\nb', 'hello\n', 'a' * 25]) {
        expect(suggestWordStyles(t), isEmpty, reason: '"$t"');
      }
      expect(suggestWordStyles('a' * maxWordArt), hasLength(3));
      // Counted as people see them, not as code units.
      expect(suggestWordStyles('👨‍👩‍👧' * maxWordArt), hasLength(3));
    });

    test('only whole words count', () {
      for (final (text, style) in [
        ('gloves', WordStyle.love),
        ('knight', WordStyle.night),
        ('this', WordStyle.hello),
        ('shy', WordStyle.wow),
      ]) {
        final plain = suggestWordStyles('${text[0]}zzq');
        expect(suggestWordStyles(text), plain, reason: '$text ${style.name}');
      }
    });

    test('sad and angry words get no cheerful company', () {
      for (final t in ['sorry', 'i hate you', 'so sad', 'grandpa died']) {
        final got = suggestWordStyles(t);
        for (final s in [WordStyle.party, WordStyle.laugh, WordStyle.wow]) {
          expect(got, isNot(contains(s)), reason: t);
        }
      }
    });
  });

  for (final style in WordStyle.values) {
    testWidgets('${style.name} fits and paints through its loop', (
      tester,
    ) async {
      for (final text in [
        'W' * maxWordArt,
        'WWWWWWWW WWWWWWWW WWWWWW',
        'HELLO',
        'வணக்கம் da ❤️',
        'नमस्ते',
        'سلام علیکم',
        '😂',
        'W' * 300, // from a phone that does not keep to the limit
      ]) {
        await tester.pumpWidget(
          host(WordArt(text, style, maxWidth: 200, play: true)),
        );
        final size = tester.getSize(find.byType(WordArt));
        expect(size.width, lessThanOrEqualTo(200), reason: text);
        expect(size.height, lessThanOrEqualTo(90 * 1.6 + .01), reason: text);
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 200));
          expect(tester.takeException(), isNull);
        }
      }
    });
  }

  testWidgets('survives blank text and very little room', (tester) async {
    await tester.pumpWidget(host(const WordArt('  ', WordStyle.love)));
    expect(tester.getSize(find.byType(WordArt)), Size.zero);
    await tester.pumpWidget(
      host(
        const SizedBox(
          width: 40,
          height: 20,
          child: WordArt('hi', WordStyle.wow),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('moves only when asked and allowed', (tester) async {
    await tester.pumpWidget(host(const WordArt('hi', WordStyle.hello)));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpWidget(
      host(const WordArt('hi', WordStyle.hello, play: true)),
    );
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pumpWidget(
      host(const WordArt('hi', WordStyle.hello, play: true), still: true),
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('reads its text aloud', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(host(const WordArt('Love you', WordStyle.love)));
    expect(find.bySemanticsLabel('Love you'), findsOneWidget);
    handle.dispose();
  });
}
