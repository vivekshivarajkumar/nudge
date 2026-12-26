// Renders every lettering style to PNGs so they can be looked at.
// flutter test --no-pub tool/render_words_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/text/word_art.dart';

const out = 'build/art';
const sys = '/System/Library/Fonts';

/// The Mac's own copies, under the family names the phones use.
const fonts = {
  'Didot': '$sys/Supplemental/Didot.ttc',
  'Tamil Sangam MN': '$sys/Supplemental/Tamil Sangam MN.ttc',
  'Devanagari Sangam MN': '$sys/Supplemental/Devanagari Sangam MN.ttc',
  'Apple Color Emoji': '$sys/Apple Color Emoji.ttc',
  'Snell Roundhand': '$sys/Supplemental/SnellRoundhand.ttc',
  'Chalkboard SE': '$sys/Supplemental/ChalkboardSE.ttc',
  'Noteworthy': '$sys/Noteworthy.ttc',
  'Marker Felt': '$sys/MarkerFelt.ttc',
  'Avenir Next Condensed': '$sys/Avenir Next Condensed.ttc',
  'Bradley Hand': '$sys/Supplemental/Bradley Hand Bold.ttf',
  'Arial Rounded MT Bold': '$sys/Supplemental/Arial Rounded Bold.ttf',
  'Futura': '$sys/Supplemental/Futura.ttc',
  'SignPainter': '$sys/Supplemental/SignPainter.ttc',
};

Future<void> main() async {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    for (final MapEntry(key: family, value: path) in fonts.entries) {
      try {
        final bytes = File(path).readAsBytesSync();
        await (FontLoader(
          family,
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      } catch (e) {
        debugPrint('NOT LOADED $family: $e');
      }
    }
  });

  const texts = ['HELLO', 'Love you', 'Good night da', 'வணக்கம்', 'नमस्ते'];
  for (final (name, color) in [
    ('white', Colors.white),
    ('navy', const Color(0xFF17133A)),
  ]) {
    testWidgets('sheet on $name', (tester) async {
      await sheet(tester, '$out/words_$name.png', color, [
        for (final s in WordStyle.values)
          [for (final t in texts) WordArt(t, s)],
      ]);
    });
  }

  testWidgets('contextual sheet', (tester) async {
    await sheet(tester, '$out/words_context.png', Colors.white, [
      for (final t in [
        'happy birthday', 'miss u', 'haha', 'why?', 'sorry 😢', //
        'love you ❤️', 'good morning', 'jaanu', 'jaggy fly', 'ok cool',
      ])
        [for (final s in suggestWordStyles(t)) WordArt(t, s)],
    ]);
  });

  testWidgets('nothing is cut off at the edge', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final s in WordStyle.values) {
      for (final t in [...texts, 'happy birthday', 'jaggy fly', 'शुभ रात्रि']) {
        final key = GlobalKey();
        await tester.pumpWidget(const SizedBox());
        await tester.pumpWidget(
          Center(
            child: RepaintBoundary(key: key, child: WordArt(t, s, play: true)),
          ),
        );
        await tester.pump();
        final worst = {'left': 0, 'top': 0, 'right': 0, 'bottom': 0};
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 250));
          await tester.runAsync(() async {
            final box =
                key.currentContext!.findRenderObject()!
                    as RenderRepaintBoundary;
            final image = await box.toImage();
            final data = (await image.toByteData())!;
            void look(String side, int x, int y) {
              final a = data.getUint8((y * image.width + x) * 4 + 3);
              if (a > worst[side]!) worst[side] = a;
            }

            for (var x = 0; x < image.width; x++) {
              look('top', x, 0);
              look('bottom', x, image.height - 2);
            }
            for (var y = 0; y < image.height; y++) {
              look('left', 0, y);
              look('right', image.width - 2, y);
            }
          });
        }
        worst.removeWhere((_, a) => a < 40);
        if (worst.isNotEmpty) debugPrint('EDGE ${s.name} "$t" $worst');
      }
    }
  });

  testWidgets('moments', (tester) async {
    // One column per moment of the loop.
    final strips = <ui.Image>[];
    for (var i = 0; i < 5; i++) {
      strips.add(
        await sheet(
          tester,
          null,
          i.isEven ? Colors.white : const Color(0xFF17133A),
          [
            for (final s in WordStyle.values)
              [WordArt('Hey you', s, play: true)],
          ],
          at: Duration(milliseconds: 400 * i + 100),
        ),
      );
    }
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    for (final (i, m) in strips.indexed) {
      c.drawImage(m, Offset(i * 300, 0), Paint());
    }
    await tester.runAsync(() async {
      final image = await rec.endRecording().toImage(1500, strips.first.height);
      await save(image, '$out/words_moments.png');
    });
  });
}

Future<void> save(ui.Image image, String path) async {
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File(path).writeAsBytesSync(png!.buffer.asUint8List());
}

Future<ui.Image> sheet(
  WidgetTester tester,
  String? path,
  Color color,
  List<List<Widget>> rows, {
  Duration at = Duration.zero,
}) async {
  final cols = rows.map((r) => r.length).reduce((a, b) => a > b ? a : b);
  final size = Size(cols * 300, rows.length * 150);
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final key = GlobalKey();
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(
        key: key,
        child: ColoredBox(
          color: color,
          child: Column(
            children: [
              for (final r in rows)
                Row(
                  children: [
                    for (final w in r)
                      SizedBox(
                        width: 300,
                        height: 150,
                        child: Center(child: w),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(at);
  late ui.Image image;
  await tester.runAsync(() async {
    final box =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    image = await box.toImage();
    if (path != null) await save(image, path);
  });
  return image;
}
