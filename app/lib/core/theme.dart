import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Every brand decision lives here. Change these to re-skin the whole app.
class Brand {
  static const name = 'Nudge';
  static const sheetCorners = BorderRadius.vertical(top: Radius.circular(28));
  static const tagline = 'Say it with a sticker';

  static const avatar = 'orb-sunset';
  static const violet = Color(0xFF7727CE);
  static const blue = Color(0xFF3945D9);
  static const sky = Color(0xFF006EB8);
  static const mist = Color(0xFF9EBAFF);
  static const berry = Color(0xFFD42560);
  static const marigold = Color(0xFFFFB627);
  static const ink = Color(0xFF192331);
}

enum LookSymbol {
  balloon,
  mango,
  leaf,
  umbrella,
  flower,
  jamun,
  heart,
  sun,
  feather,
  cup,
  planet,
  bat,
  breeze,
  dusk,
}

/// An app theme, picked from the panel behind the chat list.
class Look {
  final String name;

  /// The page behind the white card, top to bottom.
  final Color top, bottom;

  /// Buttons, bubbles and links. Always readable under white text.
  final Color strong;

  /// Its mark in the theme picker, also drawn faintly on the page.
  final LookSymbol symbol;
  const Look(this.name, this.top, this.bottom, this.strong, this.symbol);

  List<Color> get page => [top, bottom];
}

const dusk = Look(
  'Dusk',
  Color(0xFF552657),
  Color(0xFF182855),
  Color(0xFF593DA4),
  LookSymbol.dusk,
);

const breeze = Look(
  'Breeze',
  Brand.violet,
  Brand.sky,
  Brand.blue,
  LookSymbol.breeze,
);

// Saved by index. Append new looks here and arrange them in shownLooks.
const looks = [
  Look(
    'Candy',
    Color(0xFFFF5C8A),
    Color(0xFFC81E5B),
    Brand.berry,
    LookSymbol.balloon,
  ),
  Look(
    'Mango',
    Color(0xFFF7761F),
    Color(0xFFD23A2E),
    Color(0xFFC23B1E),
    LookSymbol.mango,
  ),
  Look(
    'Mojito',
    Color(0xFF17A67F),
    Color(0xFF0B6E74),
    Color(0xFF0B7A6B),
    LookSymbol.leaf,
  ),
  Look(
    'Monsoon',
    Color(0xFF3F8CF0),
    Color(0xFF3546C4),
    Color(0xFF2F57CF),
    LookSymbol.umbrella,
  ),
  Look(
    'Lavender',
    Color(0xFF9A6BF0),
    Color(0xFF5B34B8),
    Color(0xFF6C3FD1),
    LookSymbol.flower,
  ),
  Look(
    'Jamun',
    Color(0xFF8F2F74),
    Color(0xFF3B1145),
    Color(0xFF7B2D6B),
    LookSymbol.jamun,
  ),
  Look(
    'Valentine',
    Color(0xFFE21D2A),
    Color(0xFF96061B),
    Color(0xFFC8102E),
    LookSymbol.heart,
  ),
  Look(
    'Sunrise',
    Color(0xFFF0607A),
    Color(0xFFF08A3C),
    Color(0xFFC2413A),
    LookSymbol.sun,
  ),
  Look(
    'Peacock',
    Color(0xFF1480A8),
    Color(0xFF0E8F6E),
    Color(0xFF0B6E80),
    LookSymbol.feather,
  ),
  Look(
    'Chai',
    Color(0xFFB5703A),
    Color(0xFF6E3B22),
    Color(0xFF8F4E24),
    LookSymbol.cup,
  ),
  Look(
    'Galaxy',
    Color(0xFF4B3AB8),
    Color(0xFF141040),
    Color(0xFF5140C2),
    LookSymbol.planet,
  ),
  Look(
    'Cricket',
    Color(0xFF4E9E3C),
    Color(0xFF1D6A48),
    Color(0xFF2B6E34),
    LookSymbol.bat,
  ),
  breeze,
  dusk,
];

/// Default first. Saved indices are independent of display order.
final shownLooks = [
  dusk,
  for (final i in const [2, 12, 0, 8, 3, 4, 10, 11, 9, 1, 7, 5, 6]) looks[i],
];

/// Surface colours that change with the look, and in hidden mode.
class Skin extends ThemeExtension<Skin> {
  final Color page, card, ink, muted, accent;

