import 'package:nudge/faces/face.dart';

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/stickers/sticker_data.dart';

/// Every sticker as a profile picture, in order: OUT=/folder.
void main() {
  testWidgets('faces', (t) async {
    t.view.physicalSize = const Size(1500, 1500);
    t.view.devicePixelRatio = 1;
    final ids = [for (final p in packs) ...p.stickers.map((s) => s.id)];
    final key = GlobalKey();
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: Colors.white,
            child: Wrap(
              children: [
                for (final id in ids)
                  Padding(
                    padding: const EdgeInsets.all(3),
                    child: Face(id, size: 100),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.runAsync(() async {
      final b =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await b.toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      final out = Platform.environment['OUT'];
      File('$out/faces.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
    for (var i = 0; i < ids.length; i += 14) {
      debugPrint('${i ~/ 14}: ${ids.skip(i).take(14).join(' ')}');
    }
  });
}
