import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/battery.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/phone.dart';
import 'package:sodium/sodium_sumo.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('nudge/android');
  const effort = (open: 3, all: 4, breaks: 1, sent: 5, got: 7);
  late Directory dir;
  late Account account;
  late File file;
  var boot = 1, minutes = 0, used = 1000;

  setUpAll(() {
    final na = SodiumSumoInit.init() as SodiumSumo;
    account = Account.fromSeed(na, na.randombytes.buf(32));
  });
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('battery');
    file = File('${dir.path}/power/log');
    boot = 1;
    minutes = 10;
    used = 1000;
    Phone.android = true;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => switch (call.method) {
        'clock' => [boot, minutes * 60000],
        'power' => {
          'level': 80,
          'charging': 0,
          'screen': 0,
          'dozing': 1,
          'exempt': 1,
          'network': 'wifi',
          'down': used,
          'up': used,
          'cpu': used,
          'cpuPower': used * 3600,
        },
        'about' => {'phone': 'Maker Model', 'android': 34},
        _ => null,
      },
    );
  });
  tearDown(() async {
    Phone.android = Platform.isAndroid;
    messenger.setMockMethodCallHandler(channel, null);
    await dir.delete(recursive: true);
  });

  Future<List<Map<String, String>>> rows(BatteryLog log) async => [
    for (final line in (await log.report()).split('\n'))
      if (line.startsWith(RegExp('[0-9]')))
        Map.fromIterables(BatteryLog.columns, line.split(',')),
  ];

  test(
    'clear waits for a running sample and starts a fresh baseline',
    () async {
      final log = BatteryLog(file, account);
      await log.tick(effort);
      minutes += 30;
      used += 100;
      final sample = log.tick(effort);
      await log.clear(effort);
      await sample;
      await log.tick(effort, now: true);
      expect(await rows(log), isEmpty);
      expect((await BatteryLog(file, account).summary()).isEmpty, isTrue);
      minutes += 30;
      used += 25;
      await log.tick((open: 3, all: 4, breaks: 1, sent: 6, got: 8));
      final [row] = await rows(log);
      expect(row['bytes_down'], '25');
      expect(row['sent'], '1');
      expect(row['received'], '1');
    },
  );

  test('notes the difference every half hour', () async {
    final log = BatteryLog(file, account);
    await log.tick(effort);
    expect(await rows(log), isEmpty);
    minutes += 29;
    await log.tick(effort);
    expect(await rows(log), isEmpty);
    minutes += 1;
    used += 250;
    await log.tick((open: 4, all: 4, breaks: 1, sent: 6, got: 9));
    final [row] = await rows(log);
    expect(row['minutes'], '30');
    expect(row['bytes_down'], '250');
    expect(row['cpu_uah'], '250');
    expect(row['connections'], '4');
    expect(row['sent'], '1');
    expect(row['received'], '2');
    expect(row['breaks'], '0');
    expect(row['network'], 'wifi');
  });

  test('goes on after the app or the phone started again', () async {
    await BatteryLog(file, account).tick(effort);
    minutes += 30;
    used += 100;
    await BatteryLog(file, account).tick(effort);
    boot++;
    minutes = 5; // since the phone started
    used = 40;
    final log = BatteryLog(file, account);
    await log.tick(effort);
    final [a, b] = await rows(log);
    expect(a['bytes_up'], '100');
    expect(a['restarted'], '0');
    expect(b['minutes'], '5');
    expect(b['bytes_up'], '40');
    expect(b['restarted'], '1');
  });

  test('adds it up for the page in Advanced settings', () async {
    final log = BatteryLog(file, account);
    expect((await log.summary()).isEmpty, isTrue);
    await log.tick(effort);
    minutes += 30;
    used += 250;
    await log.tick((open: 4, all: 5, breaks: 1, sent: 6, got: 9));
    final first = await log.summary();
    final [row] = await rows(log);
    int of(String name) => int.parse(row[name]!);
    expect(first.length, const Duration(minutes: 30));
    expect(first.down, 250);
    expect(first.uah, of('cpu_uah') + of('wifi_uah') + of('mobile_uah'));
    expect(first.uah, greaterThan(0));
    expect(first.days, [first.uah]);
    expect((first.connections, first.mailboxes), (4, 5));
    expect((first.sent, first.got), (of('sent'), of('received')));
    // Two more days, with something used only on the last one.
    minutes += 1440;
    await log.tick(effort);
    minutes += 1440;
    used += 100;
    await log.tick(effort);
    final later = await log.summary();
    expect(later.length, const Duration(minutes: 2910));
    expect(later.days, hasLength(3));
    expect(later.days.first, first.uah);
    expect(later.days[1], 0);
    expect(later.days.last, later.uah - first.uah);
    expect(later.down, 350);
  });

  test('keeps a month', () async {
    final log = BatteryLog(file, account);
    await log.tick(effort);
    for (var day = 0; day < 40; day++) {
      minutes += 1440;
      await log.tick(effort);
    }
    expect((await log.length).inDays, 31);
  });

  test('is locked on the phone, and goes when you log out', () async {
    final log = BatteryLog(file, account);
    await log.tick(effort);
    expect(await file.readAsString(), isNot(contains('rows')));
    await log.destroy();
    minutes += 60;
    await log.tick(effort);
    expect(await file.exists(), isFalse);
  });

  test('a damaged file starts again', () async {
    await file.parent.create();
    await file.writeAsString('nonsense');
    final log = BatteryLog(file, account);
    await log.tick(effort);
    minutes += 30;
    await log.tick(effort);
    expect(await rows(log), hasLength(1));
  });

  test('says nothing about people or the date', () async {
    final log = BatteryLog(file, account);
    await log.tick(effort);
    minutes += 30;
    await log.tick(effort);
    final text = await log.report();
    expect(text, contains('# phone: Maker Model'));
    expect(text, isNot(contains(account.id)));
    expect(text, isNot(contains('20${DateTime.now().year % 100}-')));
  });
}
