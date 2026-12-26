// Redraws the app icons: flutter test --no-pub tool/make_app_icon_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/widgets/cute_icons.dart';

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
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFF6F98), Color(0xFFC81E5B)],
            ),
          ),
          child: Center(
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: HeartMark(
                size: 740,
                color: Colors.white,
                face: Color(0xFFD42560),
              ),
            ),
          ),
        ),
      ),
    );
    await t.runAsync(() async {
      final box =
          key.currentContext!.findRenderObject() as RenderRepaintBoundary;
      final png = await (await box.toImage()).toByteData(
        format: ui.ImageByteFormat.png,
      );
      File('build/app_icon.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
  });
}
