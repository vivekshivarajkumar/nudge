import 'package:flutter/material.dart';

import '../../core/theme.dart';
import 'matrix.dart';

/// Every colour of Matrix: once glowing on a screen, once printed on paper.
class Tones {
  /// Colours of text and boxes, for the whole app.
  final Skin skin;

  /// Lines, and the brightest ink: the first character of a falling column.
  final Color line, bright;

  /// Quieter: lines between chats, behind and around pictures, the inside of a
  /// friend's heart.
  final Color dash, tile, tileEdge, hollow;

  /// Falling characters.
  final Color rain;

  /// Behind the card in the chooser.
  final Color room;
  const Tones._({
    required this.skin,
    required this.line,
    required this.bright,
    required this.dash,
    required this.tile,
    required this.tileEdge,
    required this.hollow,
    required this.rain,
    required this.room,
  });

  /// Under everything.
  Color get back => skin.backdrop.first;

  static Tones of(bool flipped) => flipped ? paper : screen;

  static const _green = Color(0xFF39FF6E), _black = Color(0xFF020A04);
  static const screen = Tones._(
    skin: Skin(
      Color(0xFF030F07),
      Color(0xFF06210F),
      Color(0xFFB6FFC8),
      Color(0xFF4FBF72),
      _green,
      strong: _green,
      onStrong: Color(0xFF021006),
      seen: Color(0xFF00532A),
      onBackdrop: _green,
      backdrop: [_black, _black],
      kit: MatrixKit(),
    ),
    line: _green,
    bright: Color(0xFFE6FFEC),
    dash: Color(0xFF1F6B38),
    tile: Color(0xFF04190B),
    tileEdge: Color(0xFF1F8F45),
    hollow: Color(0xFF145C2B),
    rain: Color(0xFF1FD655),
    room: Color(0xFF07170C),
  );

  static const _ink = Color(0xFF0A5C28), _paper = Color(0xFFF1FAF2);
  static const paper = Tones._(
    skin: Skin(
      _paper,
      Color(0xFFDDF0E0),
      Color(0xFF06290F),
      Color(0xFF356B46),
      _ink,
      strong: _ink,
      onStrong: Color(0xFFF1FFF4),
      seen: Color(0xFF9DF5B4),
      onBackdrop: _ink,
      backdrop: [_paper, _paper],
      kit: MatrixKit(flipped: true),
    ),
    line: _ink,
    bright: Color(0xFF022A0E),
    dash: Color(0xFF8FBF9B),
    tile: Color(0xFFDDF0E0),
    tileEdge: Color(0xFF5E9E70),
    hollow: Color(0xFFA9D6B4),
    rain: Color(0xFF12813A),
    room: Color(0xFFC9E3CE),
  );
}
