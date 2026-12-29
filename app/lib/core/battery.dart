import 'dart:convert';
import 'dart:io';

import 'crypto.dart';
import 'phone.dart';
import 'road.dart';

/// What the connections did since the app was started. No names and no IDs.
typedef Effort = ({int open, int all, int breaks, int sent, int got});

/// What Nudge costs, noted down every half hour for a month. It is shown in
/// Advanced settings, and stays on this phone unless somebody shares it from
/// there. It counts connections
/// and packets, and has no names, IDs, words or time of day in it.
class BatteryLog {
  final File _file;
  final Account _account;
  BatteryLog(this._file, this._account);

  static const every = Duration(minutes: 30), keep = Duration(days: 31);

  /// What a row says. All but the first line are since the row before.
  static const columns = [
    'minutes', // since the row before
    'restarted', // the phone was, in between
    'level', 'charging', 'screen_on', 'dozing', 'exempt', 'network', // now
    'app_open_s',
    'connections', 'mailboxes', // now
    'breaks', 'sent', 'received',
    'bytes_down', 'bytes_up',
    'cpu_ms',
    // Only while not charging, and zero when the phone does not say.
    'cpu_battery_ms', 'radio_ms',
    'cpu_uah', 'wifi_uah', 'mobile_uah',
    'tor', // now
  ];

  List<List<Object?>> _rows = [];

  /// Android's own numbers, which only go up until it starts them again.
  Map<String, int> _before = {};
  Effort? _did;
  (int, int)? _last;
  bool _loaded = false, _over = false;
  Future<void> _tail = Future.value();

  // A timer sample already writing the old report must finish before clear.
  Future<T> _serial<T>(Future<T> Function() action) {
    final next = _tail.then((_) => action());
    _tail = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  /// How long Nudge was on the screen.
  final _open = Stopwatch();
  void front(bool on) => on ? _open.start() : _open.stop();

  Future<void> _load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final j = jsonDecode(_account.openLocal(await _file.readAsString()));
      _rows = [for (final r in j['rows']) List<Object?>.from(r)];
      _before = Map<String, int>.from(j['before']);
      _last = (j['last'][0], j['last'][1]);
    } catch (_) {
      // The first time, or damaged. It is only a statistic.
    }
  }

  static int _since(int now, int? before) =>
      before == null || now < before ? now : now - before;

  /// Every minute or so. Writes a row when it is time, or when [now] asks.
  Future<void> tick(Effort did, {bool now = false}) =>
      _serial(() => _sample(did, now: now));

  Future<void> _sample(Effort did, {required bool now}) async {
    if (!Phone.android || _over) return;
    try {
      await _load();
      final (boot, up) = await Phone.clock;
      final same = _last?.$1 == boot;
      if (same && up - _last!.$2 < (now ? 1000 : every.inMilliseconds)) {
        return;
      }
      final p = await Phone.power;
      if (p == null) return;
      final first = _last == null;
      int of(String name) => p[name] as int? ?? 0;
      int more(String name) => _since(of(name), _before[name]);
      final d = _did;
      final row = [
        ((same ? up - _last!.$2 : up) / 60000).round(),
        same || first ? 0 : 1,
        of('level'),
        of('charging'),
        of('screen'),
        of('dozing'),
        of('exempt'),
        p['network'],
        _open.elapsed.inSeconds,
        did.open,
        did.all,
        _since(did.breaks, d?.breaks),
        _since(did.sent, d?.sent),
        _since(did.got, d?.got),
        more('down'),
        more('up'),
        more('cpu'),
        more('cpuBattery'),
        more('radio'),
        more('cpuPower') ~/ 3600,
        more('wifiPower') ~/ 3600,
        more('mobilePower') ~/ 3600,
        Road.hidden ? 1 : 0,
      ];
      _open.reset();
      // The first time there is nothing to compare with.
      if (!first) _rows.add(row);
      _before = {
        for (final MapEntry(:key, :value) in p.entries)
          if (value is int) key: value,
      };
      _did = did;
      _last = (boot, up);
      var minutes = 0, from = _rows.length;
      while (from > 0 && minutes < keep.inMinutes) {
        minutes += _rows[--from][0]! as int;
      }
      _rows.removeRange(0, from);
      if (_over) return;
      await _file.parent.create(recursive: true);
      final next = File('${_file.path}.next');
      await next.writeAsString(
        _account.sealLocal(
          jsonEncode({
            'rows': _rows,
            'before': _before,
            'last': [boot, up],
          }),
        ),
      );
      await next.rename(_file.path);
    } catch (_) {
      // Never in the way of the app.
    }
  }

  /// Clear only this app's report. Start counting from the current device
  /// totals, so the next sample cannot bring back pre-clear usage.
  Future<void> clear(Effort? did) => _serial(() async {
    if (_over) return;
    final next = File('${_file.path}.next');
    if (await next.exists()) await next.delete();
    if (await _file.exists()) await _file.delete();
    _loaded = true;
    _rows.clear();
    _last = null;
    _before.clear();
    _did = null;
    _open.reset();
    if (did != null) await _sample(did, now: true);
  });

  /// How long it has been noting down.
  Future<Duration> get length => _serial(() async {
    await _load();
    return Duration(minutes: _rows.fold(0, (n, r) => n + (r[0]! as int)));
  });

  /// What it all adds up to, to show on the phone itself.
  Future<BatterySummary> summary() => _serial(() async {
    await _load();
    return BatterySummary.of(_rows);
  });

  /// The same as a file, for somebody who wants to send it.
  Future<String> report() => _serial(() async {
    await _load();
    final about = await Phone.about;
    return [
      '# Nudge battery report',
      for (final MapEntry(:key, :value) in (about ?? const {}).entries)
        '# $key: $value',
      columns.join(','),
      for (final r in _rows) r.join(','),
      '',
    ].join('\n');
  });

  Future<void> destroy() => _serial(() async {
    _over = true;
    _rows = [];
    try {
      if (await _file.exists()) await _file.delete();
    } on FileSystemException {
      // Without the account's key nobody can read it.
    }
  });
}

