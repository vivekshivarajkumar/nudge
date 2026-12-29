// What the server gets to see, checked on every byte that phones hand to it.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/xmpp.dart';

import 'people.dart';

void main() {
  late Process server;
  late Directory dir;
  final people = <Person>[];

  setUp(() async {
    Person.port = 5311;
    Store.agreeWithin = Duration.zero;
    XmppTransport.grace = const Duration(milliseconds: 600);
    dir = Directory.systemTemp.createTempSync('nudge-privacy');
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
    Wire.all.clear();
    Wire.sizes.clear();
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

  /// All of it as text, one byte to one character.
  String given() => Wire.all.map(latin1.decode).join('\n');
  String onDisk() => [
    for (final f in dir.listSync().whereType<File>())
      if (f.path.contains('q.db')) latin1.decode(f.readAsBytesSync()),
  ].join('\n');

  /// As it is, and in the ways it could be wrapped up without a key.
  Iterable<String> waysToSay(String word) sync* {
    final plain = utf8.encode(word);
    yield latin1.decode(plain);
    yield [for (final b in plain) b.toRadixString(16).padLeft(2, '0')].join();
    for (var skip = 0; skip < 3; skip++) {
      final all = base64Encode([...List.filled(skip, 0), ...plain]);
      // The ends depend on what stands next to it.
      yield all.substring(skip == 0 ? 0 : skip + 1, all.length - 4);
    }
  }

  void neverSaid(String where, Iterable<String> words) {
    for (final word in words) {
      expect(word.length, greaterThan(7), reason: 'too short to look for');
      for (final way in waysToSay(word)) {
        expect(where.contains(way), isFalse, reason: '$word as $way');
      }
    }
  }

  /// How many messages wait, by the server's own file.
  Future<int> waiting() async {
    final r = await Process.run('node', [
      '--no-warnings',
      '-e',
      'const { DatabaseSync } = require("node:sqlite");'
          'const db = new DatabaseSync(process.argv[1]);'
          'console.log(db.prepare("SELECT COUNT(*) AS n FROM mail").get().n)',
      '${dir.path}/q.db',
    ]);
    return int.parse('${r.stdout}'.trim());
  }

  test(
    'no name, role, group or text reaches it, and lengths are equal',
    () async {
      final a = await person('Annabelle Quill'),
          b = await person('Bartholomew');
      final c = await person('Clementine');
      const otter = (
        localId: 'saved-mix-01234~5',
        name: 'Cosmic Otter',
        face: 'mix-01234~5',
      );
      b.store.addFriend(await a.link(), as: otter);
      await until(() => a.chat(b) != null, 'request');
      expect(a.chat(b)!.name, otter.name);
      a.store.accept(a.chat(b)!);
      await until(() => b.chat(a)!.name != newFriend, 'accepted');

      await a.store.createGroup('Secret garden party', []);
      Chat of(Person p) =>
          p.store.visibleChats.firstWhere((c) => c.group != null);
      for (final p in [b, c]) {
        await p.store.joinGroup(
          Invite.parse((await a.store.groupLink(of(a), review: false))!)!,
        );
      }
      await until(
        () => [a, b, c].every((p) => of(p).group!.people.length == 3),
        'all are in',
      );
      final onA = a.chat(b)!,
          member = {for (final m in of(a).group!.others) m.name: m};
      a.store
        ..send(onA, MsgKind.text, 'see you at the lighthouse')
        ..setNick(onA, 'Grumpy lobster')
        ..typing(onA)
        ..open(onA)
        ..send(of(a), MsgKind.text, 'bring your umbrellas')
        ..transferOwnership(of(a), member['Clementine']!);
      await until(() => of(c).group!.isOwner, 'an admin');
      await until(
        () => [b, c].every(
          (p) =>
              of(p).last?.body == 'bring your umbrellas' ||
              of(p).messages.any((m) => m.body == 'bring your umbrellas'),
        ),
        'the group text',
      );
      await until(() => b.chat(a)!.myNick == 'Grumpy lobster', 'the nickname');
      // Nothing of the group is on its way any more, so what comes after this
      // is only the voice.
      await until(
        () => [a, b, c].every((p) {
          return of(p).group!.outbox.isEmpty &&
              of(p).group!.others.every((m) {
                final box = p.line.boxes.pair(of(p).id, m.id);
                if (box == null || box.people.isEmpty) return false;
                final talk = p.line.ratchets.of(box, box.people.keys.single),
                    r = talk.now;
                return r != null && !r.owes && talk.inDoubt.isEmpty;
              });
        }),
        'the group is quiet',
      );
      await Future<void>.delayed(const Duration(milliseconds: 700));
      final sizes = {...Wire.sizes};
      // A list with a first answer, which has a check, takes the second length.
      expect({4096, 8192, 16384}.containsAll(sizes), isTrue, reason: '$sizes');

      // A voice, long or short, is pieces of one length.
      Wire.sizes.clear();
      a.store.files = Files(Directory('${dir.path}/a'), a.account);
      b.store.files = Files(Directory('${dir.path}/b'), b.account);
      for (final n in [900, partSize + 1]) {
        final sound = [for (var i = 0; i < n; i++) i % 251];
        await a.store.sendVoice(onA, sound, const Duration(seconds: 3), [1, 9]);
        final id = onA.last!.id;
        await until(() => b.chat(a)!.last!.id == id, 'voice of $n');
      }
      expect(Wire.sizes.toSet(), {4096, 45056});

      final secrets = [
        'Annabelle Quill',
        'Bartholomew',
        'Clementine',
        otter.name,
        otter.face,
        'Secret garden party',
        'see you at the lighthouse',
        'bring your umbrellas',
        'Grumpy lobster',
        for (final p in [a, b, c]) of(p).id,
        for (final b in a.line.boxes.pairs(of(a).id)) base64Encode(b.secret!),
      ];
      // The search itself finds what is there.
      expect(given(), contains(b.boxes.first.id));
      neverSaid(given(), secrets);
      neverSaid(onDisk(), secrets);
      expect(given(), isNot(matches(RegExp('"(r|role|admin|member)" ?:'))));

      // Mail carries no sender: only where to, the key, a name and a mark.
      for (final p in [a, b, c]) {
        final own = {for (final box in p.boxes) box.id};
        expect(own.length, greaterThan(p == c ? 0 : 1));
        for (final h in p.wire.unsigned) {
          h.forEach((name, values) {
            if (name.startsWith('x-')) {
              expect(
                name,
                isIn([
                  'x-nudge-to',
                  'x-nudge-door',
                  'x-nudge-mid',
                  'x-nudge-live',
                  'x-nudge-version',
                ]),
              );
            }
            expect(own.any((id) => '$values'.contains(id)), isFalse);
          });
        }
        // And no connection speaks of two mailboxes of one phone.
        for (final (id, text) in p.wire.signed) {
          expect(own.where((o) => o != id && text.contains(o)), isEmpty);
        }
      }
    },
  );

  test('the search finds a name however it is wrapped up', () {
    const name = 'Annabelle Quill';
    for (var before = 0; before < 6; before++) {
      final plain = utf8.encode('${'x' * before}$name, and more');
      for (final text in [
        latin1.decode(plain),
        base64Encode(plain),
        [for (final b in plain) b.toRadixString(16).padLeft(2, '0')].join(),
      ]) {
        expect(waysToSay(name).any(text.contains), isTrue, reason: text);
      }
    }
  });

  test('mail is gone from the server once the phone has it', () async {
    final a = await person('Annabelle Quill'), b = await person('Bartholomew');
    b.store.addFriend(await a.link());
    await until(() => a.chat(b) != null, 'request');
    a.store.accept(a.chat(b)!);
    await until(() => b.chat(a)!.name != newFriend, 'accepted');
    await until(() => b.line.isSettled(b.boxes.first.id), 'settled');
    await b.wire.cut();
    await until(() => !b.store.online, 'away');
    a.store.send(a.chat(b)!, MsgKind.text, 'waits for you');
    await until(() => a.chat(b)!.last!.sent, 'sent');
    expect(await waiting(), greaterThan(0));
    b.wire.down = false;
    await b.restart();
    await until(() => b.chat(a)!.last?.body == 'waits for you', 'arrived');
    for (var i = 0; await waiting() > 0; i++) {
      expect(i, lessThan(30), reason: 'still there');
      await Future.delayed(const Duration(milliseconds: 100));
    }
  });
}
