import 'dart:math';

/// Turning Keys 1.5. No negotiation or fallback to earlier formats.
const wireVersion = 15;
const maxHeard = 6;

final _random = Random.secure();
String newId() => List.generate(
  16,
  (_) => _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
).join();
