// The same order on every phone, also when messages are stuck for a while.
// Real server, port 5331.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/xmpp.dart';

import 'people.dart';

extension on Person {
  Chat get g => store.friends.singleWhere((c) => c.group != null);
  bool has(String text) => g.messages.any((m) => m.body == text);
  List<String> get said => saidIn(g);
}

List<String> saidIn(Chat c) => [
  for (final m in c.messages)
    if (!m.isLine) m.body,
];

void main() {
  late Process server;
  late Directory dir;
  final people = <Person>[];

  setUp(() async {
    Person.port = int.parse(Platform.environment['ORDER_PORT'] ?? '5331');
    Store.missingAfter = const Duration(milliseconds: 600);
    Store.agreeWithin = Duration.zero;
    XmppTransport.grace = const Duration(milliseconds: 300);
    Message.fresh = const Duration(seconds: 20);
    dir = Directory.systemTemp.createTempSync('nudge-order');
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
    await p.start(name);
    people.add(p);
    return p;
  }

  Future<List<Person>> group(List<String> names) async {
    final who = [for (final n in names) await person(n)];
    await who.first.store.createGroup('Trip', const []);
    for (final p in who.skip(1)) {
      final link = await who.first.store.groupLink(who.first.g, review: false);
      await p.store.joinGroup(Invite.parse(link!)!);
      await until(() => who.first.g.group!.people.length > 1, 'in');
    }
    await until(
      () =>
          who.every(
            (p) =>
                p.store.friends.any((c) => c.group != null) &&
                p.g.group!.isIn &&
                p.g.group!.people.length == who.length,
          ) &&
          {for (final p in who) p.g.group!.stamp}.length == 1,
      'everybody is in',
    );
    // Everybody has written to everybody, so that nothing is new any more.
    for (final p in who) {
      p.store.send(p.g, MsgKind.text, 'hi from ${p.store.profile.name}');
      await until(
        () => who.every((q) => q.said.length == who.indexOf(p) + 1),
        'hi',
      );
      await until(() => p.g.messages.last.sent, 'hi is sent');
    }
    for (final p in who) {
      for (final m in [...p.g.messages]) {
        p.store.deleteMessage(p.g, m);
      }
    }
    return who;
  }

  test('a message that was stuck comes last for everybody', () async {
    final [asha, ravi, mina] = await group(['Asha', 'Ravi', 'Mina']);
    await asha.wire.cut();
    await until(() => !asha.store.online, 'Asha is away');
    asha.store.send(asha.g, MsgKind.text, 'stuck');
    ravi.store.send(ravi.g, MsgKind.text, 'two');
    await until(() => mina.has('two'), 'two');
    mina.store.send(mina.g, MsgKind.text, 'three');
    await until(() => ravi.has('three'), 'three');
    asha.wire.down = false;
    await until(
      () => [asha, ravi, mina].every((p) => p.said.length == 3),
      'everybody has all',
    );
    await until(
      () => asha.g.messages.every((m) => !m.mine || m.sent),
      'all sent',
    );
    for (final p in [asha, ravi, mina]) {
      expect(p.said, ['two', 'three', 'stuck'], reason: p.store.profile.name);
    }
  });

  /// All have [n], and what they sent is sent.
  Future<void> settled(List<Person> who, int n) => until(
    () => who.every(
      (p) => p.said.length == n && p.g.messages.every((m) => !m.mine || m.sent),
    ),
    'everybody has $n: ${[for (final p in who) p.said.length]}',
  );
  void same(List<Person> who) {
    for (final p in who.skip(1)) {
      expect(p.said, who.first.said, reason: p.store.profile.name);
    }
    for (final p in who) {
      final lines = [
        for (final m in p.g.messages)
          if (m.kind == MsgKind.event) m.body,
      ];
      expect(lines, isEmpty, reason: '${p.store.profile.name}: false alarm');
    }
  }

  test('it waits at the end on the phone it was written on', () async {
    final [asha, ravi, mina] = await group(['Asha', 'Ravi', 'Mina']);
    Message.fresh = const Duration(milliseconds: 200);
    // Packed already, but the server cannot be reached.
    asha.wire.answer = 503;
    asha.store
      ..send(asha.g, MsgKind.text, 'stuck')
      ..send(asha.g, MsgKind.text, 'stuck too');
    await Future.delayed(const Duration(milliseconds: 500));
    ravi.store.send(ravi.g, MsgKind.text, 'two');
    await until(() => mina.has('two') && asha.has('two'), 'two');
    mina.store.send(mina.g, MsgKind.text, 'three');
    await until(() => ravi.has('three') && asha.has('three'), 'three');
    expect(asha.said, ['two', 'three', 'stuck', 'stuck too']);
    asha.wire.answer = null;
    await settled([asha, ravi, mina], 4);
    expect(asha.said, ['two', 'three', 'stuck', 'stuck too']);
    same([asha, ravi, mina]);
    // It is shown with the time at which it left.
    final [_, three, stuck, _] = asha.g.messages;
    expect(stuck.at.isAfter(three.at), isTrue);
    expect(stuck.wrote.isBefore(three.at), isTrue);
  });

  test('an answer is below what it answers, also with wrong clocks', () async {
    final [asha, ravi, mina] = await group(['Asha', 'Ravi', 'Mina']);
    // A little off, more than the server is asked about, and hours off.
    for (final wrong in const [
      (Duration(seconds: 40), Duration(seconds: -50)),
      (Duration(hours: 3), Duration(minutes: -25)),
    ]) {
      asha.line.clock = () => DateTime.now().add(wrong.$1);
      mina.line.clock = () => DateTime.now().add(wrong.$2);
      // The server's time comes with the first answer.
      final had = asha.said.length;
      for (final p in [asha, mina, ravi]) {
        p.store.send(p.g, MsgKind.text, 'first');
      }
      await settled([asha, ravi, mina], had + 3);
      for (final p in [asha, ravi, mina]) {
        for (final m in [...p.g.messages.where((m) => m.body == 'first')]) {
          p.store.deleteMessage(p.g, m);
        }
      }
      final before = had;
      for (var i = 0; i < 4; i++) {
        for (final p in [asha, mina, ravi]) {
          final text = '${wrong.$1.inSeconds} $i ${p.store.profile.name}';
          p.store.send(p.g, MsgKind.text, text);
          await until(() => [asha, ravi, mina].every((q) => q.has(text)), text);
          // Everybody has seen it, so whatever comes next is below it.
          for (final q in [asha, ravi, mina]) {
            expect(q.said.last, text, reason: q.store.profile.name);
          }
        }
      }
      await settled([asha, ravi, mina], before + 12);
      same([asha, ravi, mina]);
    }
    for (final m in ravi.g.messages) {
      expect(m.at.isAfter(DateTime.now()), isFalse, reason: 'in the future');
    }
  });

  test('one member who gets it late has it in the same place', () async {
    final [asha, ravi, mina] = await group(['Asha', 'Ravi', 'Mina']);
    asha.wire.stuck = (to) =>
        to == mina.line.boxes.pair(mina.g.id, asha.g.group!.me)?.id;
    asha.store.send(asha.g, MsgKind.text, 'early');
    await until(() => ravi.has('early'), 'early');
    // Others have it, so for Asha it is not at the end any more.
    for (var i = 0; i < 5; i++) {
      ravi.store.send(ravi.g, MsgKind.text, 'more $i');
      await until(() => mina.has('more $i') && asha.has('more $i'), '$i');
    }
    expect(asha.said.first, 'early');
    mina.store.open(mina.g);
    mina.store.closeChat();
    expect(mina.said, hasLength(5));
    asha.wire.stuck = null;
    await settled([asha, ravi, mina], 6);
    same([asha, ravi, mina]);
    final late = mina.g.messages.firstWhere((m) => m.body == 'early');
    expect(late.late, Late.news);
    expect(mina.g.unread, 1);
    expect(mina.g.news, [late]);
    mina.store.open(mina.g);
    expect(late.late, Late.shown);
    mina.store.noticed(late);
    expect(late.late, Late.no);
    expect(ravi.g.messages.every((m) => m.late == Late.no), isTrue);
  });

  test('a blocked packet survives restart with the same sealed body and retry label', () async {
    final [a, b] = await group(['Alice', 'Bob']);
    a.wire.answer = 503;
    a.store.send(a.g, MsgKind.text, 'one copy');
    final id = a.g.messages.last.id;
    pending() {
      final box = a.line.boxes.pair(a.g.id, b.g.group!.me)!;
      return a.line.ratchets
          .pending(box, box.people.keys.single)
          .where((p) => p.id.startsWith(id))
          .singleOrNull;
    }

    await until(() => pending() != null, 'saved before delivery');
    final first = pending()!;
    await a.restart();
    final second = pending()!;
    expect(second.wire, first.wire);
    expect(second.sealed, first.sealed);
    expect(second.at, first.at);
    a.wire.answer = null;
    await until(
      () => b.has('one copy') && pending() == null,
      'accepted and retired',
    );
    expect(b.said, ['one copy']);
  });

  test('the order is the same after a restart', () async {
    final [asha, ravi] = await group(['Asha', 'Ravi']);
    asha.wire.stuck = (_) => true;
    asha.store.send(asha.g, MsgKind.text, 'stuck');
    for (final t in ['a', 'b']) {
      ravi.store.send(ravi.g, MsgKind.text, t);
      await until(() => asha.has(t), t);
    }
    // As the file has it: in the order it was written down.
    Chat again(Chat c) {
      final j = jsonDecode(jsonEncode(c.toJson())) as Map<String, dynamic>;
      (j['ms'] as List).shuffle();
      return Chat.fromJson(j);
    }

    expect(saidIn(again(asha.g)), ['a', 'b', 'stuck']);
    asha.wire.stuck = null;
    await settled([asha, ravi], 3);
    expect(saidIn(again(asha.g)), asha.said);
    expect(saidIn(again(ravi.g)), asha.said);
  });

  test('all in-flight copies share a place until every attempt fails', () {
    Message.fresh = Duration.zero;
    var n = 0;
    final m = Message(MsgKind.text, 'hi', mine: true)..toPlace = () => ++n;
    m.beginPost();
    m.beginPost();
    m.endPost(accepted: false);
    m.leave();
    expect(m.place, 1);
    m.endPost(accepted: false);
    m.beginPost();
    expect(m.place, 2);
    m.endPost(accepted: true);
    m.leave();
    expect(m.place, 2);
  });

  for (final seed in [1798566717555, DateTime.now().millisecondsSinceEpoch]) {
    test('phones agree after many cuts (seed $seed)', () async {
      final who = await group(['Asha', 'Ravi', 'Mina', 'Dev']);
      Message.fresh = const Duration(milliseconds: 150);
      final r = Random(seed);
      var n = 0;
      for (var round = 0; round < 40; round++) {
        final p = who[r.nextInt(who.length)];
        switch (r.nextInt(5)) {
          case 0:
            p.wire.answer = 503;
          case 1:
            p.wire.answer = null;
          case 2 when round.isEven:
            await p.wire.cut();
          default:
            p.store.send(p.g, MsgKind.text, 'm${n++}');
        }
        if (r.nextBool()) p.wire.down = false;
        await Future.delayed(Duration(milliseconds: r.nextInt(120)));
      }
      for (final p in who) {
        p.wire
          ..answer = null
          ..down = false;
      }
      await settled(who, n);
      for (final p in who.skip(1)) {
        expect(p.said, who.first.said, reason: 'seed $seed');
      }
    });
  }
}
