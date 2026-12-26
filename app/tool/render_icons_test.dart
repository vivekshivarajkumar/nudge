// Renders the icon set to a PNG so it can be looked at.
// flutter test --no-pub tool/render_icons_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/widgets/cute_icons.dart';

const _out = 'build/art';
const _white = Colors.white, _night = Color(0xFF17133A);
const _berry = Color(0xFFD42560), _marigold = Color(0xFFFFB627);

Future<void> _save(String name, Size s, void Function(Canvas) draw) async {
  final rec = ui.PictureRecorder();
  draw(Canvas(rec));
  final image = await rec.endRecording().toImage(
    s.width.round(),
    s.height.round(),
  );
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  File('$_out/$name.png')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
}

void main() {
  testWidgets('icons', (t) async {
    await t.runAsync(() async {
      // Per icon: normal and filled at 96px, then both at 24px x3.
      Future<void> sheet(String name, List<Cute> icons) =>
          _save(name, Size(7 * 240, 4 * 200), (c) {
            for (final (i, icon) in icons.indexed) {
              final dark = i >= 14;
              final x = i % 7 * 240.0, y = i ~/ 7 * 200.0;
              c.drawRect(
                Rect.fromLTWH(x, y, 240, 200),
                Paint()..color = dark ? _night : _white,
              );
              final color = dark ? _marigold : _berry;
              void at(double dx, double dy, double px, bool filled) {
                c.save();
                c.translate(x + dx, y + dy);
                c.scale(px / 24);
                paintCute(c, icon, color, color.withValues(alpha: .35), filled);
                c.restore();
              }

              at(14, 10, 96, false);
              at(126, 10, 96, true);
              at(26, 116, 72, false);
              at(138, 116, 72, true);
            }
          });
      final all = Cute.values;
      await sheet('icons_a', [...all.take(14), ...all.take(14)]);
      await sheet('icons_b', [...all.skip(12), ...all.skip(12)]);

      // True size, as on a screen with no scaling: 24px and 16px.
      await _save('icons_small', const Size(26 * 40, 200), (c) {
        c.drawRect(
          const Rect.fromLTWH(0, 0, 1040, 100),
          Paint()..color = _white,
        );
        c.drawRect(
          const Rect.fromLTWH(0, 100, 1040, 100),
          Paint()..color = _night,
        );
        for (final (i, icon) in all.indexed) {
          for (final (row, y) in [12.0, 56.0, 112.0, 156.0].indexed) {
            c.save();
            c.translate(i * 40 + 6, y);
            final ink = row < 2 ? const Color(0xFF2B1A22) : _marigold;
            paintCute(
              c,
              icon,
              ink,
              row < 2 ? _berry : ink.withValues(alpha: .35),
              row.isOdd,
            );
            c.restore();
          }
        }
      });
    });
  });

  testWidgets('heart mark', (t) async {
    await t.runAsync(() async {
      await _save('heart_mark', const Size(6 * 250, 640), (c) {
        void mark(
          Offset at,
          double size,
          Color color,
          Color face,
          double open,
          double beat,
        ) {
          c.save();
          c.translate(at.dx, at.dy);
          c.drawRect(
            Offset.zero & Size.square(size),
            Paint()
              ..color = const Color(0x33888888)
              ..style = PaintingStyle.stroke,
          );
          final w = HeartMark(
            size: size,
            color: color,
            face: face,
            open: open,
            beat: beat,
          );
          final paint =
              (w.build(_NoContext()) as ExcludeSemantics).child as CustomPaint;
          paint.painter!.paint(c, Size.square(size));
          c.restore();
        }

        const states = [
          (0.0, 0.0),
          (.25, .0),
          (.5, 0.0),
          (.75, 0.0),
          (1.0, 0.0),
          (1.0, .5),
        ];
        for (final (row, dark) in [false, true].indexed) {
          c.drawRect(
            Rect.fromLTWH(0, row * 320, 1500, 320),
            Paint()..color = dark ? _night : _white,
          );
          for (final (i, (open, beat)) in states.indexed) {
            final color = dark ? _marigold : _berry;
            final face = dark ? _night : _white;
            mark(
              Offset(i * 250 + 15, row * 320 + 10),
              220,
              color,
              face,
              open,
              beat,
            );
            mark(
              Offset(i * 250 + 30, row * 320 + 250),
              38,
              color,
              face,
              open,
              beat,
            );
            mark(
              Offset(i * 250 + 90, row * 320 + 240),
              60,
              color,
              face,
              open == 1 ? 0 : open,
              .5,
            );
          }
        }
      });
    });
  });
}

class _NoContext implements BuildContext {
  @override
  dynamic noSuchMethod(Invocation i) => null;
}
