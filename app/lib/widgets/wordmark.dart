import 'package:flutter/widgets.dart';

import '../core/theme.dart';

/// Rounded lettering with a smiling u. Scale the artwork as a unit so the
/// descender and the two eyes stay aligned in both the title and the toolbar.
class Wordmark extends StatelessWidget {
  final double width;
  const Wordmark({super.key, this.width = 164});

  @override
  Widget build(BuildContext context) => Semantics(
    label: Brand.name,
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: CustomPaint(
        size: Size(width, width * 64 / 212),
        painter: const _Lettering(),
      ),
    ),
  );
}

class _Lettering extends CustomPainter {
  const _Lettering();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 212);
    final stroke = Paint()
      ..color = const Color(0xFFFFFFFF)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(
      Path()
        ..moveTo(6, 44)
        ..lineTo(6, 8)
        ..quadraticBezierTo(6, 4, 9, 8)
        ..lineTo(32, 42)
        ..quadraticBezierTo(35, 46, 35, 42)
        ..lineTo(35, 6)
        ..moveTo(51, 18)
        ..lineTo(51, 31)
        ..cubicTo(51, 49, 77, 49, 77, 31)
        ..lineTo(77, 18)
        ..moveTo(77, 31)
        ..lineTo(77, 44)
        ..moveTo(120, 6)
        ..lineTo(120, 44)
        ..moveTo(163, 18)
        ..lineTo(163, 44)
        ..cubicTo(163, 58, 151, 62, 139, 56),
      stroke,
    );
    for (final x in [106.5, 149.5]) {
      canvas.drawCircle(Offset(x, 31), 13.5, stroke);
    }
    canvas.drawPath(
      Path()
        ..moveTo(180, 32)
        ..lineTo(206, 29)
        ..cubicTo(204, 10, 178, 12, 178, 31)
        ..cubicTo(178, 45, 193, 48, 203, 41),
      stroke..strokeWidth = 8.5,
    );
    final white = Paint()..color = const Color(0xFFFFFFFF);
    for (final x in [60.5, 67.5]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 27), width: 4.3, height: 6.3),
        white,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Lettering old) => false;
}
