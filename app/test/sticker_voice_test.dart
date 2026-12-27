import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/picture.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/stickers/added.dart';
import 'package:nudge/stickers/sticker_voice.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium_sumo.dart';

/// Looks like an MP3 of [size] bytes.
Uint8List sound(int size) => Uint8List(size)
  ..setAll(0, 'ID3'.codeUnits)
  ..fillRange(3, size, 7);

final webp = File('../sticker-packs/tamil/tamil_1.webp').readAsBytesSync();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('picture and voice come apart as they went in', () async {
    final both = withVoice(webp, sound(4000));
    expect(hasVoice(both), isTrue);
    expect(splitVoice(both).$1, webp);
    expect(splitVoice(both).$2, sound(4000));
    // What an older app does with it: measure it and show it.
    expect(await isSafePicture(both), isTrue);
    expect(splitVoice(webp), (webp, null));
  });

  test('a file that lies about its voice has none', () {
    final both = withVoice(webp, sound(4000));
    for (final size in [0, 11, both.length, 0xffffffff]) {
      final bad = Uint8List.fromList(both);
      ByteData.sublistView(bad).setUint32(bad.length - 12, size);
      expect(hasVoice(bad), isFalse, reason: '$size');
    }
    for (var n = 0; n < 13; n++) {
      expect(hasVoice(both.sublist(both.length - n)), isFalse);
    }
    expect(withVoice(webp, Uint8List(500)), webp, reason: 'not a sound');
    expect(withVoice(webp, sound(600000)), webp, reason: 'too big to send');
  });

  test('importing keeps voices and says which did not fit', () async {
    final dir = Directory.systemTemp.createTempSync('voice');
    addTearDown(() => dir.deleteSync(recursive: true));
    SharedPreferences.setMockInitialValues({});
    final account = Account.fromSeed(
      await SodiumSumoInit.init(),
      Uint8List(32)..fillRange(0, 32, 9),
    );
    final s = Store(await SharedPreferences.getInstance(), account)
      ..files = Files(dir, account);
    addTearDown(s.dispose);
    Uint8List join(Uint8List voice) => Uint8List.fromList([
      ...webp,
      ...voice,
      ...(ByteData(4)..setUint32(0, voice.length)).buffer.asUint8List(),
      ...'NUDGEVOX'.codeUnits,
    ]);
    final message = await s.importStickers(
      () async => [
        ('Loud', [join(sound(200000)), join(sound(700000)), webp]),
      ],
    );
    expect(message, contains('Added 3 stickers'));
    expect(message, contains('1 voice too big to keep'));
    final kept = [
      for (final body in s.myStickers.single.stickers)
        if (AddedRef.parse(body) case final ref?)
          (await s.files!.read(ref.file, ref.parts))!,
    ];
    expect(kept.map(hasVoice), [true, false, false]);
    expect(splitVoice(kept.first).$2, sound(200000));
    // What goes to a friend are the pieces of this same file.
    final sent = Message(
      MsgKind.added,
      s.myStickers.single.stickers.first,
      mine: true,
    );
    expect(sent.file!.$2, lessThanOrEqualTo(Part.most));
  });

  testWidgets('only a sticker with a voice has a speaker', (t) async {
    Future<void> show(Uint8List file, {bool play = false, double size = 160}) =>
        t.pumpWidget(
          MaterialApp(
            theme: buildTheme(Skin.hidden),
            home: Center(
              child: SizedBox.square(
                dimension: size,
                child: voiced(
                  'a',
                  file,
                  const SizedBox(),
                  size: size,
                  play: play,
                ),
              ),
            ),
          ),
        );
    await show(webp);
    expect(find.byIcon(Icons.volume_up_rounded), findsNothing);
    await show(withVoice(webp, sound(400)));
    expect(find.byIcon(Icons.volume_up_rounded), findsOneWidget);
    await show(withVoice(webp, sound(400)), size: 40);
    expect(find.byIcon(Icons.volume_up_rounded), findsNothing);
  });
}
