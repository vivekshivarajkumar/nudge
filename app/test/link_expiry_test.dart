// A link nobody used ends after 24 hours, so a link that leaked stops being
// of use to a stranger. A friend who opened it in time still gets in, even if
// this phone was off until later. Real server, port 5321.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/mailbox.dart';
import 'package:nudge/core/xmpp.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium_sumo.dart';

import 'people.dart';

void main() {
  var shift = Duration.zero;
  setUp(() => Mailboxes.clock = () => DateTime.now().add(shift));
  tearDown(() {
    shift = Duration.zero;
    Mailboxes.clock = DateTime.now;
  });

  group('the rule', () {
    late Mailboxes boxes;
    setUp(() async {
      final na = SodiumSumoInit.init() as SodiumSumo;
      SharedPreferences.setMockInitialValues({});
      boxes = Mailboxes(
        Account.fromSeed(na, na.randombytes.buf(32)),
        await SharedPreferences.getInstance(),
      );
    });

    test('an unused link ends after 24 hours', () async {
      final link = await boxes.make();
      final made = DateTime.fromMillisecondsSinceEpoch(link.made);
      expect(boxes.expiredAt(made.add(const Duration(hours: 23))), isEmpty);
      expect(boxes.expiredAt(made.add(const Duration(hours: 25))), [link]);
    });

    test('a code shown on this phone does not end on its own', () async {
      final shown = await boxes.make()
        ..shown = true;
      final made = DateTime.fromMillisecondsSinceEpoch(shown.made);
      expect(boxes.expiredAt(made.add(const Duration(days: 3))), isEmpty);
    });

    test('beyond 20 unused links the oldest still end at once', () async {
      for (var i = 0; i < Mailboxes.mostUnused + 2; i++) {
        await boxes.make();
      }
      expect(boxes.stale, hasLength(2));
    });
  });

  group('with a server', () {
    late Process server;
    late Directory dir;
    final people = <Person>[];

    setUp(() async {
      Person.port = 5321;
      XmppTransport.grace = const Duration(milliseconds: 600);
      dir = Directory.systemTemp.createTempSync('nudge-expiry');
      server = await Process.start(
        'node',
        ['src/index.js'],
        workingDirectory: '../server',
        environment: {'PORT': '${Person.port}', 'DB_FILE': '${dir.path}/q.db'},
      );
      final up = Completer<void>();
      server.stdout.transform(utf8.decoder).listen((_) {
        if (!up.isCompleted) up.complete();
      });
      server.stderr.listen(stderr.add);
      await up.future.timeout(const Duration(seconds: 10));
    });
    tearDown(() async {
      XmppTransport.expiryCheck = const Duration(minutes: 10);
      XmppTransport.readFirst = const Duration(minutes: 1);
      for (final p in people) {
        p.store.transport?.dispose();
        await p.wire.stop();
      }
      people.clear();
      server.kill();
      await server.exitCode;
      dir.deleteSync(recursive: true);
    });

    Future<Person> person(String name) async {
      final p = Person();
      people.add(p);
      await p.start(name);
      return p;
    }

    bool waiting(Person p) => p.boxes.any((b) => b.unused && !b.shown);

    test(
      'opened in time while this phone was off: they still get in',
      () async {
        XmppTransport.expiryCheck = const Duration(milliseconds: 200);
        XmppTransport.readFirst = const Duration(seconds: 2);
        final a = await person('Asha'), b = await person('Ravi');
        shift = const Duration(hours: -23); // the link is made at hour 0
        final invite = await a.link();
        shift = Duration.zero; // hour 23: Ravi opens it, Asha's phone is off
        await a.wire.cut();
        b.store.addFriend(invite);
        await Future.delayed(const Duration(seconds: 2));
        shift = const Duration(hours: 7); // Asha comes back at hour 30
        a.wire.down = false;
        await a.restart();
        await until(() => a.chat(b) != null, 'Ravi is there');
      },
    );

    test('opened after 24 hours: they do not get in', () async {
      final a = await person('Asha'), b = await person('Ravi');
      shift = const Duration(hours: -25);
      final invite = await a.link();
      shift = Duration.zero;
      b.store.addFriend(invite);
      await until(() => !waiting(a), 'the link ended');
      await Future.delayed(const Duration(seconds: 2));
      expect(a.chat(b), isNull);
    });

    test('a code on the screen still works after days', () async {
      shift = const Duration(days: -3);
      final a = await person('Asha'), b = await person('Ravi');
      final code = (await a.store.newInvite(toShow: true))!;
      shift = Duration.zero;
      b.store.addFriend(code);
      await until(() => a.chat(b) != null, 'Ravi is there');
    });

    test('with the app left open, the link ends on its own', () async {
      XmppTransport.expiryCheck = const Duration(milliseconds: 200);
      XmppTransport.readFirst = Duration.zero;
      final a = await person('Asha'), b = await person('Ravi');
      final invite = await a.link();
      await Future.delayed(const Duration(seconds: 1));
      expect(waiting(a), isTrue, reason: 'still in time');
      shift = const Duration(hours: 25);
      await until(() => !waiting(a), 'the link ended');
      shift = Duration.zero;
      b.store.addFriend(invite);
      await Future.delayed(const Duration(seconds: 3));
      expect(a.chat(b), isNull);
    });
  });
}
