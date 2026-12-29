import 'dart:math';

import 'package:flutter/material.dart';

import '../widgets/cute_icons.dart';

/// Plain line icons for looks without the cute ones, on a 24 by 24 grid. The
/// width, the ends and the joins make them belong to a look.
class LineIcons {
  final double width;
  final StrokeCap cap;
  final StrokeJoin join;
  const LineIcons({
    this.width = 1.8,
    this.cap = StrokeCap.round,
    this.join = StrokeJoin.round,
  });

  bool get _sharp => join != StrokeJoin.round;

  void paint(Canvas c, Cute icon, Color ink, bool filled) {
    final pen = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = width
      ..strokeCap = cap
      ..strokeJoin = join;
    final fill = Paint()..color = ink;
    void lines(List<List<double>> all) {
      final p = Path();
      for (final l in all) {
        p.moveTo(l[0], l[1]);
        for (var i = 2; i < l.length; i += 2) {
          p.lineTo(l[i], l[i + 1]);
        }
      }
      c.drawPath(p, pen);
    }

    void ring(double x, double y, double r) =>
        c.drawCircle(Offset(x, y), r, pen);
    void dot(double x, double y, double r) => _sharp
        ? c.drawRect(
            Rect.fromCenter(center: Offset(x, y), width: r * 2, height: r * 2),
            fill,
          )
        : c.drawCircle(Offset(x, y), r, fill);
    void box(double l, double t, double r, double b, double round) =>
        c.drawRRect(
          RRect.fromLTRBR(l, t, r, b, Radius.circular(_sharp ? 0 : round)),
          pen,
        );
    void shape(Path p, {bool solid = false}) {
      if (solid) c.drawPath(p, fill);
      c.drawPath(p, pen);
    }

    void lockBody() {
      box(5, 11, 19, 20.5, 2.5);
      dot(12, 15.7, 1.3);
    }

    switch (icon) {
      case Cute.chats:
        shape(
          Path()..addPolygon(const [
            Offset(3.5, 4.5),
            Offset(20.5, 4.5),
            Offset(20.5, 16.5),
            Offset(11, 16.5),
            Offset(6.5, 20.5),
            Offset(6.5, 16.5),
            Offset(3.5, 16.5),
          ], true),
          solid: filled,
        );
      case Cute.profile:
        ring(12, 8, 4);
        if (filled) c.drawCircle(const Offset(12, 8), 4, fill);
        shape(
          Path()
            ..moveTo(4, 20.5)
            ..cubicTo(4, 16, 7.5, 14.5, 12, 14.5)
            ..cubicTo(16.5, 14.5, 20, 16, 20, 20.5),
          solid: filled,
        );
      case Cute.search:
        ring(10.5, 10.5, 6.2);
        lines([
          [15.2, 15.2, 20.5, 20.5],
        ]);
      case Cute.add:
        lines([
          [12, 4.5, 12, 19.5],
          [4.5, 12, 19.5, 12],
        ]);
      case Cute.group:
        ring(8.5, 9.5, 3.4);
        shape(
          Path()
            ..moveTo(2, 20.5)
            ..cubicTo(2, 16.6, 4.8, 15.4, 8.5, 15.4)
            ..cubicTo(12.2, 15.4, 15, 16.6, 15, 20.5),
        );
        shape(
          Path()
            ..moveTo(15.6, 15.4)
            ..cubicTo(19.6, 15.4, 22, 16.8, 22, 20.5),
        );
        lines([
          [18.5, 3.5, 18.5, 10.5],
          [15, 7, 22, 7],
        ]);
      case Cute.back:
        lines([
          [14.8, 5, 8, 12, 14.8, 19],
        ]);
      case Cute.forward:
        lines([
          [9.2, 5, 16, 12, 9.2, 19],
        ]);
      case Cute.close:
        lines([
          [6, 6, 18, 18],
          [18, 6, 6, 18],
        ]);
      case Cute.check:
        lines([
          [4.5, 12.5, 9.8, 17.8, 19.5, 6.8],
        ]);
      case Cute.seen:
        lines([
          [1.8, 12.5, 6.6, 17.3, 15.4, 7],
          [11.2, 16.2, 12.6, 17.3, 22, 7],
        ]);
      case Cute.waiting:
        ring(12, 12, 8.2);
        lines([
          [12, 7.2, 12, 12.4, 15.6, 14.4],
        ]);
      case Cute.send:
        shape(
          Path()..addPolygon(const [
            Offset(4, 4.5),
            Offset(20.5, 12),
            Offset(4, 19.5),
            Offset(7, 12),
          ], true),
          solid: filled,
        );
        lines([
          [7, 12, 13, 12],
        ]);
      case Cute.sticker:
        shape(
          Path()..addPolygon(const [
            Offset(4, 4),
            Offset(20, 4),
            Offset(20, 14),
            Offset(14, 20),
            Offset(4, 20),
          ], true),
          solid: filled,
        );
        if (!filled) {
          lines([
            [20, 14, 14, 14, 14, 20],
          ]);
        }
      case Cute.gif:
        box(3, 5.5, 21, 18.5, 2.5);
        lines([
          [9.8, 10, 6.4, 10, 6.4, 14.2, 9.8, 14.2, 9.8, 12.2, 8.6, 12.2],
          [12.4, 9.4, 12.4, 14.8],
          [18, 10, 15, 10, 15, 14.8],
          [15, 12.3, 17.4, 12.3],
        ]);
      case Cute.keyboard:
        box(2.8, 6, 21.2, 18.4, 2);
        for (final x in [6.6, 10.2, 13.8, 17.4]) {
          dot(x, 10, .9);
        }
        lines([
          [7.5, 14.6, 16.5, 14.6],
        ]);
      case Cute.palette:
        shape(
          Path()
            ..moveTo(12, 3.5)
            ..cubicTo(6.8, 3.5, 3.2, 7.3, 3.2, 12)
            ..cubicTo(3.2, 16.8, 7, 20.5, 11.4, 20.5)
            ..cubicTo(13.4, 20.5, 13.6, 18.9, 12.9, 17.7)
            ..cubicTo(12, 16, 13.1, 14.6, 14.9, 14.6)
            ..lineTo(17.2, 14.6)
            ..cubicTo(19.5, 14.6, 20.8, 13, 20.8, 11)
            ..cubicTo(20.8, 6.6, 16.8, 3.5, 12, 3.5)
            ..close(),
        );
        for (final (x, y) in const [(7.6, 11.4), (10.4, 7.6), (15.0, 8.0)]) {
          dot(x, y, 1.15);
        }
      case Cute.nudge:
        shape(
          lineHeart(const Rect.fromLTRB(3.4, 4.2, 20.6, 20)),
          solid: filled,
        );
      case Cute.bell:
        shape(
          Path()
            ..moveTo(5, 17)
            ..cubicTo(6.8, 15, 6.6, 13, 6.6, 10.4)
            ..cubicTo(6.6, 6.8, 8.8, 4.4, 12, 4.4)
            ..cubicTo(15.2, 4.4, 17.4, 6.8, 17.4, 10.4)
            ..cubicTo(17.4, 13, 17.2, 15, 19, 17)
            ..close(),
          solid: filled,
        );
        lines([
          [9.8, 20.2, 14.2, 20.2],
        ]);
      case Cute.pin:
        shape(
          Path()..addPolygon(const [
            Offset(8.5, 3.8),
            Offset(15.5, 3.8),
            Offset(14.6, 10),
            Offset(17.8, 14),
            Offset(6.2, 14),
            Offset(9.4, 10),
          ], true),
          solid: filled,
        );
        lines([
          [12, 14, 12, 20.8],
        ]);
      case Cute.lock:
        lockBody();
        c.drawPath(
          Path()
            ..moveTo(8, 11)
            ..lineTo(8, 8)
            ..arcToPoint(const Offset(16, 8), radius: const Radius.circular(4))
            ..lineTo(16, 11),
          pen,
        );
      case Cute.shield:
        shape(
          Path()
            ..moveTo(12, 3)
            ..lineTo(19.5, 5.8)
            ..lineTo(19.5, 11.5)
            ..cubicTo(19.5, 16, 16.4, 19.2, 12, 21)
            ..cubicTo(7.6, 19.2, 4.5, 16, 4.5, 11.5)
            ..lineTo(4.5, 5.8)
            ..close(),
          solid: filled,
        );
        if (!filled) {
          lines([
            [8.4, 11.8, 11, 14.4, 15.6, 9.2],
          ]);
        }
      case Cute.unlock:
        lockBody();
        c.drawPath(
          Path()
            ..moveTo(8, 11)
            ..lineTo(8, 7)
            ..arcToPoint(
              const Offset(15.8, 5.8),
              radius: const Radius.circular(4),
            ),
          pen,
        );
      case Cute.trash:
        lines([
          [4, 6.6, 20, 6.6],
          [9, 6.4, 9, 3.8, 15, 3.8, 15, 6.4],
          [6, 6.8, 7, 20.4, 17, 20.4, 18, 6.8],
          [10.2, 10.4, 10.2, 16.6],
          [13.8, 10.4, 13.8, 16.6],
        ]);
      case Cute.copy:
        box(8.5, 8.5, 20.2, 20.2, 2);
        lines([
          [5.4, 15.4, 3.8, 15.4, 3.8, 3.8, 15.4, 3.8, 15.4, 5.4],
        ]);
      case Cute.edit:
        shape(
          Path()..addPolygon(const [
            Offset(4, 20),
            Offset(5, 15.6),
            Offset(16.2, 4.4),
            Offset(19.6, 7.8),
            Offset(8.4, 19),
          ], true),
        );
        lines([
          [13.6, 7, 17, 10.4],
        ]);
      case Cute.sound:
        shape(
          Path()..addPolygon(const [
            Offset(3.6, 9.4),
            Offset(7.4, 9.4),
            Offset(12, 5),
            Offset(12, 19),
            Offset(7.4, 14.6),
            Offset(3.6, 14.6),
          ], true),
          solid: filled,
        );
        for (final r in [4.0, 7.6]) {
          c.drawArc(
            Rect.fromCircle(center: const Offset(12.6, 12), radius: r),
            -pi / 4,
            pi / 2,
            false,
            pen,
          );
        }
      case Cute.shop:
        shape(
          Path()..addPolygon(const [
            Offset(5, 8),
            Offset(19, 8),
            Offset(20.2, 20.4),
            Offset(3.8, 20.4),
          ], true),
        );
        c.drawPath(
          Path()
            ..moveTo(8.6, 10.8)
            ..lineTo(8.6, 7)
            ..arcToPoint(
              const Offset(15.4, 7),
              radius: const Radius.circular(3.4),
            )
            ..lineTo(15.4, 10.8),
          pen,
        );
      case Cute.camera:
        shape(
          Path()..addPolygon(const [
            Offset(3, 7.4),
            Offset(7.6, 7.4),
            Offset(9.2, 4.6),
            Offset(14.8, 4.6),
            Offset(16.4, 7.4),
            Offset(21, 7.4),
            Offset(21, 19.4),
            Offset(3, 19.4),
          ], true),
        );
        ring(12, 13.2, 3.4);
      case Cute.share:
        lines([
          [8.2, 10.8, 15.8, 6.6],
          [8.2, 13.2, 15.8, 17.4],
        ]);
        ring(6, 12, 2.5);
        ring(18, 5.5, 2.5);
        ring(18, 18.5, 2.5);
    }
  }
}

/// A plain heart that fills [r].
Path lineHeart(Rect r) {
  final w = r.width, h = r.height;
  Offset at(double x, double y) => Offset(r.left + x * w, r.top + y * h);
  final p = Path()..moveTo(at(.5, 1).dx, at(.5, 1).dy);
  void curve(double a, double b, double c, double d, double e, double f) =>
      p.cubicTo(
        at(a, b).dx,
        at(a, b).dy,
        at(c, d).dx,
        at(c, d).dy,
        at(e, f).dx,
        at(e, f).dy,
      );
  curve(.2, .78, 0, .56, 0, .3);
  curve(0, .1, .14, 0, .27, 0);
  curve(.38, 0, .46, .07, .5, .17);
  curve(.54, .07, .62, 0, .73, 0);
  curve(.86, 0, 1, .1, 1, .3);
  curve(1, .56, .8, .78, .5, 1);
  return p..close();
}
