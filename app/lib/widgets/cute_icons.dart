import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Nudge's own icon set, drawn on a 24x24 grid with soft 2-unit strokes.
enum Cute {
  chats,
  profile,
  search,
  add,
  back,
  forward,
  close,
  check,
  waiting,
  send,
  sticker,
  gif,
  keyboard,
  palette,
  nudge,
  bell,
  pin,
  lock,
  unlock,
  trash,
  copy,
  edit,
  moon,
  sound,
  shop,
  camera,
  share,
  seen,
}

class CuteIcon extends StatelessWidget {
  const CuteIcon(
    this.icon, {
    super.key,
    this.size = 24,
    required this.color,
    this.accent,
    this.filled = false,
    this.semanticLabel,
  });

  final Cute icon;
  final double size;
  final Color color;

  /// Small hearts and blush. Defaults to a soft tint of [color].
  final Color? accent;

  /// The selected state: a solid shape, often with a face.
  final bool filled;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final skin = Theme.of(context).extension<Skin>();
    final soft =
        accent ??
        (skin == null ||
                color == Colors.white ||
                color == skin.accent && skin.isLight
            ? color.withValues(alpha: color.a * .35)
            : skin.isLight
            ? skin.accent
            : const Color(0xFFFF7FA5));
    final art = CustomPaint(
      size: Size.square(size),
      painter: _CutePainter(icon, color, soft, filled),
    );
    return semanticLabel == null
        ? ExcludeSemantics(child: art)
        : Semantics(label: semanticLabel, image: true, child: art);
  }
}

class _CutePainter extends CustomPainter {
  const _CutePainter(this.icon, this.color, this.accent, this.filled);
  final Cute icon;
  final Color color, accent;
  final bool filled;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    paintCute(canvas, icon, color, accent, filled);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CutePainter old) =>
      old.icon != icon ||
      old.color != color ||
      old.accent != accent ||
      old.filled != filled;
}

/// Draws [icon] on a 24x24 grid.
void paintCute(Canvas c, Cute icon, Color color, Color accent, bool filled) {
  // The layer lets filled icons cut their faces out of the solid shape.
  if (filled) c.saveLayer(const Rect.fromLTWH(-2, -2, 28, 28), Paint());
  _Pen(c, color, accent, filled).draw(icon);
  if (filled) c.restore();
}

/// A plump heart centred on [x],[y] and [w] wide.
Path _heart(double x, double y, double w) {
  final p = Path()
    ..moveTo(0, -.27)
    ..cubicTo(.05, -.38, .15, -.44, .26, -.44)
    ..cubicTo(.41, -.44, .5, -.32, .5, -.16)
    ..cubicTo(.5, .1, .28, .28, .08, .42)
    ..cubicTo(.03, .455, -.03, .455, -.08, .42)
    ..cubicTo(-.28, .28, -.5, .1, -.5, -.16)
    ..cubicTo(-.5, -.32, -.41, -.44, -.26, -.44)
    ..cubicTo(-.15, -.44, -.05, -.38, 0, -.27)
    ..close();
  return p.transform(
    (Matrix4.translationValues(x, y, 0)..scaleByDouble(w, w, 1, 1)).storage,
  );
}

/// A closed shape through [pts] with every corner softened by [r].
Path _soft(List<Offset> pts, double r) {
  final p = Path();
  for (var i = 0; i < pts.length; i++) {
    final at = pts[i];
    final before = pts[(i - 1 + pts.length) % pts.length] - at;
    final after = pts[(i + 1) % pts.length] - at;
    final a = at + before / before.distance * math.min(r, before.distance / 2);
    final b = at + after / after.distance * math.min(r, after.distance / 2);
    i == 0 ? p.moveTo(a.dx, a.dy) : p.lineTo(a.dx, a.dy);
    p.quadraticBezierTo(at.dx, at.dy, b.dx, b.dy);
  }
  return p..close();
}

Path _box(double l, double t, double r, double b, double radius) => Path()
  ..addRRect(
    RRect.fromRectAndRadius(Rect.fromLTRB(l, t, r, b), Radius.circular(radius)),
  );

Path _circle(double x, double y, double r) =>
    Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));

Path _line(double x1, double y1, double x2, double y2) => Path()
  ..moveTo(x1, y1)
  ..lineTo(x2, y2);

