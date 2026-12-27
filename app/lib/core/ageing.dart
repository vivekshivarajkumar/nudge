import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import 'phone.dart';

/// How long messages stay, in hours. Zero keeps them.
const lifetimes = [24, 168, 0];

String lifetimeName(int hours) => switch (hours) {
  0 => 'Never',
  168 => 'After 7 days',
  _ => 'After $hours hours',
};

/// What the two phones of a chat agree on. The newest change counts, and of two
/// at the same moment the one with the higher ID.
class Lifetime {
  int hours, revision;
  String? change;

  /// Your change, until they have it.
  bool pending;
  Lifetime(this.hours, {this.revision = 0, this.change, this.pending = false});

  bool isOlderThan(int revision, String change) =>
      revision > this.revision ||
      revision == this.revision && change.compareTo(this.change ?? '') >= 0;

  List<Object?> toJson() => [hours, revision, change, pending];

  /// Chats from before this stay as they are.
  factory Lifetime.fromJson(Object? j) => switch (j) {
    [
      final int hours,
      final int revision,
      final String? change,
      final bool pending,
    ]
        when lifetimes.contains(hours) =>
      Lifetime(hours, revision: revision, change: change, pending: pending),
    _ => Lifetime(0),
  };
}

/// The clock that messages age by, in milliseconds. It runs with the time since
/// the phone was switched on, which nobody can set, so another date neither
/// keeps a message nor deletes it early. Only for the time the phone was off
/// the date has to do.
class Ageing {
  final SharedPreferences _prefs;
  Ageing(this._prefs) {
    try {
      final [boot as int, up as int, wall as int, age as int] =
          jsonDecode(_prefs.getString(_key)!) as List;
      _last = (boot, up, wall);
      _age = age;
    } catch (_) {
      // The first time.
    }
  }

  static const _key = 'ageing';

  /// How often the phone was started, and the milliseconds since.
  static Future<(int, int)> Function() clock = () => Phone.clock;
  static DateTime Function() date = DateTime.now;

  (int, int, int)? _last;
  int? _age;

  /// As of the last [tick].
  int get now => _age ?? date().millisecondsSinceEpoch;

  Future<int> tick() async {
    final (boot, up) = await clock();
    final wall = date().millisecondsSinceEpoch;
    if (_last case (final boot0, final up0, final wall0)) {
      _age =
          _age! +
          (boot == boot0 && up >= up0
              ? up - up0
              : max(0, max(up, wall - wall0)));
    } else {
      _age = wall;
    }
    _last = (boot, up, wall);
    return _age!;
  }

  Future<void> save() async {
    final (boot, up, wall) = _last!;
    await _prefs.setString(_key, jsonEncode([boot, up, wall, _age]));
  }
}
