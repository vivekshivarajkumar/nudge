import 'package:flutter/material.dart';

import '../widgets/cute_icons.dart';

/// Rows of tiny open locks behind the hidden chats, so nobody forgets that
/// they are showing.
class OpenLocksPainter extends CustomPainter {
  final Color color;
  const OpenLocksPainter(this.color);

  static const _across = 58.0, _down = 50.0, _size = 21.0;

  @override
  void paint(Canvas canvas, Size size) {
    var row = 0;
    for (var y = 20.0; y < size.height; y += _down, row++) {
      for (
        var x = row.isEven ? 14.0 : 14 + _across / 2;
        x < size.width;
        x += _across
      ) {
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(row.isEven ? -.16 : .16);
        canvas.scale(_size / 24);
        paintCute(canvas, Cute.unlock, color, color, false);
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(OpenLocksPainter old) => old.color != color;
}