/// A curve from side to side that sags by [sag] in the middle.
Path _smile(double x, double y, double w, double sag) => Path()
  ..moveTo(x - w / 2, y)
  ..cubicTo(
    x - w * .3,
    y + sag * 4 / 3,
    x + w * .3,
    y + sag * 4 / 3,
    x + w / 2,
    y,
  );

class _Pen {
  _Pen(this.c, this.color, this.accent, this.filled);
  final Canvas c;
  final Color color, accent;
  final bool filled;

  Paint _stroke(double w) => Paint()
    ..color = color
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  void line(Path p, [double w = 2]) => c.drawPath(p, _stroke(w));
  void solid(Path p) => c.drawPath(p, Paint()..color = color);

  /// The main shape: an outline, or solid when selected.
  void body(Path p) {
    if (filled) solid(p);
    line(p);
  }

  /// Marks on top of the body: ink on an outline, cut out of a solid.
  void mark(Path p, [double w = 1.6]) => c.drawPath(p, _cut(_stroke(w), 1));
  void dot(Path p) => c.drawPath(p, _cut(Paint()..color = color, 1));

  /// Blush and little hearts in the second colour.
  void tint(Path p) {
    if (filled) {
      c.drawPath(
        p,
        Paint()
          ..color = Colors.black.withValues(alpha: .62)
          ..blendMode = BlendMode.dstOut,
      );
    }
    c.drawPath(p, Paint()..color = accent);
  }

  Paint _cut(Paint p, double a) => filled
      ? (p
          ..color = Colors.black.withValues(alpha: a)
          ..blendMode = BlendMode.dstOut)
      : p;

  /// Two eyes [gap] apart and a smile between them.
  void face(double x, double y, double gap, {double eye = 1.1}) {
    for (final s in [-1, 1]) {
      dot(
        Path()..addOval(
          Rect.fromCenter(
            center: Offset(x + s * gap / 2, y),
            width: eye * 2,
            height: eye * 2.3,
          ),
        ),
      );
    }
    mark(_smile(x, y + 1.2, gap * .42, gap * .2), 1.3);
  }

  void blush(double x, double y, double gap, [double r = 1.2]) {
    for (final s in [-1, 1]) {
      tint(
        Path()..addOval(
          Rect.fromCenter(
            center: Offset(x + s * gap / 2, y),
            width: r * 2.2,
            height: r * 1.5,
          ),
        ),
      );
    }
  }

  void tilted(double degrees, VoidCallback draw) {
    c.save();
    c.translate(12, 12);
    c.rotate(degrees * math.pi / 180);
    c.translate(-12, -12);
    draw();
    c.restore();
  }

