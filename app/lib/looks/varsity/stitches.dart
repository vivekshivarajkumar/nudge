import 'dart:typed_data';
import 'dart:ui' show PointMode;

import 'package:flutter/material.dart';

const _on = 5.0, _off = 4.0;

/// A straight seam across the middle of its box.
class Seam extends CustomPainter {
  final Color color;
  const Seam(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    canvas.drawRawPoints(
      PointMode.lines,
      Float32List.fromList([
        for (var x = 0.0; x < size.width; x += _on + _off) ...[
          x, y, x + _on, y, //
        ],
      ]),
      Paint()
        ..color = color
        ..strokeWidth = size.height,
    );
  }

  @override
  bool shouldRepaint(Seam old) => old.color != color;
}

/// The stitches along [line], each with the gap behind it about [pitch] long.
List<Path> stitch(Path line, double pitch) => [
  for (final m in line.computeMetrics())
    for (
      var i = 0, count = (m.length / pitch).round().clamp(1, 1000);
      i < count;
      i++
    )
      m.extractPath(m.length / count * i, m.length / count * (i + .56)),
];

/// All of them as one, to draw at once.
Path joined(List<Path> stitches) {
  final out = Path();
  for (final s in stitches) {
    out.addPath(s, Offset.zero);
  }
  return out;
}

final _seams = <RRect, Path>{};

/// Stitches along [r]. A chat paints many of the same size, so they are kept.
Path _along(RRect r) => _seams[r] ??= () {
  if (_seams.length > 80) _seams.clear();
  return joined(stitch(Path()..addRRect(r), _on + _off));
}();

/// A piece of cloth: filled, sewn on, and hemmed with [edge] when it has one.
class Patch extends ShapeDecoration {
  Patch({
    required Color super.color,
    required Color seam,
    Color? edge,
    double corner = 10,
  }) : super(
         shape: SewnBorder(
           seam: seam,
           corner: corner,
           side: edge == null
               ? BorderSide.none
               : BorderSide(color: edge, width: 1.5),
         ),
       );
}

/// Rounded, with a dashed seam just inside the edge.
class SewnBorder extends RoundedRectangleBorder {
  final Color seam;
  final double corner, inset;
  SewnBorder({
    required this.seam,
    this.corner = 10,
    this.inset = 4.5,
    super.side,
  }) : super(borderRadius: BorderRadius.circular(corner));

  /// The cloth as well, for painters.
  void paintOn(Canvas canvas, Rect rect, Color cloth) {
    canvas.drawPath(getOuterPath(rect), Paint()..color = cloth);
    paint(canvas, rect);
  }

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    super.paint(canvas, rect, textDirection: textDirection);
    final inner = (Offset.zero & rect.size).deflate(inset);
    if (inner.shortestSide <= 0) return;
    canvas.save();
    canvas.translate(rect.left, rect.top);
    canvas.drawPath(
      _along(
        RRect.fromRectAndRadius(
          inner,
          Radius.circular((corner - inset).clamp(0, 40)),
        ),
      ),
      Paint()
        ..color = seam
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
    canvas.restore();
  }

  @override
  SewnBorder copyWith({BorderSide? side, BorderRadiusGeometry? borderRadius}) =>
      SewnBorder(
        seam: seam,
        corner: corner,
        inset: inset,
        side: side ?? this.side,
      );

  // Buttons change at once: Material would mix it with a plain corner.
  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) => this;
  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) => b;

  @override
  bool operator ==(Object other) =>
      other is SewnBorder &&
      other.seam == seam &&
      other.corner == corner &&
      other.inset == inset &&
      other.side == side;
  @override
  int get hashCode => Object.hash(seam, corner, inset, side);
}
