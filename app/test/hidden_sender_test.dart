// Trouble between two phones and the server. Real server, port 5298.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/core/xmpp.dart';

import 'people.dart';

const port = 5298;

void main() {
  late Process server;
  late Directory dir;
  final people = <Person>[];

  setUp(() async {
    Person.port = port;
    XmppTransport.grace = const Duration(milliseconds: 600);
    dir = Directory.systemTemp.createTempSync('nudge-door');
    server = await Process.start(
      'node',
      ['src/index.js'],
      workingDirectory: '../server',
      environment: {'PORT': '$port', 'DB_FILE': '${dir.path}/q.db'},
    );
    final up = Completer<void>();
    server.stdout.transform(utf8.decoder).listen((_) {
      if (!up.isCompleted) up.complete();
    });
    server.stderr.listen(stderr.add);
    await up.future.timeout(const Duration(seconds: 10));
  });
  tearDown(() async {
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

  /// [b] opens the invite of [a], who says yes.
  Future<void> befriend(Person a, Person b) async {
    b.store.addFriend(await a.link());
    await until(() => a.chat(b) != null, 'request');
    a.store.accept(a.chat(b)!);
    await until(() => b.chat(a)!.name != newFriend, 'accepted');
  }

  Future<void> talk(Person from, Person to, String text) async {
    from.store.send(from.chat(to)!, MsgKind.text, text);
    await until(() => to.chat(from)!.messages.any((m) => m.body == text), text);
    await until(
      () => from.chat(to)!.messages.any((m) => m.body == text && m.sent),
      '$text is marked sent',
    );
  }

  test('blocking while offline closes the door as well', () async {
    final a = await person('Asha');
    final bad = await person('Eve'), b = await person('Ravi');
    await befriend(a, bad);
    await befriend(a, b);
    await talk(a, b, 'before');
    final theirs = bad.chat(a)!;
    await a.wire.cut();
    await until(() => !a.store.online, 'away');
    a.store.block(a.chat(bad)!);
    a.wire.down = false;
    await talk(b, a, 'after');
    await until(
      () => a.boxes.every((x) => a.line.isSettled(x.id)),
      'told later',
    );
    bad.store.send(theirs, MsgKind.text, 'hello?');
    await Future.delayed(const Duration(milliseconds: 700));
    expect(theirs.last!.sent, isFalse);
  });

  test('messages arrive while nobody looks, and are counted', () async {
    final a = await person('Asha'), b = await person('Ravi');
    await befriend(a, b);
    b.store.wentAway();
    final before = b.line.effort;
    await talk(a, b, 'psst');
    expect(b.line.effort.got, greaterThan(before.got));
    expect(b.line.effort.all, b.boxes.length);
    await until(() => b.line.effort.open == b.boxes.length, 'all open');
    b.store.cameBack();
    await talk(b, a, 'yes?');
    expect(b.line.effort.sent, greaterThan(before.sent));
  });

  test('the server cannot tell from the length what something is', () async {
    final a = await person('Asha'), b = await person('Ravi');
    // Only the first packets to somebody who might still have 2.0.0 differ.
    Wire.sizes.clear();
    await befriend(a, b);
    expect(Wire.sizes.toSet(), {4098, 4096});
    Wire.sizes.clear();
    await talk(a, b, 'k');
    await talk(b, a, 'a much longer text, ' * 50);
    final onA = a.chat(b)!, onB = b.chat(a)!;
    a.store
      ..open(onA) // seen
      ..typing(onA)
      ..react(onA, onA.last!, '❤️')
      ..setNick(onA, 'Rav')
      ..setLife(onA, 168)
      ..setTheme(onA, 3)
      ..send(onA, MsgKind.nudge, '');
    await until(
      () => onB.lifetime.hours == 168 && !onA.lifetime.pending,
      'life',
    );
    await until(() => onA.last!.sent, 'nudge');
    await Future.delayed(const Duration(milliseconds: 300));
    expect(Wire.sizes.length, greaterThan(12));
    expect(Wire.sizes.toSet(), {4096});

    // Only what is really long takes more, and then a fixed step.
    Wire.sizes.clear();
    await talk(a, b, 'w' * 4000);
    expect(Wire.sizes.where((n) => n != 4096), [8192]);
    await Future.delayed(const Duration(milliseconds: 300));

    // A short voice looks like a long one, but for the number of pieces.
    Wire.sizes.clear();
    a.store.files = Files(Directory('${dir.path}/a'), a.account);
    b.store.files = Files(Directory('${dir.path}/b'), b.account);
    for (final n in [900, 31000]) {
      final sound = [for (var i = 0; i < n; i++) i % 251];
      await a.store.sendVoice(onA, sound, const Duration(seconds: 3), [1, 9]);
      final id = onA.last!.id;
      await until(() => onB.last!.id == id, 'voice of $n');
      expect(await b.store.files!.read(id, Files.partsOf(n)), sound);
    }
    expect(Wire.sizes.where((n) => n > 4096), [45056, 45056, 45056]);
    expect(Wire.sizes.toSet(), {4096, 45056});
  });

  test('nothing but the word is missing when "delivered" is off', () async {
    final a = await person('Asha'), b = await person('Ravi');
    for (final p in [a, b]) {
      p.store.saveProfile((p) => p.shareDelivered = false);
    }
    await befriend(a, b);
    await talk(a, b, 'one');
    await talk(a, b, 'two');
    await talk(b, a, 'three');
    await a.restart();
    await talk(b, a, 'four');
    await Future.delayed(const Duration(milliseconds: 600));
    for (final (me, other) in [(a, b), (b, a)]) {
      final mine = me.chat(other)!.messages.where((m) => m.mine);
      expect(mine.where((m) => !m.sent || m.delivered), isEmpty);
      // They go all the same, once the server cannot have them any more.
      final said = mine.where((m) => m.kind == MsgKind.text);
      expect(said, isNotEmpty);
      expect(said.every((m) => m.ends != null), isTrue);
      expect(me.line.boxes.all.length, 1);
    }
    // Reading still counts for those who share that.
    a.store.open(a.chat(b)!);
    await until(() => b.chat(a)!.last!.read, 'seen');
    a.store.closeChat();
    a.store.saveProfile((p) => p.shareDelivered = true);
    await talk(b, a, 'five');
    await until(() => b.chat(a)!.last!.delivered, 'on again');
  });

  test('an answer lost on the way: nothing arrives twice', () async {
    final a = await person('Asha'), b = await person('Ravi');
    b.wire.lose = 2;
    await befriend(a, b);
    expect(a.chat(b)!.messages, hasLength(1));
    a.wire.lose = 3;
    for (var i = 0; i < 4; i++) {
      await talk(a, b, 'n$i');
    }
    await Future.delayed(const Duration(milliseconds: 300));
    expect(a.wire.lose, 0);
    expect(
      b.chat(a)!.messages.map((m) => m.body).where((t) => t.startsWith('n')),
      ['n0', 'n1', 'n2', 'n3'],
    );
  });

  test('trouble on the way is tried again, in order and once', () async {
    final a = await person('Asha'), b = await person('Ravi');
    await befriend(a, b);
    await talk(a, b, 'start');
    a.wire.answer = 503;
    for (var i = 0; i < 5; i++) {
      a.store.send(a.chat(b)!, MsgKind.text, 'n$i');
    }
    await Future.delayed(const Duration(milliseconds: 700));
    a.wire.answer = 408; // a slow upload
    await Future.delayed(const Duration(milliseconds: 700));
    expect(a.chat(b)!.last!.sent, isFalse);
    a.wire.answer = null;
    await until(() => a.chat(b)!.last!.sent, 'sent');
    await until(() => b.chat(a)!.last!.body == 'n4', 'arrive');
    expect(
      b.chat(a)!.messages.map((m) => m.body).where((t) => t.startsWith('n')),
      ['n0', 'n1', 'n2', 'n3', 'n4'],
    );
  });

  test('a signal waits for a message on its way, and still comes', () async {
    final a = await person('Asha'), b = await person('Ravi');
    await befriend(a, b);
    await talk(a, b, 'start');
    a.wire.delay = const Duration(milliseconds: 300);
    a.store.send(a.chat(b)!, MsgKind.text, 'slow');
    a.store.open(a.chat(b)!);
    b.store.open(b.chat(a)!);
    await until(() => b.store.isHere(b.chat(a)!), 'here');
  });

  test('typing never overtakes messages that are waiting', () async {
    final a = await person('Asha'), b = await person('Ravi');
    await befriend(a, b);
    await talk(a, b, 'start');
    a.wire.delay = const Duration(milliseconds: 25);
    for (var i = 0; i < 70; i++) {
      a.store.send(a.chat(b)!, MsgKind.text, 'n$i');
      if (i % 10 == 9)
        a.line.sendNote(a.chat(b)!.id, Note(NoteKind.typing, newId()));
    }
    await until(() => a.chat(b)!.last!.sent, 'all sent');
    await until(() => b.chat(a)!.last!.body == 'n69', 'the last one');
    expect(b.chat(a)!.messages.where((m) => m.body.startsWith('n')).length, 70);
  });
}
