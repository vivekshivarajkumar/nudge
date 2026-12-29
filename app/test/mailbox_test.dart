// Every friend has another mailbox of this phone. Real server, port 5296.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/mailbox.dart';
import 'package:nudge/core/ratchet.dart';
import 'package:nudge/core/xmpp.dart';

import 'people.dart';

void main() {
  late Process server;
  late Directory dir;
  final people = <Person>[];

  setUp(() async {
    Person.port = 5296;
    XmppTransport.grace = const Duration(milliseconds: 600);
    dir = Directory.systemTemp.createTempSync('nudge-alias');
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
    people.add(p);
    await p.start(name);
    return p;
  }

  Future<void> befriend(Person a, Person b, Invite invite) async {
    b.store.addFriend(invite);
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

  test('two friends find nothing in common, and it all works', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await befriend(a, b, await a.link());
    await befriend(a, c, await a.link());
    expect(b.chat(a)!.id, isNot(c.chat(a)!.id));
    for (final (me, other) in [(a, b), (b, a), (a, c), (c, a), (a, b)]) {
      await talk(me, other, 'from ${me.store.profile.name}');
    }
    for (final (me, other) in [(a, b), (b, a), (a, c), (c, a)]) {
      await until(() => me.line.settled(me.chat(other)!.id), 'ratchet');
    }
    // Both check the IDs they know each other by.
    final code = b.store.mine(b.chat(a)!).contactCode(b.chat(a)!.id);
    // Scanned before the long half came: nothing is certain, and nothing wrong.
    expect(await a.store.verifyContact(a.chat(b)!, code), Seen.waiting);
    expect(a.chat(b)!.verified, isFalse);
    b.store.showsCode(b.chat(a)!);
    await until(() => a.chat(b)!.proof != null, 'the long half');
    await until(() => b.chat(a)!.toldProof, 'and it is known to be there');
    await a.restart();
    expect(await a.store.verifyContact(a.chat(b)!, code), Seen.right);
    expect(a.chat(b)!.verified, isTrue);
    final wrong = c.store.mine(c.chat(a)!).contactCode(c.chat(a)!.id);
    expect(await a.store.verifyContact(a.chat(b)!, wrong), Seen.wrong);
  });

  test('the server is never told which mailboxes are one phone', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await befriend(a, b, await a.link());
    await befriend(a, c, await a.link());
    await a.link();
    await talk(a, b, 'one');
    await talk(c, a, 'two');
    expect(a.boxes, hasLength(3));
    final everything = <String, Set<String>>{};
    for (final p in people) {
      final ids = [for (final box in p.boxes) box.id];
      for (final (id, said) in p.wire.signed) {
        // A connection names its own mailbox, and nothing else is on it.
        expect(ids, contains(id));
        for (final other in [...ids, p.account.id]) {
          if (other == id) continue;
          expect(said, isNot(contains(other)));
          final hidden = base64Encode(ascii.encode(other));
          expect(said, isNot(contains(hidden)));
        }
        expect(said, isNot(startsWith('<message')), reason: 'signed mail');
        // Neither do two of them share a key, or anything else that is long.
        final words = everything[id] ??= {};
        words.addAll([
          for (final w in RegExp('[0-9A-Za-z+/=]{40,}').allMatches(said)) w[0]!,
        ]);
      }
      for (final h in p.wire.unsigned) {
        // Mail says who it is for, and nothing of whom it is from.
        expect(ids, isNot(contains(h.value('x-nudge-to'))));
        h.forEach((name, values) {
          for (final id in [...ids, p.account.id]) {
            expect('$values', isNot(contains(id)), reason: name);
          }
          expect([
            'x-nudge-to',
            'x-nudge-door',
            'x-nudge-mid',
            'x-nudge-live',
            'x-nudge-version',
          ], name.startsWith('x-') ? contains(name) : anything);
          expect(name, isNot('user-agent'));
        });
      }
    }
    final all = everything.values.toList();
    for (var i = 0; i < all.length; i++) {
      for (var j = 0; j < i; j++) {
        expect(all[i].intersection(all[j]), isEmpty);
      }
    }
  });

  test('a server that swaps the key behind a link gets nobody', () async {
    final a = await person('Asha'), b = await person('Ravi');
    b.wire.swap = Ratchet.invitation(b.account).public;
    b.store.addFriend(await a.link());
    await until(
      () => b.store.friends.single.last?.kind == MsgKind.event,
      'Ravi is told',
    );
    expect(b.store.friends.single.last!.body, contains('no longer works'));
    expect(a.store.friends, isEmpty);
    expect(
      b.wire.unsigned.every((h) => h.value('x-nudge-mid') == null),
      isTrue,
    );
  });

  test('it survives restarts on both sides', () async {
    final a = await person('Asha'), b = await person('Ravi');
    final invite = await a.link();
    await a.restart(); // shared, and only then opened
    b.store.addFriend(invite);
    await b.restart();
    await until(() => a.chat(b) != null, 'request');
    await a.restart();
    a.store.accept(a.chat(b)!);
    await until(() => b.chat(a)!.name != newFriend, 'accepted');
    await talk(a, b, 'one');
    await b.restart();
    await talk(b, a, 'two');
    await a.restart();
    await talk(b, a, 'three');
    await talk(a, b, 'four');
    expect(a.store.friends, hasLength(1));
    expect(b.store.friends, hasLength(1));
  });

  test('a link works once', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), late = await person('Eve');
    final invite = await a.link();
    b.store.addFriend(invite);
    await until(() => a.chat(b) != null, 'request');
    late.store.addFriend(invite);
    await Future.delayed(const Duration(milliseconds: 800));
    expect(a.store.friends, hasLength(1));
    a.store.accept(a.chat(b)!);
    await until(() => b.chat(a)!.name != newFriend, 'accepted');
    late.store.send(late.store.friends.single, MsgKind.text, 'hello?');
    await until(
      () => late.store.friends.single.messages.any(
        (m) => m.body.contains('no longer works'),
      ),
      'Eve is told',
    );
    expect(a.store.friends, hasLength(1));
    await talk(b, a, 'still fine');
    // Eve writing did not move Ravi to anything else.
    await talk(a, b, 'and back');
  });

  test('a stranger hears nothing until you say yes', () async {
    final a = await person('Asha'), b = await person('Ravi');
    b.store.addFriend(await a.link());
    await until(() => a.chat(b)?.request == true, 'request');
    await Future.delayed(const Duration(milliseconds: 500));
    expect(a.wire.unsigned, isEmpty);
    expect(b.chat(a)!.name, newFriend);
    // Saying no takes the mailbox away with everything in it.
    a.store.deleteChat(a.chat(b)!);
    await until(() => a.boxes.isEmpty, 'the mailbox is gone');
    b.store.send(b.store.friends.single, MsgKind.text, 'hello?');
    await Future.delayed(const Duration(milliseconds: 500));
    expect(a.store.friends, isEmpty);
    expect(a.wire.unsigned, isEmpty);
  });

  test('blocking one closes one door, and nobody else notices', () async {
    final a = await person('Asha');
    final bad = await person('Eve'), b = await person('Ravi');
    await befriend(a, bad, await a.link());
    await befriend(a, b, await a.link());
    await talk(bad, a, 'before');
    await talk(b, a, 'before');
    final evil = a.chat(bad)!, theirs = bad.chat(a)!;
    a.store.block(evil);
    await Future.delayed(const Duration(milliseconds: 400));
    bad.store.send(theirs, MsgKind.text, 'hello?');
    await talk(b, a, 'after');
    await talk(a, b, 'and back');
    expect(theirs.last!.sent, isFalse, reason: 'nothing takes it');
    expect(a.chat(bad), isNull);
    // Once they are no longer blocked it arrives, as a stranger's would.
    a.store.unblock(evil.id);
    await until(() => a.chat(bad)?.request == true, 'asks again');
  });

  test('the code on the screen stays until somebody used it', () async {
    final a = await person('Asha'), b = await person('Ravi');
    final one = (await a.store.newInvite(toShow: true))!;
    expect((await a.store.newInvite(toShow: true))!.link, one.link);
    await a.restart();
    expect((await a.store.newInvite(toShow: true))!.code, one.code);
    expect(a.store.waits(one), isTrue);
    await befriend(a, b, one);
    expect(a.store.waits(one), isFalse);
    expect((await a.store.newInvite(toShow: true))!.code, isNot(one.code));
  });

  test('no link without a connection', () async {
    XmppTransport.patience = const Duration(seconds: 1);
    addTearDown(() => XmppTransport.patience = const Duration(seconds: 10));
    final a = await person('Asha');
    await a.wire.cut();
    // Afterwards there is no mailbox left that could be offline.
    final making = a.store.newInvite();
    await until(() => !a.store.online, 'offline');
    expect(await making, isNull);
    expect(a.boxes.where((b) => !b.over), isEmpty);
  });

  test('many friends sign in at the same time', () async {
    final a = await person('Asha');
    for (var i = 0; i < 60; i++) {
      await a.line.boxes.make(peer: Person().account.id);
    }
    await a.restart();
    for (var i = 0; i < 150; i++) {
      if (a.boxes.every((x) => x.told != null)) break;
      await Future.delayed(const Duration(milliseconds: 100));
    }
    expect(a.store.online, isTrue);
    expect(a.boxes.where((x) => x.told == null), isEmpty);
  });

  test('old invites are given up when there are many', () async {
    final a = await person('Asha'), b = await person('Ravi');
    final first = await a.link();
    for (var i = 0; i < Mailboxes.mostUnused; i++) {
      await a.store.newInvite();
    }
    await until(() => a.boxes.length == Mailboxes.mostUnused, 'given up');
    b.store.addFriend(first);
    await until(
      () => b.store.friends.single.last!.body.contains('no longer works'),
      'told',
    );
  });
}
