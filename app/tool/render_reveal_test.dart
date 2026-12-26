// Looks at the hidden-chats heart part way through.
import 'dart:io';
import 'dart:ui' as ui;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/home.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium_sumo.dart';

void main() {
  Directory('build/art').createSync(recursive: true);
  testWidgets('reveal', (t) async {
    t.view.physicalSize = const Size(1206, 2622);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      final f = FontLoader('Roboto')
        ..addFont(
          File('/System/Library/Fonts/SFNSRounded.ttf')
              .readAsBytes()
              .then((b) => ByteData.sublistView(b)),
        );
      await f.load();
    });
    SharedPreferences.setMockInitialValues({});
    final s = Store(
      await SharedPreferences.getInstance(),
      Account.fromSeed(SodiumSumoInit.init() as SodiumSumo, Uint8List(32)),
      samples: true,
    );
    s.saveProfile(
      (p) => p
        ..name = 'V'
        ..sounds = false,
    );
    s.sounds.enabled = false;
    final key = GlobalKey();
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: RepaintBoundary(
          key: key,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: buildTheme(s.skin),
            home: const Home(),
          ),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    final shots = <ui.Image>[];
    void shoot() => shots.add(
      (key.currentContext!.findRenderObject() as RenderRepaintBoundary)
          .toImageSync(pixelRatio: .48),
    );
    Future<void> film() async {
      for (final ms in [100, 130, 130, 130, 130, 130, 120, 300]) {
        await t.pump(Duration(milliseconds: ms));
        shoot();
      }
    }

    s.setHidden(s.visibleChats.last, true);
    await t.pump(const Duration(seconds: 1));
    s.setPattern([0, 1, 2, 5]);
    await t.pump();
    await film();
    s.lock();
    await t.pump();
    await film();
    await t.tap(find.text('Chats'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Mango'));
    await t.pump();
    await film();
    await t.runAsync(() async {
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      for (final (i, im) in shots.indexed) {
        c.drawImage(im, Offset(i % 8 * 200, i ~/ 8 * 430), Paint());
      }
      final png = await (await rec.endRecording().toImage(
        1600,
        1290,
      )).toByteData(format: ui.ImageByteFormat.png);
      File('build/art/reveal.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
    expect(t.takeException(), isNull);
  });
}
