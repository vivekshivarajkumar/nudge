// What being connected costs with many friends, in bytes on the wire:
//   PORT=5288 FRIENDS=30 flutter test tool/cost_test.dart
// It starts no server, and adds no TLS or TCP headers.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/xmpp.dart';
import 'package:sodium/sodium_sumo.dart';

import '../test/store_kit.dart';

void main() {
  final env = Platform.environment;
  // PORT may name several servers, to compare them.
  for (final port in env['PORT']!.split(',')) {
    test(
      'cost $port',
      () => _cost(int.parse(port)),
      timeout: const Timeout(Duration(minutes: 3)),
    );
  }
}

Future<void> _cost(int port) async {
  final env = Platform.environment;
  final friends = int.parse(env['FRIENDS'] ?? '30');
  var up = 0, down = 0, packets = 0;
  final open = <Socket>[];
  final wire = await ServerSocket.bind('127.0.0.1', 0);
  wire.listen((phone) async {
    final server = await Socket.connect('127.0.0.1', port);
    open.addAll([phone, server]);
    phone.listen(
      (d) {
        up += d.length;
        packets++;
        server.add(d);
      },
      onDone: server.destroy,
      onError: (_) {},
    );
    server.listen(
      (d) {
        down += d.length;
        packets++;
        phone.add(d);
      },
      onDone: phone.destroy,
      onError: (_) {},
    );
  });
  final na = await SodiumSumoInit.init();
  Account person() => Account.fromSeed(na, na.randombytes.buf(32));
  final me = person();
  late XmppTransport line;
  await startStore(
    me,
    line: (prefs) => line = XmppTransport(
      me,
      Uri.parse('ws://127.0.0.1:${wire.port}/ws'),
      'localhost',
      prefs,
    ),
  );
  // Until nothing has been said for a while.
  Future<void> all(String what) async {
    final watch = Stopwatch()..start();
    var last = -1, quiet = 0, done = 0;
    while (quiet < 25) {
      await Future.delayed(const Duration(milliseconds: 20));
      if (packets == last && packets > 0) {
        quiet++;
      } else {
        (last, quiet, done) = (packets, 0, watch.elapsedMilliseconds);
      }
    }
    print('$port, $what: $done ms, up $up, down $down bytes, $packets packets');
    up = down = packets = 0;
  }

  for (var i = 0; i < friends; i++) {
    await line.boxes.make(peer: person().id);
  }
  line.start();
  await all('$friends friends, first time');
  for (final s in open.toList()) {
    s.destroy();
  }
  open.clear();
  await Future.delayed(const Duration(milliseconds: 300));
  up = down = packets = 0;
  line.wake();
  await all('$friends friends, connected again');
  // It checks all of them for a while after something broke.
  await Future.delayed(const Duration(seconds: 17));
  up = down = packets = 0;
  await Future.delayed(const Duration(seconds: 62));
  print('$port, idle for 62 s: up $up, down $down bytes, $packets packets');
  line.dispose();
}
