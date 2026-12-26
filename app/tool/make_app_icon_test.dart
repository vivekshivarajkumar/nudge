// Redraws the app icons: flutter test --no-pub tool/make_app_icon_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/widgets/dusk_sky.dart';
import 'package:nudge/widgets/nudge_orb.dart';

void main() {
  testWidgets('app icon', (t) async {
    t.view.physicalSize = const Size(1024, 1024);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(
      RepaintBoundary(
        key: key,
        child: const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF732F73), DuskSky.launch],
            ),
          ),
          child: Center(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: NudgeOrb(size: 740),
            ),
          ),
        ),
      ),
    );
    await t.runAsync(() async {
      final box =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      Future<void> render(String path, int pixels) async {
        final image = await box.toImage(pixelRatio: pixels / 1024);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        File(path).writeAsBytesSync(png!.buffer.asUint8List());
      }

      await render('build/app_icon.png', 1024);
      for (final (density, pixels) in const [
        ('mdpi', 48),
        ('hdpi', 72),
        ('xhdpi', 96),
        ('xxhdpi', 144),
        ('xxxhdpi', 192),
      ]) {
        await render(
          'android/app/src/main/res/mipmap-$density/ic_launcher.png',
          pixels,
        );
      }
    });
  });
}
