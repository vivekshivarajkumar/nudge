// Pictures of a look on every screen, to compare with its design:
//   flutter test --no-pub --dart-define=LOOK=matrix tool/look_sheet_test.dart
// They land in build/looks/<look>/<screen>.png, and all together, smaller, in
// build/looks/<look>/all.png. Without LOOK, every look.
// With --dart-define=SCREEN=chat, that screen in every look, side by side, is
// in build/looks/chat/all.png.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/looks/all_looks.dart';

import '../test/look_screens.dart';

const _look = String.fromEnvironment('LOOK');
const _screen = String.fromEnvironment('SCREEN');

final _shots = <String, List<ui.Image>>{};

/// Everything of one look side by side, at half the size.
Future<void> _together(String look, List<ui.Image> shots) async {
  const w = 390.0, h = 844.0, gap = 12.0;
  final recorder = ui.PictureRecorder(), c = Canvas(recorder);
  c.drawColor(const Color(0xFF888888), BlendMode.src);
  final across = (shots.length / 2).ceil();
  for (final (i, shot) in shots.indexed) {
    paintImage(
      canvas: c,
      rect: Rect.fromLTWH(
        gap + (i % across) * (w + gap),
        gap + (i ~/ across) * (h + gap),
        w,
        h,
      ),
      image: shot,
      filterQuality: FilterQuality.medium,
    );
  }
  final image = await recorder.endRecording().toImage(
    (gap + across * (w + gap)).round(),
    (gap + (shots.length > across ? 2 : 1) * (h + gap)).round(),
  );
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File('build/looks/$look/all.png')
    ..createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  setUpAll(() async {
    await loadLettering();
    // Stands in for the phone's own lettering.
    final mac = File('/System/Library/Fonts/SFNS.ttf');
    if (mac.existsSync()) {
      final bytes = mac.readAsBytes().then((b) => ByteData.sublistView(b));
      await (FontLoader('Roboto')..addFont(bytes)).load();
    }
  });
  tearDownAll(() async {
    if (_screen != '') {
      return _together(_screen, [for (final l in _shots.values) ...l]);
    }
    for (final e in _shots.entries) {
      await _together(e.key, e.value);
    }
  });
  for (final kit in allLooks) {
    if (_look != '' && _look != kit.id) continue;
    for (final MapEntry(key: name, value: screen) in lookScreens.entries) {
      if (_screen != '' && _screen != name) continue;
      testWidgets('${kit.id} $name', (t) async {
        // Tests draw shadows as hard shapes otherwise.
        debugDisableShadows = false;
        phone(t);
        final s = (await t.runAsync(() => lookStore(kit)))!;
        final key = GlobalKey();
        await t.pumpWidget(lookApp(s, key: key));
        // Pictures are read outside the clock of the test.
        for (var i = 0; i < 4; i++) {
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 40)),
          );
          await t.pump(const Duration(milliseconds: 100));
        }
        await screen.$2(t, s);
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await settle(t, 300);
        final box =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await t.runAsync(() async {
          final image = await box.toImage(pixelRatio: 2);
          (_shots[kit.id] ??= []).add(image);
          final png = await image.toByteData(format: ui.ImageByteFormat.png);
          File('build/looks/${kit.id}/$name.png')
            ..createSync(recursive: true)
            ..writeAsBytesSync(png!.buffer.asUint8List());
        });
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 6));
        debugDisableShadows = true;
      });
    }
  }
}
