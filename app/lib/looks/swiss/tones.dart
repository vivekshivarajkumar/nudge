import 'package:flutter/material.dart';

/// Every colour of Swiss. The opposite has the same ones with paper and ink
/// changed around.
class SwissTones {
  /// [paper] is the page, [grey] the header and cards, [shade] a darker block.
  final Color paper, grey, shade, ink, muted, room;

  /// The red of letters and thin lines on [paper] and [grey]. Shapes have
  /// [block].
  final Color red;

  /// Read marks, on [ink].
  final Color seen;

  /// The ground of the poster on a friend's page, always dark or red, as the
  /// time on it is white, and the wide stripe on that ground.
  final Color ground, stripe;
  const SwissTones._({
    required this.paper,
    required this.grey,
    required this.shade,
    required this.ink,
    required this.muted,
    required this.room,
    required this.red,
    required this.seen,
    required this.ground,
    required this.stripe,
  });

  /// The one red, for shapes and under white letters.
  static const block = Color(0xFFD01F16);

  static const light = SwissTones._(
    paper: Colors.white,
    grey: Color(0xFFF1F1EF),
    shade: Color(0xFFDEDEDB),
    ink: Color(0xFF111111),
    muted: Color(0xFF5C5C5C),
    room: Color(0xFFC9C9C5),
    red: block,
    // The red is too dark for small letters on black.
    seen: Color(0xFFFF6B60),
    ground: Color(0xFF111111),
    stripe: block,
  );
  static const dark = SwissTones._(
    paper: Color(0xFF111111),
    grey: Color(0xFF1F1F1E),
    shade: Color(0xFF3B3B39),
    ink: Colors.white,
    muted: Color(0xFFABABA7),
    room: Color(0xFF3A3A38),
    red: Color(0xFFFF4438),
    seen: block,
    ground: block,
    stripe: Color(0xFF111111),
  );
}
