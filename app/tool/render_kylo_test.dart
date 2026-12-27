// Kylo in every color, mood and size: OUT=/folder flutter test tool/render_kylo_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/chats/kylo_cover.dart';
import 'package:nudge/emoji/kylo_reaction.dart';
import 'package:nudge/stickers/art/orb_replies.dart';
import 'package:nudge/widgets/nudge_orb.dart';

void main() {
  testWidgets('kylo', (t) async {
    t.view.physicalSize = const Size(1680, 1240);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final key = GlobalKey();
    await t.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: const Color(0xFFF4F1FB),
            child: Column(
              children: [
                Row(
                  children: [
                    for (final orb in Orb.values)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: NudgeOrb(size: 225, orb: orb),
                      ),
                  ],
                ),
                for (final gaze in [-1.0, 1.0])
                  Row(
                    children: [
                      for (final (i, mood) in OrbMood.values.indexed)
                        Padding(
                          padding: const EdgeInsets.all(7),
                          child: NudgeOrb(
                            size: 150,
                            gaze: gaze,
                            mood: mood,
                            orb: mood == OrbMood.love
                                ? Orb.rose
                                : mood == OrbMood.angry
                                ? Orb.ember
                                : Orb.cast[i % 4],
                          ),
                        ),
                    ],
                  ),
                Row(
                  children: [
                    for (final r in KyloReaction.values)
                      for (final t in [0.0, .3])
                        CustomPaint(
                          size: const Size.square(116),
                          painter: _Act((c) => r.paint(c, t)),
                        ),
                    ColoredBox(
                      color: const Color(0xFF48218B),
                      child: CustomPaint(
                        size: const Size(223, 180),
                        painter: KyloFriends(),
                      ),
                    ),
                    for (final r in [OrbReply.ayo, OrbReply.oops])
                      CustomPaint(
                        size: const Size.square(100),
                        painter: _Act((c) => r.paint(c, 0)),
                      ),
                  ],
                ),
                CustomPaint(
                  size: const Size(400, 200),
                  painter: const KyloCover('abc', night: false),
                ),
                for (final size in [48.0, 25.0])
                  ColoredBox(
                    color: size < 40 ? const Color(0xFF1B1530) : Colors.white,
                    child: Row(
                      children: [
                        for (final (i, mood) in OrbMood.values.indexed)
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: NudgeOrb(
                              size: size,
                              mood: mood,
                              orb: Orb.values[i % 6],
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    await t.runAsync(() async {
      final box =
          key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await box.toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      File('${Platform.environment['OUT'] ?? 'build'}/kylo.png')
          .writeAsBytesSync(png!.buffer.asUint8List());
    });
  });
}

class _Act extends CustomPainter {
  final void Function(Canvas) draw;
  _Act(this.draw);
  @override
  void paint(Canvas canvas, Size size) => draw(canvas);
  @override
  bool shouldRepaint(_Act old) => true;
}