  void draw(Cute icon) {
    switch (icon) {
      case Cute.chats:
        body(
          Path()
            ..moveTo(12, 3.4)
            ..cubicTo(17.6, 3.4, 21.4, 6.4, 21.4, 10.9)
            ..cubicTo(21.4, 15.4, 17.6, 18.4, 12, 18.4)
            ..cubicTo(11, 18.4, 10.1, 18.3, 9.2, 18.1)
            ..cubicTo(8, 19.6, 6.4, 20.5, 4.9, 20.7)
            ..cubicTo(4.3, 20.8, 4.1, 20.2, 4.4, 19.8)
            ..cubicTo(5, 18.9, 5.2, 17.8, 5.1, 16.5)
            ..cubicTo(3.5, 15.1, 2.6, 13.2, 2.6, 10.9)
            ..cubicTo(2.6, 6.4, 6.4, 3.4, 12, 3.4)
            ..close(),
        );
        if (filled) {
          blush(12, 12.3, 12.6);
          face(12, 10, 7.4, eye: 1.2);
        } else {
          tint(_heart(12, 11.2, 7.6));
        }
      case Cute.profile:
        body(_circle(12, 7.8, 4.7));
        body(
          Path()
            ..moveTo(12, 16)
            ..cubicTo(16.3, 16, 19.3, 17.3, 19.9, 19.2)
            ..cubicTo(20.2, 20.3, 19.4, 21, 18.3, 21)
            ..lineTo(5.7, 21)
            ..cubicTo(4.6, 21, 3.8, 20.3, 4.1, 19.2)
            ..cubicTo(4.7, 17.3, 7.7, 16, 12, 16)
            ..close(),
        );
        if (filled) {
          blush(12, 9.3, 7.4, 1);
          face(12, 7.4, 4.6, eye: .9);
        } else {
          face(12, 7.2, 4, eye: .75);
        }
      case Cute.search:
        body(_circle(10.4, 10.4, 7.2));
        line(_line(16.2, 16.2, 20.6, 20.6), 2.8);
        tint(_heart(10.4, 10.8, 7));
      case Cute.add:
        line(_line(12, 5, 12, 19), 2.6);
        line(_line(5, 12, 19, 12), 2.6);
      case Cute.back:
        _chevron(-1);
      case Cute.forward:
        _chevron(1);
      case Cute.close:
        line(_line(6.4, 6.4, 17.6, 17.6), 2.6);
        line(_line(17.6, 6.4, 6.4, 17.6), 2.6);
      case Cute.seen:
        line(
          Path()
            ..moveTo(1, 12.8)
            ..lineTo(5.6, 17.4)
            ..lineTo(14.6, 6.9),
          2.6,
        );
        line(
          Path()
            ..moveTo(11.6, 16)
            ..lineTo(13, 17.4)
            ..lineTo(22.8, 6.9),
          2.6,
        );
      case Cute.check:
        line(
          Path()
            ..moveTo(4.6, 12.8)
            ..lineTo(8.8, 17)
            ..quadraticBezierTo(9.6, 17.7, 10.3, 16.9)
            ..lineTo(19.4, 6.9),
          2.6,
        );
      case Cute.waiting:
        body(_circle(12, 12, 8.8));
        mark(
          Path()
            ..moveTo(12, 7.2)
            ..lineTo(12, 12.2)
            ..lineTo(15.2, 14.2),
          2,
        );
      case Cute.send:
        body(
          _soft(const [
            Offset(2.6, 3.4),
            Offset(22.6, 12),
            Offset(2.6, 20.6),
            Offset(5.8, 12),
          ], 3),
        );
        mark(_line(filled ? 2 : 6.4, 12, 12.4, 12), 2);
      case Cute.sticker:
        body(
          Path()
            ..moveTo(9, 3)
            ..lineTo(15, 3)
            ..cubicTo(19, 3, 21, 5, 21, 9)
            ..lineTo(21, 13)
            ..cubicTo(21, 14.2, 20.6, 15, 19.8, 15.8)
            ..lineTo(15.8, 19.8)
            ..cubicTo(15, 20.6, 14.2, 21, 13, 21)
            ..lineTo(9, 21)
            ..cubicTo(5, 21, 3, 19, 3, 15)
            ..lineTo(3, 9)
            ..cubicTo(3, 5, 5, 3, 9, 3)
            ..close(),
        );
        final fold = Path()
          ..moveTo(20.6, 14.2)
          ..lineTo(17.6, 14.2)
          ..cubicTo(15.2, 14.2, 14.2, 15.2, 14.2, 17.6)
          ..lineTo(14.2, 20.6);
        mark(fold, 1.8);
        face(11, 9, 6.4);
      case Cute.gif:
        body(_box(2.2, 4.8, 21.8, 19.2, 5.4));
        mark(
          Path()
            ..moveTo(9.6, 9.9)
            ..cubicTo(8.4, 8.6, 5.6, 9, 5.6, 12)
            ..cubicTo(5.6, 15, 9.8, 15.4, 9.8, 12.4)
            ..lineTo(8.3, 12.4),
          1.7,
        );
        mark(_line(13, 9.3, 13, 14.7), 1.7);
        mark(
          Path()
            ..moveTo(18.6, 9.3)
            ..lineTo(16.2, 9.3)
            ..lineTo(16.2, 14.7)
            ..moveTo(16.2, 12.1)
            ..lineTo(18.1, 12.1),
          1.7,
        );
      case Cute.keyboard:
        body(_box(2.2, 5, 21.8, 19, 5));
        for (final x in [6.9, 10.3, 13.7, 17.1]) {
          dot(_circle(x, 9.8, 1.15));
        }
        dot(_circle(6.9, 14.2, 1.15));
        dot(_circle(17.1, 14.2, 1.15));
        mark(_line(10.4, 14.2, 13.6, 14.2), 2.2);
      case Cute.palette:
        body(
          Path()
            ..moveTo(12, 3)
            ..cubicTo(6.6, 3, 2.8, 6.9, 2.8, 12)
            ..cubicTo(2.8, 17.1, 6.8, 21, 11.6, 21)
            ..cubicTo(13.6, 21, 14.4, 19.8, 14, 18.4)
            ..cubicTo(13.6, 16.8, 14.5, 15.6, 16.1, 15.6)
            ..lineTo(17.8, 15.6)
            ..cubicTo(20.2, 15.6, 21.2, 14, 21.2, 11.6)
            ..cubicTo(21.2, 6.6, 17.2, 3, 12, 3)
            ..close(),
        );
        dot(_circle(7.2, 12.8, 1.4));
        dot(_circle(9.2, 8.2, 1.4));
        dot(_heart(15.2, 9.4, 5));
      case Cute.nudge:
        // A sideways poke with a burst at the fingertip.
        final hand = Path()
          ..moveTo(2, 11.2)
          ..cubicTo(2, 9.8, 2.7, 9, 3.8, 8.2)
          ..lineTo(8.3, 4.9)
          ..cubicTo(10.1, 3.6, 12, 5.6, 10.6, 7.3)
          ..lineTo(9.5, 8.5)
          ..lineTo(16.8, 8.5)
          ..cubicTo(19.6, 8.5, 19.6, 12.5, 16.8, 12.5)
          ..lineTo(13.6, 12.5)
          ..cubicTo(14.6, 13.3, 14.4, 14.8, 13.4, 15.4)
          ..cubicTo(14.1, 16.6, 13.5, 17.9, 12.4, 18.2)
          ..cubicTo(12.6, 19.6, 11.7, 20.4, 10.2, 20.4)
          ..lineTo(6.5, 20.4)
          ..cubicTo(3.8, 20.4, 2, 18.6, 2, 16)
          ..close();
        if (filled) {
          solid(hand);
          mark(_line(11.4, 12.5, 13.7, 12.5), .65);
          mark(_line(11, 15.4, 13.5, 15.4), .65);
          mark(_line(10.6, 18.2, 12.5, 18.2), .65);
        } else {
          line(hand, 1.7);
        }
        line(_line(20.9, 10.5, 23, 10.5), 1.5);
        line(_line(19.6, 6.7, 21.2, 5.1), 1.5);
        line(_line(19.6, 14.3, 21.2, 15.9), 1.5);
      case Cute.bell:
        tilted(8, () {
          line(_line(12, 2.6, 12, 4), 2.4);
          body(
            Path()
              ..moveTo(12, 4)
              ..cubicTo(7.8, 4, 5.4, 6.9, 5.2, 10.6)
              ..cubicTo(5.1, 13.2, 4.7, 14.2, 3.7, 15.6)
              ..cubicTo(2.8, 17, 3.4, 18.2, 5, 18.2)
              ..lineTo(19, 18.2)
              ..cubicTo(20.6, 18.2, 21.2, 17, 20.3, 15.6)
              ..cubicTo(19.3, 14.2, 18.9, 13.2, 18.8, 10.6)
              ..cubicTo(18.6, 6.9, 16.2, 4, 12, 4)
              ..close(),
          );
          solid(_smile(12, 20.4, 5.6, 2.2)..close());
          blush(12, 13.4, 9, 1);
          face(12, 11, 5.8);
        });
      case Cute.pin:
        tilted(35, () {
          line(_line(12, 16, 12, 22.6), 2.2);
          body(
            Path()
              ..moveTo(8.4, 1.8)
              ..lineTo(15.6, 1.8)
              ..cubicTo(17.6, 1.8, 17.8, 4, 16.6, 5)
              ..cubicTo(15.6, 6, 15.8, 8.6, 17.6, 10.6)
              ..cubicTo(19.8, 13, 19.4, 15.4, 17, 15.4)
              ..lineTo(7, 15.4)
              ..cubicTo(4.6, 15.4, 4.2, 13, 6.4, 10.6)
              ..cubicTo(8.2, 8.6, 8.4, 6, 7.4, 5)
              ..cubicTo(6.2, 4, 6.4, 1.8, 8.4, 1.8)
              ..close(),
          );
          dot(_heart(12, 10.2, 5.6));
        });
      case Cute.lock:
        _lock(false);
      case Cute.unlock:
        _lock(true);
      case Cute.trash:
        line(_smile(12, 6.3, 16.4, -.6), 2.2);
        line(
          Path()
            ..moveTo(9, 5.4)
            ..cubicTo(9, 2.2, 15, 2.2, 15, 5.4),
        );
        body(
          Path()
            ..moveTo(5.6, 9.8)
            ..lineTo(6.4, 18)
            ..cubicTo(6.6, 20.2, 7.8, 21.2, 9.8, 21.2)
            ..lineTo(14.2, 21.2)
            ..cubicTo(16.2, 21.2, 17.4, 20.2, 17.6, 18)
            ..lineTo(18.4, 9.8),
        );
        mark(_line(10, 11.4, 10.3, 16.8), 1.8);
        mark(_line(14, 11.4, 13.7, 16.8), 1.8);
      case Cute.copy:
        line(
          Path()
            ..moveTo(5.8, 15.6)
            ..cubicTo(3.8, 15.4, 2.8, 14.2, 2.8, 12)
            ..lineTo(2.8, 7)
            ..cubicTo(2.8, 4.2, 4.2, 2.8, 7, 2.8)
            ..lineTo(12, 2.8)
            ..cubicTo(14.2, 2.8, 15.4, 3.8, 15.6, 5.8),
        );
        body(_box(8.6, 8.6, 21.2, 21.2, 4.2));
        tint(_heart(14.9, 15.2, 6.6));
      case Cute.edit:
        body(
          _soft(const [
            Offset(3, 21),
            Offset(4.2, 15.2),
            Offset(16.2, 3.2),
            Offset(20.8, 7.8),
            Offset(8.8, 19.8),
          ], 1.8),
        );
        mark(_line(13.6, 6.6, 17.4, 10.4), 1.8);
        solid(_heart(18.4, 18.6, 5.4));
      case Cute.moon:
        body(
          Path()
            ..moveTo(11.2, 3.4)
            ..cubicTo(6.2, 4, 2.8, 7.8, 2.8, 12.4)
            ..cubicTo(2.8, 17.4, 6.8, 21.2, 11.8, 21.2)
            ..cubicTo(16, 21.2, 19.4, 18.8, 20.6, 15.2)
            ..cubicTo(20.9, 14.2, 20, 13.5, 19.1, 13.9)
            ..cubicTo(14.4, 15.8, 10.2, 11.2, 12.4, 5)
            ..cubicTo(12.7, 4, 12.2, 3.3, 11.2, 3.4)
            ..close(),
        );
        mark(_smile(6.8, 11.6, 2.4, .9), 1.4);
        mark(_smile(12.2, 15.2, 2.4, .9), 1.4);
        dot(_circle(8.4, 15.8, .85));
        solid(_heart(18, 6.6, 5.4));
      case Cute.sound:
        body(
          Path()
            ..moveTo(5.2, 8.6)
            ..lineTo(7, 8.6)
            ..lineTo(10.6, 5.4)
            ..cubicTo(11.8, 4.4, 13, 4.9, 13, 6.4)
            ..lineTo(13, 17.6)
            ..cubicTo(13, 19.1, 11.8, 19.6, 10.6, 18.6)
            ..lineTo(7, 15.4)
            ..lineTo(5.2, 15.4)
            ..cubicTo(3.4, 15.4, 2.6, 14.6, 2.6, 12.8)
            ..lineTo(2.6, 11.2)
            ..cubicTo(2.6, 9.4, 3.4, 8.6, 5.2, 8.6)
            ..close(),
        );
        line(
          Path()
            ..moveTo(16.6, 9)
            ..quadraticBezierTo(18.4, 12, 16.6, 15),
        );
        line(
          Path()
            ..moveTo(19.4, 6.4)
            ..quadraticBezierTo(23, 12, 19.4, 17.6),
        );
      case Cute.shop:
        body(
          _soft(const [
            Offset(4.8, 3.2),
            Offset(19.2, 3.2),
            Offset(21, 21),
            Offset(3, 21),
          ], 4),
        );
        dot(_circle(8.4, 8.4, 1.3));
        dot(_circle(15.6, 8.4, 1.3));
        mark(_smile(12, 10.6, 7.2, 2.4), 1.8);
        blush(12, 13.6, 11, 1.1);
      case Cute.share:
        line(_line(7, 12, 16.6, 6.4));
        line(_line(7, 12, 16.6, 17.6));
        dot(
          Path()..addOval(
            Rect.fromCircle(center: const Offset(6, 12), radius: 3.6),
          ),
        );
        dot(_heart(17.4, 6, 8.4));
        dot(
          Path()..addOval(
            Rect.fromCircle(center: const Offset(17.4, 18), radius: 3.6),
          ),
        );
      case Cute.camera:
        body(
          Path()
            ..moveTo(6.6, 6.6)
            ..cubicTo(7.8, 6.6, 8, 3.6, 9.8, 3.6)
            ..lineTo(14.2, 3.6)
            ..cubicTo(16, 3.6, 16.2, 6.6, 17.4, 6.6)
            ..cubicTo(20.4, 6.6, 21.8, 8, 21.8, 11)
            ..lineTo(21.8, 15.8)
            ..cubicTo(21.8, 18.8, 20.4, 20.2, 17.4, 20.2)
            ..lineTo(6.6, 20.2)
            ..cubicTo(3.6, 20.2, 2.2, 18.8, 2.2, 15.8)
            ..lineTo(2.2, 11)
            ..cubicTo(2.2, 8, 3.6, 6.6, 6.6, 6.6)
            ..close(),
        );
        dot(_heart(12, 13.2, 8.4));
    }
  }

