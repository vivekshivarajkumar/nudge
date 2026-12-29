import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../looks/look_kit.dart';
import '../widgets/doodles.dart';
import '../widgets/heart_reveal.dart';
import 'theme_art.dart';

typedef ChatSections = ({
  String simple,
  String everyday,
  String outdoors,
  String festivals,
  String hearts,
});

ChatTheme chatThemeFor(int index, Skin app) =>
    app.kit.wallpaper(index % chatThemes.length, app);

/// Historical theme messages store the canonical name, not the current index.
String localThemeName(String name, Skin app) {
  final i = chatThemes.indexWhere((t) => t.name == name);
  return i < 0 ? name : chatThemeFor(i, app).name;
}

Widget chatWall({
  required List<Color> wall,
  required CustomPainter? art,
  required Widget child,
}) => DecoratedBox(
  decoration: BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: wall,
    ),
  ),
  child: CustomPaint(painter: art, child: child),
);

/// Wallpaper for one chat, with the header and bubbles to match.
class ChatTheme {
  final String name;

  /// Top and bottom of the page. Null follows the app's theme.
  final List<Color>? page;

  /// Null keeps the colours of the app's theme.
  final Skin? skin;
  final ThemeArt? art;
  final List<Color> tints;
  final CustomPainter? _pattern;
  const ChatTheme.styled(
    this.name,
    this.page,
    this.skin,
    this.art,
    this._pattern,
  ) : tints = const [];

  const ChatTheme(this.name, this.page, {this.skin})
    : _pattern = null,
      art = null,
      tints = const [];

  ChatTheme.light(
    this.name,
    Color top,
    Color bottom,
    ThemeArt this.art,
    Color tint, {
    List<Color> more = const [],
    required List<Color> header,
    required Color strong,
  }) : _pattern = null,
       page = [top, bottom],
       tints = [tint, ...more],
       skin = Skin(
         bottom,
         const Color(0xFFFFFFFF),
         Brand.ink,
         const Color(0xFF6B525D),
         strong,
         strong: strong,
         backdrop: header,
       );

  ChatTheme.dark(
    this.name,
    Color top,
    Color bottom,
    ThemeArt this.art,
    Color tint, {
    List<Color> more = const [],
    required List<Color> header,
    required Color strong,
    required Color accent,
  }) : _pattern = null,
       page = [top, bottom],
       tints = [tint, ...more],
       skin = Skin(
         bottom,
         Color.lerp(top, Colors.white, .1)!,
         const Color(0xFFFFF5F7),
         const Color(0xFFC9B3BC),
         accent,
         strong: strong,
         backdrop: header,
       );

  /// Only the individual messages masked on this phone use this pattern.
  MessageCover cover(Skin skin, String id) => MessageCover(
    art,
    skin.accent,
    page?.last ?? skin.card,
    id.hashCode,
    pattern: skin.kit.group == LookGroup.bubble ? null : _pattern,
  );

  CustomPainter? painter(Skin skin) =>
      _pattern ??
      switch (art) {
        null when skin.kit.group != LookGroup.bubble => null,
        null when page == null && skin.minimal => null,
        null => DoodlePainter(
          skin.ink.withValues(alpha: skin.isLight ? .06 : .08),
        ),
        final a when a.isHearts => HeartsPainter(a, tints.first),
        final a => MotifPainter(a, tints),
      };
}

