import 'package:flutter/widgets.dart';

import '../../chats/chat_themes.dart';
import '../../core/theme.dart';

/// Desktop patterns in chatThemes order. Each byte is one row of an 8x8 icon.
const _desktop = [
  ('Classic', 0),
  ('Sunset', 0x000000FF00000000),
  ('Teal', 0x8040201008040201),
  ('VGA', 0xAA55AA55AA55AA55),
  ('1-UP', 0x66FFFFFFFF7E3C18),
  ('Power-up', 0x66FFDBE7DB7E3C18),
  ('Inbox', 0x00FF81C3A59981FF),
  ('Peach', 0x08103C7EFF7E3C18),
  ('Amethyst', 0x183C66C381422418),
  ('Skyline', 0x000066BD9981423C),
  ('Bonus', 0x183C7EFF7E3C1800),
  ('Rosebud', 0x0066998181422418),
  ('After dark', 0x669981BDA5423C18),
  ('Neon', 0x6699818142241800),
  ('Moonrise', 0x1C306060703F1E00),
  ('Treasure', 0x3C7EDBDBDBDB7E3C),
  ('Bat & ball', 0x03070E1C38F0E0C0),
  ('Coffee', 0x502800FC86867CF8),
  ('Cinema', 0xFF99DBBDBDD999FF),
  ('Jukebox', 0x1F111F1111737300),
  ('Cruise', 0x003C427EFFDBFF42),
  ('Notepad', 0x7E425A425A425A7E),
  ('Confetti', 0x4120088022044012),
  ('Island', 0x5A3C7E1818183C7E),
  ('Drizzle', 0x183C7EFFFF002448),
  ('Bloom', 0x005A3CE7E73C5A00),
  ('Paw print', 0x0066A500183C7E66),
  ('Orbit', 0x001C3A7D9E5C3800),
  ('Fireworks', 0x8152241818245281),
  ('Paint', 0x081C1C387060C000),
  ('Diamonds', 0x1824428181422418),
];

final _icons = [for (final (_, bits) in _desktop) _pixels(bits)];

Path _pixels(int bits) {
  final path = Path();
  for (var i = 0; i < 64; i++) {
    if ((bits >>> (63 - i)) & 1 != 0) {
      path.addRect(Rect.fromLTWH(i % 8 - 4.0, i ~/ 8 - 4.0, 1, 1));
    }
  }
  return path;
}

ChatTheme desktopWallpaper(int i, Skin app) {
  final base = chatThemes[i];
  final tint = switch (i) {
    1 => const Color(0xFFFFA638),
    2 => const Color(0xFF0BADA6),
    3 => const Color(0xFF6854C9),
    _ => base.skin?.accent ?? app.page,
  };
  final paper = Color.lerp(app.page, tint, app.isLight ? .14 : .09)!;
  final ink = Color.lerp(tint, app.ink, .38)!;
  return ChatTheme.styled(
    _desktop[i].$1,
    [paper, paper],
    app,
    base.art,
    i == 0 ? null : _Desktop(i, ink, app.isLight),
  );
}

class _Desktop extends CustomPainter {
  final int index;
  final Color ink;
  final bool light;
  const _Desktop(this.index, this.ink, this.light);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final mark = Paint()
      ..color = ink.withValues(alpha: light ? .22 : .27)
      ..isAntiAlias = false;
    final shade = Paint()
      ..color = ink.withValues(alpha: .08)
      ..isAntiAlias = false;
    final step = switch (index) {
      1 || 2 => 16,
      3 => 8,
      6 || 15 => 42,
      7 => 102,
      _ => 68,
    };
    final scale = switch (index) {
      1 || 2 || 6 || 15 => 2.0,
      3 => 1.0,
      7 => 6.0,
      _ => 3.0,
    };
    final simple = index <= 3;
    final icon = _icons[index];
    for (var row = 0; row * step < size.height + step; row++) {
      final offset = simple
          ? step ~/ 2
          : row.isEven
          ? step ~/ 4
          : step * 3 ~/ 4;
      for (var x = offset; x < size.width + step; x += step) {
        canvas.save();
        canvas.translate(x.toDouble(), (row * step + step ~/ 2).toDouble());
        canvas.scale(scale);
        if (!simple) {
          canvas.drawRect(const Rect.fromLTWH(9, 0, 1, 1), mark);
          canvas.drawRect(const Rect.fromLTWH(8, -1, 1, 1), shade);
          canvas.translate(1, 1);
          canvas.drawPath(icon, shade);
          canvas.translate(-1, -1);
        }
        canvas.drawPath(icon, simple ? shade : mark);
        canvas.restore();
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Desktop old) =>
      old.index != index || old.ink != ink || old.light != light;
}
