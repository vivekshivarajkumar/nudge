import 'dart:math';

import '../core/files.dart' show Part;

/// What a voice message says about itself: `milliseconds|wave|parts`. The
/// sound is a file named after the message.
class Voice {
  final Duration length;

  /// How loud it is along the way, each 0 to 15.
  final List<int> wave;
  final int parts;
  const Voice(this.length, this.wave, this.parts);

  static const longest = Duration(minutes: 2);
  static const bars = 34;
  static final _body = RegExp(r'^(\d{1,6})\|([0-9a-f]{1,48})\|(\d{1,2})$');

  static Voice? parse(String body) {
    final m = _body.firstMatch(body);
    if (m == null) return null;
    final parts = int.parse(m[3]!);
    if (parts < 1 || parts > Part.most) return null;
    return Voice(Duration(milliseconds: int.parse(m[1]!)), [
      for (final c in m[2]!.split('')) int.parse(c, radix: 16),
    ], parts);
  }

  @override
  String toString() =>
      '${min(length.inMilliseconds, 999999)}|'
      '${wave.map((w) => w.toRadixString(16)).join()}|$parts';

  /// Any number of loudness readings as [bars], the loudest one full height.
  static List<int> waveOf(List<double> levels) {
    if (levels.isEmpty) return List.filled(bars, 0);
    final top = max(.08, levels.reduce(max));
    return List.generate(bars, (i) {
      final from = i * levels.length ~/ bars;
      final to = max(from + 1, (i + 1) * levels.length ~/ bars);
      return (levels.sublist(from, to).reduce(max) / top * 15).round();
    });
  }
}

String minutes(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