/// Phones save a theme by its place here, so new ones go last.
final chatThemes = [
  const ChatTheme('Plain', null),
  const ChatTheme('Marigold', [Color(0xFFFFE3A3), Color(0xFFFFE3A3)]),
  const ChatTheme('Mint', [Color(0xFFCDEEDD), Color(0xFFCDEEDD)]),
  const ChatTheme('Midnight', [
    Color(0xFF1D1847),
    Color(0xFF1D1847),
  ], skin: Skin.night),
  ChatTheme.light(
    'Valentine',
    const Color(0xFFFFECED),
    const Color(0xFFFFD2D6),
    ThemeArt.scattered,
    const Color(0x33E21D2A),
    header: const [Color(0xFFE21D2A), Color(0xFF96061B)],
    strong: const Color(0xFFC8102E),
  ),
  ChatTheme.light(
    'Sweetheart',
    const Color(0xFFFFF0F6),
    const Color(0xFFFFCFE1),
    ThemeArt.floating,
    const Color(0x40FF3D7F),
    header: const [Color(0xFFFF5C8A), Color(0xFFC81E5B)],
    strong: Brand.berry,
  ),
  ChatTheme.light(
    'Love letter',
    const Color(0xFFFFF9EE),
    const Color(0xFFFBEBD8),
    ThemeArt.dots,
    const Color(0x40C62B3F),
    header: const [Color(0xFFC23A4B), Color(0xFF8A1C33)],
    strong: const Color(0xFFB0283F),
  ),
  ChatTheme.light(
    'Peach',
    const Color(0xFFFFF2EA),
    const Color(0xFFFFD8C6),
    ThemeArt.big,
    const Color(0x26F0603A),
    header: const [Color(0xFFF7761F), Color(0xFFD23A2E)],
    strong: const Color(0xFFC23B1E),
  ),
  ChatTheme.light(
    'Lilac',
    const Color(0xFFF6F0FF),
    const Color(0xFFDFD0FF),
    ThemeArt.scattered,
    const Color(0x337C4DE0),
    header: const [Color(0xFF9A6BF0), Color(0xFF5B34B8)],
    strong: const Color(0xFF6C3FD1),
  ),
  ChatTheme.light(
    'Sky',
    const Color(0xFFEFF6FF),
    const Color(0xFFCBE1FF),
    ThemeArt.floating,
    const Color(0x402F6FE4),
    header: const [Color(0xFF3F8CF0), Color(0xFF3546C4)],
    strong: const Color(0xFF2F57CF),
  ),
  ChatTheme.light(
    'Fresh',
    const Color(0xFFEDFAF5),
    const Color(0xFFC8EDDD),
    ThemeArt.dots,
    const Color(0x4012936F),
    header: const [Color(0xFF17A67F), Color(0xFF0B6E74)],
    strong: const Color(0xFF0B7A6B),
  ),
  ChatTheme.light(
    'Rosé',
    const Color(0xFFFCF3F4),
    const Color(0xFFF0D6DC),
    ThemeArt.outline,
    const Color(0x4DA64461),
    header: const [Color(0xFFC4687F), Color(0xFF8C3A55)],
    strong: const Color(0xFFA03F5C),
  ),
  ChatTheme.dark(
    'Dark love',
    const Color(0xFF35081A),
    const Color(0xFF16040B),
    ThemeArt.scattered,
    const Color(0x47E8294A),
    header: const [Color(0xFF8E0F2B), Color(0xFF35081A)],
    strong: const Color(0xFFC8102E),
    accent: const Color(0xFFFF7A8A),
  ),
  ChatTheme.dark(
    'Neon',
    const Color(0xFF241040),
    const Color(0xFF0F0720),
    ThemeArt.outline,
    const Color(0x66FF4FA3),
    header: const [Color(0xFF7A1F8F), Color(0xFF241040)],
    strong: const Color(0xFFB3277E),
    accent: const Color(0xFFFF86C6),
  ),
  ChatTheme.dark(
    'Moonlight',
    const Color(0xFF14204A),
    const Color(0xFF080D22),
    ThemeArt.floating,
    const Color(0x477FA8FF),
    header: const [Color(0xFF2F4AA8), Color(0xFF14204A)],
    strong: const Color(0xFF3B5BDB),
    accent: const Color(0xFF9DBBFF),
  ),
  ChatTheme.dark(
    'Golden',
    const Color(0xFF33210D),
    const Color(0xFF160E05),
    ThemeArt.dots,
    const Color(0x59E8B84A),
    header: const [Color(0xFF8A5A14), Color(0xFF33210D)],
    strong: const Color(0xFF8F5510),
    accent: const Color(0xFFF2C766),
  ),
  ChatTheme.light(
    'Cricket',
    const Color(0xFFEEF8E8),
    const Color(0xFFCFE9C0),
    ThemeArt.cricket,
    const Color(0x3D2E7D32),
    header: const [Color(0xFF4CA64F), Color(0xFF1F6B3A)],
    strong: const Color(0xFF26753A),
  ),
  ChatTheme.light(
    'Chai time',
    const Color(0xFFFFF6EA),
    const Color(0xFFF4DEC0),
    ThemeArt.chai,
    const Color(0x3D9A5B22),
    header: const [Color(0xFFC47A35), Color(0xFF85451B)],
    strong: const Color(0xFF96501F),
  ),
  ChatTheme.dark(
    'Movie night',
    const Color(0xFF2B1530),
    const Color(0xFF120918),
    ThemeArt.movies,
    const Color(0x4DFFC857),
    header: const [Color(0xFF8A2C4E), Color(0xFF2B1530)],
    strong: const Color(0xFFA83256),
    accent: const Color(0xFFFFC857),
  ),
  ChatTheme.dark(
    'Music',
    const Color(0xFF142A3C),
    const Color(0xFF08131D),
    ThemeArt.music,
    const Color(0x4D4FD8E0),
    header: const [Color(0xFF1E7088), Color(0xFF142A3C)],
    strong: const Color(0xFF14708A),
    accent: const Color(0xFF6FE0E8),
  ),
  ChatTheme.light(
    'Road trip',
    const Color(0xFFEFF8FB),
    const Color(0xFFC6E6F0),
    ThemeArt.travel,
    const Color(0x3D0E7490),
    header: const [Color(0xFF1E9CB5), Color(0xFF0F5D7A)],
    strong: const Color(0xFF0B6B85),
  ),
  ChatTheme.light(
    'Study',
    const Color(0xFFFFFBEA),
    const Color(0xFFF6EBB8),
    ThemeArt.study,
    const Color(0x3D7A6410),
    header: const [Color(0xFF4B6BB5), Color(0xFF2C3F80)],
    strong: const Color(0xFF34509A),
  ),
  ChatTheme.light(
    'Party',
    const Color(0xFFFFF4FB),
    const Color(0xFFF3E0FA),
    ThemeArt.party,
    const Color(0x40C2359A),
    more: const [Color(0x40E08A00), Color(0x402F7DE0)],
    header: const [Color(0xFFB14BD6), Color(0xFF6A2AA8)],
    strong: const Color(0xFF8A35B5),
  ),
  ChatTheme.light(
    'Beach',
    const Color(0xFFEAFAFA),
    const Color(0xFFFBE9C4),
    ThemeArt.beach,
    const Color(0x40C77A14),
    more: const [Color(0x400F8FA3)],
    header: const [Color(0xFF1BA7B0), Color(0xFF126A8C)],
    strong: const Color(0xFF0B7285),
  ),
  ChatTheme.light(
    'Monsoon',
    const Color(0xFFEDF2F6),
    const Color(0xFFC9D7E3),
    ThemeArt.monsoon,
    const Color(0x3D3C6385),
    header: const [Color(0xFF5B7F9E), Color(0xFF334E68)],
    strong: const Color(0xFF3B5B78),
  ),
  ChatTheme.light(
    'Garden',
    const Color(0xFFF6FAEB),
    const Color(0xFFDCEBC2),
    ThemeArt.garden,
    const Color(0x3DB04A78),
    more: const [Color(0x404E8A2E)],
    header: const [Color(0xFF7BA23F), Color(0xFF3F6B2A)],
    strong: const Color(0xFF4A7329),
  ),
  ChatTheme.light(
    'Paws',
    const Color(0xFFFFF5EE),
    const Color(0xFFF6DCCB),
    ThemeArt.paws,
    const Color(0x3DA5522D),
    header: const [Color(0xFFD07A52), Color(0xFF8C4427)],
    strong: const Color(0xFF9C4A2A),
  ),
  ChatTheme.dark(
    'Galaxy',
    const Color(0xFF1B1445),
    const Color(0xFF080618),
    ThemeArt.galaxy,
    const Color(0x59A99BFF),
    header: const [Color(0xFF4A35B0), Color(0xFF1B1445)],
    strong: const Color(0xFF5B45C9),
    accent: const Color(0xFFB9AEFF),
  ),
  ChatTheme.dark(
    'Diwali',
    const Color(0xFF3A1430),
    const Color(0xFF170813),
    ThemeArt.diwali,
    const Color(0x59FFB545),
    header: const [Color(0xFFB0491A), Color(0xFF5A1A3A)],
    strong: const Color(0xFFB34712),
    accent: const Color(0xFFFFC062),
  ),
  ChatTheme.light(
    'Holi',
    const Color(0xFFFFFDF7),
    const Color(0xFFFFF6E6),
    ThemeArt.holi,
    const Color(0x38E0308A),
    more: const [Color(0x40F0A000), Color(0x3820A860), Color(0x383080E8)],
    header: const [Color(0xFFE0308A), Color(0xFF7A35C8)],
    strong: const Color(0xFFC02478),
  ),
  ChatTheme.light(
    'Kolam',
    const Color(0xFFFBF1EC),
    const Color(0xFFF2DACF),
    ThemeArt.kolam,
    const Color(0x2B9E3B26),
    header: const [Color(0xFFC2512F), Color(0xFF7E2417)],
    strong: const Color(0xFF9E3A20),
  ),
];

