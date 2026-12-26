import 'package:flutter/services.dart';

import 'phone.dart';

/// Short, crisp taps. Never a buzz.
enum Haptic { tick, tap, nudge }

class Haptics {
  static var enabled = true;

  /// The last one asked for while vibration was on, for tests.
  static Haptic? last;

  static void play(Haptic h) {
    if (!enabled) return;
    last = h;
    if (Phone.android) {
      Phone.haptic(h.name);
    } else {
      switch (h) {
        case Haptic.tick:
          HapticFeedback.selectionClick().ignore();
        case Haptic.tap:
          HapticFeedback.lightImpact().ignore();
        case Haptic.nudge:
          HapticFeedback.mediumImpact().ignore();
      }
    }
  }
}
