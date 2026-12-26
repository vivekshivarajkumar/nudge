import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Every brand decision lives here. Change these to re-skin the whole app.
class Brand {
  static const name = 'Nudge';
  static const tagline = 'Say it with a sticker';

  static const berry = Color(0xFFD42560);
  static const marigold = Color(0xFFFFB627);
  static const ink = Color(0xFF2B1A22);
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
}

/// An app theme, picked from the panel behind the chat list.
class Look {
  final String name;

  /// The page behind the white card, top to bottom.
  final Color top, bottom;

  /// Buttons, bubbles and links. Always readable under white text.
  final Color strong;

  /// The same colour lifted for dark mode.
  final Color soft;

  /// Its mark in the theme picker, also drawn faintly on the page.
  final LookSymbol symbol;
  const Look(
    this.name,
    this.top,
    this.bottom,
    this.strong,
    this.soft,
    this.symbol,
  );

  List<Color> get page => [top, bottom];
}

const looks = [
  Look(
    'Candy',
    Color(0xFFFF5C8A),
    Color(0xFFC81E5B),
    Brand.berry,
    Color(0xFFFF7FA5),
    LookSymbol.balloon,
  ),
  Look(
    'Mango',
    Color(0xFFF7761F),
    Color(0xFFD23A2E),
    Color(0xFFC23B1E),
    Color(0xFFFF9A62),
    LookSymbol.mango,
  ),
  Look(
    'Mojito',
    Color(0xFF17A67F),
    Color(0xFF0B6E74),
    Color(0xFF0B7A6B),
    Color(0xFF5FD9B4),
    LookSymbol.leaf,
  ),
  Look(
    'Monsoon',
    Color(0xFF3F8CF0),
    Color(0xFF3546C4),
    Color(0xFF2F57CF),
    Color(0xFF86B4FF),
    LookSymbol.umbrella,
  ),
  Look(
    'Lavender',
    Color(0xFF9A6BF0),
    Color(0xFF5B34B8),
    Color(0xFF6C3FD1),
    Color(0xFFBFA0FF),
    LookSymbol.flower,
  ),
  Look(
    'Jamun',
    Color(0xFF8F2F74),
    Color(0xFF3B1145),
    Color(0xFF7B2D6B),
    Color(0xFFE58BCB),
    LookSymbol.jamun,
  ),
  // Phones save a look by its place here, so new ones go last.
  Look(
    'Valentine',
    Color(0xFFE21D2A),
    Color(0xFF96061B),
    Color(0xFFC8102E),
    Color(0xFFFF7A7F),
    LookSymbol.heart,
  ),
  Look(
    'Sunrise',
    Color(0xFFF0607A),
    Color(0xFFF08A3C),
    Color(0xFFC2413A),
    Color(0xFFFF9C86),
    LookSymbol.sun,
  ),
  Look(
    'Peacock',
    Color(0xFF1480A8),
    Color(0xFF0E8F6E),
    Color(0xFF0B6E80),
    Color(0xFF5CCBDD),
    LookSymbol.feather,
  ),
  Look(
    'Chai',
    Color(0xFFB5703A),
    Color(0xFF6E3B22),
    Color(0xFF8F4E24),
    Color(0xFFE0A878),
    LookSymbol.cup,
  ),
  Look(
    'Galaxy',
    Color(0xFF4B3AB8),
    Color(0xFF141040),
    Color(0xFF5140C2),
    Color(0xFFA99BFF),
    LookSymbol.planet,
  ),
  Look(
    'Cricket',
    Color(0xFF4E9E3C),
    Color(0xFF1D6A48),
    Color(0xFF2B6E34),
    Color(0xFF8FD27C),
    LookSymbol.bat,
  ),
];

/// The order they are shown in.
final shownLooks = [
  for (final (i, l) in looks.indexed)
    if (i != 6) l,
  looks[6],
];

/// Surface colours that change between light, dark and hidden mode.
class Skin extends ThemeExtension<Skin> {
  final Color page, card, ink, muted, accent;

  /// Filled buttons and your own bubbles, always under white text.
  final Color strong;

  /// The coloured backdrop of the main screens and headers.
  final List<Color> backdrop;
  const Skin(
    this.page,
    this.card,
    this.ink,
    this.muted,
    this.accent, {
    this.strong = Brand.berry,
    this.backdrop = const [Color(0xFFFF5C8A), Color(0xFFC81E5B)],
  });

  static const light = Skin(
    Color(0xFFFFFFFF),
    Color(0xFFF8F0F2),
    Brand.ink,
    Color(0xFF7A6670),
    Brand.berry,
  );
  static const dark = Skin(
    Color(0xFF160F13),
    Color(0xFF281D23),
    Color(0xFFFBF3F5),
    Color(0xFFAF9BA4),
    Color(0xFFFF7FA5),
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

  factory Skin.of(Look look, {required bool dark}) {
    final base = dark ? Skin.dark : Skin.light;
    Color dim(Color c) => dark ? Color.lerp(c, Colors.black, .45)! : c;
    return Skin(
      base.page,
      base.card,
      base.ink,
      base.muted,
      dark ? look.soft : look.strong,
      strong: look.strong,
      backdrop: [dim(look.top), dim(look.bottom)],
    );
  }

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