/// Soft hearts, faint enough to read over.
class HeartsPainter extends CustomPainter {
  final ThemeArt kind;
  final Color color;
  const HeartsPainter(this.kind, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final r = Random(7);
    void heart(Offset at, double size, {double fade = 1, double tilt = .5}) {
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate((r.nextDouble() - .5) * 2 * tilt);
      canvas.drawPath(
        heartPath(Offset.zero, size),
        Paint()
          ..color = color.withValues(alpha: color.a * fade)
          ..style = kind == ThemeArt.outline
              ? PaintingStyle.stroke
              : PaintingStyle.fill
          ..strokeWidth = 1.8
          ..strokeJoin = StrokeJoin.round,
      );
      canvas.restore();
    }

    /// Rows with every other one moved half a step.
    void rows(double step, double loose, void Function(Offset at, int i) draw) {
      var i = 0, row = 0;
      for (var y = step / 2; y < size.height + step; y += step, row++) {
        for (
          var x = row.isEven ? step / 4 : step * 3 / 4;
          x < size.width + step;
          x += step
        ) {
          final move = Offset(r.nextDouble() - .5, r.nextDouble() - .5);
          draw(Offset(x, y) + move * loose, i++);
        }
      }
    }

    switch (kind) {
      case ThemeArt.scattered:
        rows(72, 30, (at, i) => heart(at, 5 + r.nextDouble() * 9));
      case ThemeArt.outline:
        rows(70, 22, (at, i) => heart(at, 7 + r.nextDouble() * 9));
      case ThemeArt.dots:
        rows(42, 0, (at, i) => heart(at, 4.4, tilt: 0));
      case ThemeArt.big:
        rows(150, 50, (at, i) => heart(at, 34 + r.nextDouble() * 26));
      case ThemeArt.floating:
        // Rising from below: many and large there, few and small on top.
        rows(64, 40, (at, i) {
          final low = (at.dy / size.height).clamp(0.0, 1.0);
          if (r.nextDouble() > .25 + low * .7) return;
          heart(
            at,
            4 + low * 13 * (.5 + r.nextDouble()),
            fade: .35 + low * .65,
          );
        });
      default:
    }
  }