/// The rows of a [BatteryLog] added up, for the page in Advanced settings.
class BatterySummary {
  /// How long it has been noting down, and how long Nudge was on the screen.
  final Duration length, open;

  /// Bytes, and milliseconds of the processor and of the radio.
  final int down, up, cpuMs, radioMs;

  /// Millionths of an ampere hour. Zero when the phone does not say.
  final int uah;
  final int breaks, sent, got;

  /// Connections that are open now, of so many.
  final int connections, mailboxes;

  /// Day by day, the oldest first and the past 24 hours last: [uah] of each,
  /// or its [cpuMs] when the phone does not say.
  final List<int> days;
  const BatterySummary({
    required this.length,
    required this.open,
    required this.down,
    required this.up,
    required this.cpuMs,
    required this.radioMs,
    required this.uah,
    required this.breaks,
    required this.sent,
    required this.got,
    required this.connections,
    required this.mailboxes,
    required this.days,
  });

  bool get isEmpty => length == Duration.zero;

  factory BatterySummary.of(List<List<Object?>> rows) {
    final at = {for (final (i, name) in BatteryLog.columns.indexed) name: i};
    int cell(List<Object?> row, String name) => switch (row[at[name]!]) {
      final int n => n,
      _ => 0,
    };
    int sum(String name) => rows.fold(0, (n, r) => n + cell(r, name));
    int power(List<Object?> r) =>
        cell(r, 'cpu_uah') + cell(r, 'wifi_uah') + cell(r, 'mobile_uah');
    final uah = rows.fold(0, (n, r) => n + power(r));
    final minutes = sum('minutes');
    // Rows have no time of day, only how long after the one before they came.
    final days = List.filled(((minutes + 1439) ~/ 1440).clamp(0, 7), 0);
    var ago = 0;
    for (final r in rows.reversed) {
      final day = ago ~/ 1440;
      if (day >= days.length) break;
      days[days.length - 1 - day] += uah > 0 ? power(r) : cell(r, 'cpu_ms');
      ago += cell(r, 'minutes');
    }
    return BatterySummary(
      length: Duration(minutes: minutes),
      open: Duration(seconds: sum('app_open_s')),
      down: sum('bytes_down'),
      up: sum('bytes_up'),
      cpuMs: sum('cpu_ms'),
      radioMs: sum('radio_ms'),
      uah: uah,
      breaks: sum('breaks'),
      sent: sum('sent'),
      got: sum('received'),
      connections: rows.isEmpty ? 0 : cell(rows.last, 'connections'),
      mailboxes: rows.isEmpty ? 0 : cell(rows.last, 'mailboxes'),
      days: days,
    );
  }
}
