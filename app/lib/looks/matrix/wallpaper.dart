import 'package:flutter/widgets.dart';

import '../../chats/chat_themes.dart';
import '../../core/theme.dart';

/// Same order as chatThemes. Each pattern is made of terminal characters.
const _terminal = [
  ('Shell', ''),
  ('Amber', '>>'),
  ('Phosphor', '01'),
  ('Kernel', '_'),
  ('Pulse', '<3'),
  ('Uplink', '^3'),
  ('Mail', '[@]'),
  ('Pair', '(3)'),
  ('Duplex', '3:3'),
  ('Cloud', '{3}'),
  ('Refresh', '++'),
  ('Echo', '<<3'),
  ('Stealth', '[3]'),
  ('Laser', '/3/'),
  ('Lunar', '(*)'),
  ('Gold', '0x3'),
  ('Score', '|6|'),
  ('Java', 'c[_]'),
  ('Stream', '[>]'),
  ('Audio', '|i|'),
  ('Route', '->'),
  ('Source', '{ }'),
  ('Burst', '*!'),
  ('Waves', '~~'),
  ('Rain', '0/1'),
  ('Root', './'),
  ('Trace', '::'),
  ('Cosmos', '.*'),
  ('Spark', '-*-'),
  ('RGB', '#FF'),
  ('Mesh', '<#>'),
];

ChatTheme terminalWallpaper(int i, Skin app) {
  final base = chatThemes[i];
  final (name, token) = _terminal[i];
  final tint = switch (i) {
    1 => const Color(0xFFFFAD14),
    2 => app.accent,
    3 => const Color(0xFF496CE8),
    _ => base.skin?.accent ?? app.page,
  };
  final tone = Color.lerp(app.accent, tint, app.isLight ? .56 : .64)!;
  final ground = Color.lerp(app.page, tint, i == 0 ? 0 : .045)!;
  return ChatTheme.styled(
    name,
    [ground, Color.lerp(ground, tint, i == 0 ? 0 : .04)!],
    app,
    base.art,
    token.isEmpty ? null : _Terminal(token, tone, app.isLight),
  );
}

/// A quiet, stationary version of the falling code on Home. One paragraph
/// per glyph per paint, reused across the entire wall.
class _Terminal extends CustomPainter {
  final String token;
  final Color tone;
  final bool light;
  const _Terminal(this.token, this.tone, this.light);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    TextPainter glyph(String text, double alpha, double height) => TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: 'JetBrains Mono',
          fontSize: height,
          fontWeight: FontWeight.w700,
          color: tone.withValues(alpha: alpha),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final head = glyph(token, light ? .31 : .40, 18);
    final trail = [
      for (final char in ['0', '1', ':', '.']) glyph(char, .15, 12),
    ];
    final pin = Paint()..color = tone.withValues(alpha: .16);
    // Different rhythms for columns of code, command prompts and traces.
    final style = token.codeUnitAt(0) % 3;
    final width = [68, 94, 82][style], height = [117, 68, 82][style];
    for (var col = 0; col * width < size.width; col++) {
      final x = width * .5 + col * width;
      final shift = switch (style) {
        0 => col * 53 % height,
        1 => col.isEven ? 0 : height ~/ 2,
        _ => col * 24 % height,
      };
      for (
        var y = shift - height.toDouble();
        y < size.height + 80;
        y += height
      ) {
        switch (style) {
          case 0:
            for (var k = 1; k <= 4; k++) {
              final letter = trail[(k + col + y.toInt()) % trail.length];
              letter.paint(canvas, Offset(x - letter.width / 2, y - k * 15));
            }
          case 1:
            canvas.drawRect(Rect.fromLTWH(x - 28, y + 11, 4, 4), pin);
            canvas.drawRect(Rect.fromLTWH(x + 24, y + 11, 12, 2), pin);
          case 2:
            canvas.drawPath(
              Path()
                ..moveTo(x + 19, y + 12)
                ..relativeLineTo(12, 0)
                ..relativeLineTo(24, 24)
                ..relativeLineTo(8, 0),
              pin
                ..style = PaintingStyle.stroke
                ..strokeWidth = 1,
            );
        }
        head.paint(canvas, Offset(x - head.width / 2, y));
      }
    }
    head.dispose();
    for (final letter in trail) {
      letter.dispose();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Terminal old) =>
      token != old.token || tone != old.tone || light != old.light;
}