  @override
  bool shouldRepaint(HeartsPainter old) =>
      old.kind != kind || old.color != color;
}

/// A wallpaper shrunk to fit the picker.
class _Small extends CustomPainter {
  final CustomPainter whole;
  const _Small(this.whole);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(.5);
    whole.paint(canvas, size * 2);
  }

  @override
  bool shouldRepaint(_Small old) => whole != old.whole;
}

/// Returns the saved index regardless of the order of the groups.
Future<int?> pickChatTheme(
  BuildContext context,
  int now,
  Skin app, {
  bool shared = true,
}) {
  final sections = app.kit.chatSections;
  Widget tile(BuildContext sheet, int i) {
    final t = chatThemeFor(i, app), skin = t.skin ?? app;
    final page = t.page ?? [skin.page, skin.page];
    final painter = t.painter(skin);
    Widget line(double width, Color color, Alignment side) => Align(
      alignment: side,
      child: Container(
        width: width,
        height: 13,
        decoration: BoxDecoration(
          color: color,
          borderRadius: context.skin.round(7),
        ),
      ),
    );
    return Semantics(
      button: true,
      selected: i == now,
      child: GestureDetector(
        onTap: () => Navigator.pop(sheet, i),
        child: Column(
          children: [
            Expanded(
              child: Container(
                clipBehavior: Clip.antiAlias,
                foregroundDecoration: BoxDecoration(
                  borderRadius: context.skin.round(18),
                  border: Border.all(
                    width: i == now ? 3.5 : 1,
                    color: i == now
                        ? sheet.skin.accent
                        : sheet.skin.ink.withValues(alpha: .15),
                  ),
                ),
                decoration: BoxDecoration(
                  borderRadius: context.skin.round(18),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: page,
                  ),
                ),
                child: CustomPaint(
                  painter: painter == null ? null : _Small(painter),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        height: 20,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: skin.kit.group == LookGroup.retro
                                ? [skin.strong, skin.strong]
                                : skin.backdrop,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              line(38, skin.card, Alignment.centerLeft),
                              const SizedBox(height: 6),
                              line(44, skin.strong, Alignment.centerRight),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                t.name,
                maxLines: 1,
                style: const TextStyle(fontSize: 13.5),
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> group(
    BuildContext sheet,
    String name,
    bool Function(ThemeArt?) has,
  ) => [
    SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
        child: Text(
          name,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
      ),
    ),
    SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      sliver: SliverGrid.extent(
        maxCrossAxisExtent: 96,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: .6,
        children: [
          for (final (i, t) in chatThemes.indexed)
            if (has(t.art)) tile(sheet, i),
        ],
      ),
    ),
  ];

  return showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(sheet).height * .72,
        child: CustomScrollView(
          slivers: [
            if (shared)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
                  child: Text(
                    'Changes the theme for both of you in this chat.',
                  ),
                ),
              ),
            ...group(sheet, sections.simple, (a) => a == null),
            ...group(
              sheet,
              sections.everyday,
              (a) =>
                  a != null &&
                  a.index >= ThemeArt.cricket.index &&
                  a.index <= ThemeArt.party.index,
            ),
            ...group(
              sheet,
              sections.outdoors,
              (a) =>
                  a != null &&
                  a.index >= ThemeArt.beach.index &&
                  a.index <= ThemeArt.galaxy.index,
            ),
            ...group(
              sheet,
              sections.festivals,
              (a) => a != null && a.index >= ThemeArt.diwali.index,
            ),
            ...group(sheet, sections.hearts, (a) => a?.isHearts ?? false),
          ],
        ),
      ),
    ),
  );
}