  /// Filled buttons and your own bubbles, always under white text.
  final Color strong;

  /// The coloured backdrop of the main screens and headers.
  final List<Color> backdrop;

  /// Dusk and Breeze use artwork or gradients in place of repeating patterns.
  final bool minimal;

  TextStyle get rowTitle =>
      TextStyle(color: ink, fontSize: 16.5, fontWeight: FontWeight.w600);
  TextStyle get rowNote => TextStyle(color: muted, fontSize: 14.5);

  bool get isDusk => strong == dusk.strong && minimal;
  LinearGradient? get actionGradient => isDusk
      ? const LinearGradient(
          colors: [Color(0xFF783B86), Color(0xFF593DA4), Color(0xFF3C438F)],
        )
      : minimal
      ? const LinearGradient(colors: [Color(0xFF6437D8), Color(0xFF2556D9)])
      : null;

  const Skin(
    this.page,
    this.card,
    this.ink,
    this.muted,
    this.accent, {
    required this.strong,
    required this.backdrop,
    this.minimal = false,
  });

  static const light = Skin(
    Color(0xFFFFFFFF),
    Color(0xFFEEF0FB),
    Brand.ink,
    Color(0xFF58697D),
    Brand.blue,
    strong: Brand.blue,
    backdrop: [Brand.violet, Brand.sky],
    minimal: true,
  );
  static const hidden = Skin(
    Color(0xFF2B0F24),
    Color(0xFF45203B),
    Color(0xFFFFF3F7),
    Color(0xFFDDB0C6),
    Brand.marigold,
    strong: Color(0xFFC92C6B),
    backdrop: [Color(0xFF9A2260), Color(0xFF2B0F24)],
  );

  /// Under the dark chat wallpapers.
  static const night = Skin(
    Color(0xFF1B1644),
    Color(0xFF2C2564),
    Color(0xFFF5F3FF),
    Color(0xFFB0A9DC),
    Brand.marigold,
    strong: Color(0xFF6B4BE0),
    backdrop: [Color(0xFF3A2A8C), Color(0xFF130F33)],
  );

  factory Skin.of(Look look) {
    if (look == breeze) return light;
    if (look == dusk) {
      return Skin(
        const Color(0xfffffdfc),
        const Color(0xfff5f2f7),
        const Color(0xff241f34),
        const Color(0xff696276),
        dusk.strong,
        strong: dusk.strong,
        backdrop: dusk.page,
        minimal: true,
      );
    }
    return Skin(
      light.page,
      light.card,
      light.ink,
      light.muted,
      look.strong,
      strong: look.strong,
      backdrop: look.page,
    );
  }

  /// Not in hidden mode, nor on a dark chat wallpaper.
  bool get isLight => page.computeLuminance() > .5;

  @override
  Skin copyWith() => this;

  @override
  Skin lerp(Skin? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return Skin(
      mix(page, other.page),
      mix(card, other.card),
      mix(ink, other.ink),
      mix(muted, other.muted),
      mix(accent, other.accent),
      strong: mix(strong, other.strong),
      minimal: t < .5 ? minimal : other.minimal,
      backdrop: [
        for (var i = 0; i < 2; i++) mix(backdrop[i], other.backdrop[i]),
      ],
    );
  }
}

extension SkinContext on BuildContext {
  Skin get skin => Theme.of(this).extension<Skin>()!;
}

ThemeData buildTheme(Skin skin) {
  final mode = skin.isLight ? Brightness.light : Brightness.dark;
  return ThemeData(
    brightness: mode,
    // Material spaces letters out, which looks loose in the system font.
    typography: Typography.material2021(
      platform: defaultTargetPlatform,
      englishLike: Typography.englishLike2021.apply(letterSpacingFactor: 0),
    ),
    colorScheme: ColorScheme.fromSeed(
      seedColor: skin.strong,
      brightness: mode,
      primary: skin.strong,
      onPrimary: Colors.white,
      surface: skin.page,
      onSurface: skin.ink,
    ),
    scaffoldBackgroundColor: skin.page,
    dialogTheme: DialogThemeData(backgroundColor: skin.card),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: skin.card),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: skin.accent),
    ),
    textSelectionTheme: TextSelectionThemeData(cursorColor: skin.accent),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    extensions: [skin],
  );
}