  void _chevron(double s) {
    double x(double v) => 12 + s * v;
    line(
      Path()
        ..moveTo(x(-3), 5.2)
        ..lineTo(x(3), 11.2)
        ..quadraticBezierTo(x(3.8), 12, x(3), 12.8)
        ..lineTo(x(-3), 18.8),
      2.6,
    );
  }

  void _lock(bool open) {
    line(
      open
          ? (Path()
              // Swung wide to the side, so it reads as open even when small.
              ..moveTo(15.6, 10.4)
              ..lineTo(15.6, 6.6)
              ..cubicTo(15.6, 1.2, 22.4, 1.2, 22.4, 6.6))
          : (Path()
              ..moveTo(7.4, 10.4)
              ..lineTo(7.4, 7.4)
              ..cubicTo(7.4, 1.4, 16.6, 1.4, 16.6, 7.4)
              ..lineTo(16.6, 10.4)),
      2.2,
    );
    body(_box(3.8, 10.2, 20.2, 21.4, 4.6));
    dot(_heart(12, 16, 6.4));
  }
}

/// The app's mark: one heart with a small face. [open] closes its eyes
/// happily, [beat] is one heartbeat.
class HeartMark extends StatelessWidget {
  const HeartMark({
    super.key,
    this.size = 40,
    required this.color,
    required this.face,
    this.open = 0,
    this.beat = 0,
  });

