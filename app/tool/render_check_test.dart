// flutter test --no-pub tool/render_check_test.dart
// Splash, login, Profile and Log out.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/chat_server.dart';
import 'package:nudge/profile/profile_screen.dart';
import 'package:nudge/splash/splash_screen.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium_sumo.dart';

void main() {
  Directory('build/art').createSync(recursive: true);
  testWidgets('check', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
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
    s.sounds.enabled = false;
    s.saveProfile((p) => p..sounds = false);
    final key = GlobalKey();
    final shots = <ui.Image>[];
    void shoot() => shots.add(
      (key.currentContext!.findRenderObject() as RenderRepaintBoundary)
          .toImageSync(),
    );
    Future<void> show(Widget w) => t.pumpWidget(
      StoreScope(
        store: s,
        child: RepaintBoundary(
          key: key,
          child: MaterialApp(
            key: UniqueKey(),
            debugShowCheckedModeBanner: false,
            theme: buildTheme(s.skin),
            home: w,
          ),
        ),
      ),
    );
    Future<void> wait(int ms) async {
      for (var i = 0; i < ms ~/ 100; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    await show(const SplashScreen());
    await wait(1200);
    shoot();
    await wait(1100);
    shoot();
    await wait(1500);
    shoot();
    await wait(2000);
    shoot();
    await t.tap(find.text('Get started'));
    await wait(1000);
    await t.enterText(find.byType(TextField), 'Lini');
    await wait(300);
    shoot();
    await t.tap(find.text('Self-hosted'));
    await wait(300);
    shoot();
    s.server = ChatServer.main;
    s.saveProfile(
      (p) => p
        ..name = 'Lini'
        ..look = 0,
    );
    await show(const ProfileScreen());
    await wait(500);
    shoot();
    s.saveProfile((p) => p..look = 6);
    await show(const ProfileScreen());
    await wait(500);
    shoot();
    await t.drag(find.text('Sounds'), const Offset(0, -900));
    await wait(1000);
    shoot();
    await t.tap(find.text('Log out'));
    await wait(500);
    shoot();
    s.saveProfile((p) => p..dark = true);
    await show(const ProfileScreen());
    await wait(500);
    shoot();
    await t.runAsync(() async {
      final rec = ui.PictureRecorder();
      final canvas = Canvas(rec);
      for (final (i, im) in shots.indexed) {
        canvas.drawImage(im, Offset((i % 6) * 416, (i ~/ 6) * 916), Paint());
      }
      final png = await (await rec.endRecording().toImage(
        416 * 6,
        916 * 2,
      )).toByteData(format: ui.ImageByteFormat.png);
      File('build/art/check.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 8));
  });
}