  final double size;
  final Color color, face;
  final double open, beat;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(size),
      painter: _HeartMarkPainter(
        color,
        face,
        open.clamp(0, 1).toDouble(),
        beat.clamp(0, 1).toDouble(),
      ),
    ),
  );
}

class _HeartMarkPainter extends CustomPainter {
  const _HeartMarkPainter(this.color, this.face, this.open, this.beat);
  final Color color, face;
  final double open, beat;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    canvas.translate(50, 50);
    final k = .9 * (1 + .1 * math.sin(math.pi * beat));
    canvas.scale(k, k);
    canvas.drawPath(_heart(0, 0, 100), Paint()..color = color);
    final pen = Paint()
      ..color = face
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 6.5;
    // Open eyes at rest, happy closed ones while hidden mode is open.
    for (final s in [-1.0, 1.0]) {
      if (open < .5) {
        final squeeze = 1 - open * 1.6;
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(s * 17, -6),
            width: 10,
            height: 15 * squeeze,
          ),
          Paint()..color = face,
        );
      } else {
        final lift = open * 2 - 1;
        canvas.drawPath(_smile(s * 18, -5 + lift, 13, -6 * lift), pen);
      }
    }
    canvas.drawPath(_smile(0, 8, 15, 7), pen);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HeartMarkPainter old) =>
      old.color != color ||
      old.face != face ||
      old.open != open ||
      old.beat != beat;
}
