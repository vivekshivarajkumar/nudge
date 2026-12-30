// One phone with several identities, on a real server, port 5313.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/chat_server.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/protocol.dart' show newId;
import 'package:nudge/core/store.dart';
import 'package:nudge/core/xmpp.dart';

import 'people.dart';

SeenAs called(String name) =>
    (localId: newId(), name: name, face: 'orb-mint~7');

extension on Person {
  List<Chat> get groups => store.friends.where((c) => c.group != null).toList();
  Chat groupOf(SeenAs me) =>
      groups.singleWhere((c) => store.seenAs(c)?.localId == me.localId);
}

void main() {
  late Process server;
  late Directory dir;
  final people = <Person>[];

  setUp(() async {
    Person.port = int.parse(Platform.environment['TEST_PORT'] ?? '5313');
    Store.agreeWithin = Duration.zero;
    XmppTransport.grace = const Duration(milliseconds: 600);
    dir = Directory.systemTemp.createTempSync('nudge-own');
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

  /// The app starts again and only then finds the server, as after an update.
  Future<void> reopen(Person p) async {
    p.store.connect(ChatServer.main!);
    p.wire.down = false;
    await until(() => p.store.online, 'online again');
  }

  bool has(Chat c, String text) => c.messages.any((m) => m.body == text);

  /// [guest] joins the group of [host] as each of [who], with a link of its own.
  Future<void> join(Person host, Person guest, List<SeenAs> who) async {
    for (final me in who) {
      final link = (await host.store.privateGroupLink(host.groups.single))!;
      expect(
        await guest.store.joinGroup(Invite.parse(link)!, 'Team', me),
        isNotNull,
      );
      await until(
        () => guest.groupOf(me).group!.isIn,
        '${me.name} is in the group',
      );
    }
    await until(
      () => [
        host.groups.single,
        for (final me in who) guest.groupOf(me),
      ].every((c) => c.group!.people.length == who.length + 1),
      'everybody sees everybody',
    );
  }

  test('identities on one phone hear each other in a group', () async {
    final host = await person('Asha'), guest = await person('Ravi');
    final fox = called('Sunny Fox'),
        owl = called('Calm Owl'),
        bee = called('Busy Bee');
    await host.store.createGroup('Team');
    await join(host, guest, [fox, owl, bee]);

    for (final me in [fox, owl, bee]) {
      final from = guest.groupOf(me), text = 'from ${me.name}';
      guest.store.send(from, MsgKind.text, text);
      await until(
        () => [
          host.groups.single,
          for (final other in [fox, owl, bee]) guest.groupOf(other),
        ].every((c) => has(c, text)),
        '$text is everywhere',
      );
      await until(() => from.messages.last.sent, '$text is marked sent');
      for (final other in [fox, owl, bee]) {
        final m = guest
            .groupOf(other)
            .messages
            .singleWhere((m) => m.body == text);
        expect(m.mine, other == me);
        if (other != me) {
          expect(guest.groupOf(other).group!.members[m.from]!.name, me.name);
        }
      }
    }

    // And back, on every one of them.
    host.store.send(host.groups.single, MsgKind.text, 'hello all');
    await until(
      () => guest.groups.every((c) => has(c, 'hello all')),
      'the host reaches all three',
    );
  });

  test('a group that was stuck before the update goes on by itself', () async {
    final host = await person('Asha'), guest = await person('Ravi');
    final fox = called('Sunny Fox'), owl = called('Calm Owl');
    await host.store.createGroup('Team');
    await join(host, guest, [fox, owl]);
    await until(
      () => guest.line.paired(
        guest.groupOf(fox).id,
        guest.groupOf(owl).group!.me,
      ),
      'they found each other',
    );

    // As versions up to 5.0.6 left it: each has a mailbox for the other, and
    // refused to put the other one into it.
    await guest.wire.cut();
    await until(() => !guest.store.online, 'offline');
    for (final (me, other) in [(fox, owl), (owl, fox)]) {
      final box = guest.line.boxes.pair(
        guest.groupOf(me).id,
        guest.groupOf(other).group!.me,
      )!;
      for (final peer in box.people.keys.toList()) {
        await guest.line.ratchets.forget(box, peer);
      }
      box
        ..people.clear()
        ..remoteEpoch = 0;
      await guest.line.boxes.save(box);
    }
    guest.store.send(guest.groupOf(fox), MsgKind.text, 'still waiting');
    await Future.delayed(const Duration(milliseconds: 300));
    expect(has(guest.groupOf(owl), 'still waiting'), isFalse);

    await reopen(guest);
    await until(
      () => has(guest.groupOf(owl), 'still waiting'),
      'what waited arrives',
    );
    await until(() => guest.groupOf(fox).messages.last.sent, 'and is sent');
  });

  test('files, unread and the bell between identities of one phone', () async {
    final host = await person('Asha'), guest = await person('Ravi');
    final fox = called('Sunny Fox'), owl = called('Calm Owl');
    for (final p in [host, guest]) {
      p.store.files = Files(Directory('${dir.path}/${p.hashCode}'), p.account);
    }
    await host.store.createGroup('Team');
    await join(host, guest, [fox, owl]);
    final from = guest.groupOf(fox), to = guest.groupOf(owl);
    final bytes = Uint8List(partSize + 5)..last = 123;
    final rang = guest.store.bellRings.value;
    expect(await guest.store.sendDocument(from, 'a.bin', bytes), isTrue);
    await until(
      () => [
        to,
        host.groups.single,
      ].every((c) => c.last?.kind == MsgKind.document),
      'the file is everywhere',
    );
    expect(to.unread, 1);
    expect(guest.store.bellRings.value, rang, reason: 'you wrote it yourself');

    // Gone from one chat, it is still there for the other.
    guest.store.deleteMessage(from, from.last!);
    await Future.delayed(const Duration(milliseconds: 100));
    final m = to.last!, ref = DocumentRef.parse(m.body)!;
    expect(
      ref.matches((await guest.store.files!.read(m.id, ref.parts))!),
      isTrue,
    );

    host.store.send(host.groups.single, MsgKind.text, 'ring');
    await until(() => guest.groups.every((c) => has(c, 'ring')), 'ring');
    expect(guest.store.bellRings.value, rang + 2);
  });

  group('deleting an identity', () {
    /// [guest] is a friend of [host] as [me].
    Future<Chat> befriend(Person host, Person guest, SeenAs? me) async {
      final before = {for (final c in host.store.friends) c.id};
      final chat = guest.store.addFriend(
        (await host.store.newInvite())!,
        as: me,
      )!;
      Chat? theirs() =>
          host.store.friends.where((c) => !before.contains(c.id)).firstOrNull;
      await until(() => theirs() != null, 'request');
      host.store.accept(theirs()!);
      await until(() => chat.name != newFriend, 'accepted');
      return chat;
    }

    List<String> named(Person p) =>
        [for (final me in p.store.identityChats.keys) me.name]..sort();

    test('takes its chats, groups, invites and blocked people', () async {
      final host = await person('Asha'),
          guest = await person('Ravi'),
          third = await person('Meena');
      final fox = called('Sunny Fox'), owl = called('Calm Owl');
      final asFox = await befriend(host, guest, fox),
          asOwl = await befriend(host, guest, owl),
          plain = await befriend(host, guest, null),
          blocked = await befriend(third, guest, fox);
      await host.store.createGroup('Team');
      await join(host, guest, [fox, owl]);
      final foxInGroup = guest.groupOf(fox).group!.me;
      final foxGroup = guest.groupOf(fox).id;
      final knownAs = guest.line.boxes.of(asFox.id)!.id;
      expect(await guest.store.newInvite(as: fox), isNotNull);
      guest.store.block(blocked);
      expect(guest.store.blockedPeople, hasLength(1));
      expect(named(guest), ['Calm Owl', 'Ravi', 'Sunny Fox']);

      // The profile cannot go.
      final profile = guest.store.displayedIdentity(plain)!.person;
      expect(await guest.store.deleteIdentity(profile), isFalse);

      expect(await guest.store.deleteIdentity(fox), isTrue);
      expect(named(guest), ['Calm Owl', 'Ravi']);
      expect(guest.store.friends, isNot(contains(asFox)));
      expect(guest.store.friends, containsAll([asOwl, plain]));
      expect(guest.store.blockedPeople, isEmpty);
      await until(
        () => host.groups.single.group!.members[foxInGroup]?.isIn == false,
        'the group knows that Fox left',
      );
      await until(
        () =>
            guest.store.friends.every((c) => c.id != foxGroup) &&
            guest.boxes.every(
              (b) => b.as?.localId != fox.localId && b.group != foxGroup,
            ),
        'no mailbox is left',
      );

      // Nobody reaches Fox any more, and it is no new request either.
      final theirs = host.store.friends.singleWhere((c) => c.id == knownAs);
      host.store.send(theirs, MsgKind.text, 'Fox?');
      host.store.send(host.groups.single, MsgKind.text, 'the rest');
      await until(() => has(guest.groupOf(owl), 'the rest'), 'Owl is there');
      await Future.delayed(const Duration(milliseconds: 500));
      expect(guest.store.friends.where((c) => has(c, 'Fox?')), isEmpty);
      expect(guest.store.friends.where((c) => c.request), isEmpty);
      expect(theirs.messages.last.sent, isFalse);

      // The others go on.
      guest.store.send(asOwl, MsgKind.text, 'Owl here');
      guest.store.send(plain, MsgKind.text, 'Ravi here');
      await until(
        () =>
            host.store.friends.any((c) => has(c, 'Owl here')) &&
            host.store.friends.any((c) => has(c, 'Ravi here')),
        'the other two still write',
      );
      await guest.restart();
      expect(named(guest), ['Calm Owl', 'Ravi']);
    });

    test('works offline, and is finished with the next connection', () async {
      final host = await person('Asha'), guest = await person('Ravi');
      final fox = called('Sunny Fox');
      await befriend(host, guest, fox);
      await host.store.createGroup('Team');
      await join(host, guest, [fox]);
      final me = guest.groupOf(fox).group!.me;
      await until(() => guest.line.isSettled(me), 'settled');
      await guest.wire.cut();
      await until(() => !guest.store.online, 'offline');

      guest.store.send(guest.groupOf(fox), MsgKind.text, 'never sent');
      expect(await guest.store.deleteIdentity(fox), isTrue);
      expect(named(guest), isEmpty);
      expect(guest.store.visibleChats, isEmpty);

      await reopen(guest);
      await until(
        () => host.groups.single.group!.members[me]?.isIn == false,
        'the goodbye arrives',
      );
      await until(
        () => guest.boxes.isEmpty && guest.store.friends.isEmpty,
        'nothing is left',
      );
      expect(has(host.groups.single, 'never sent'), isFalse);
    });

    test('leaves hidden chats alone until hidden mode is open', () async {
      final host = await person('Asha'), guest = await person('Ravi');
      final fox = called('Sunny Fox');
      final seen = await befriend(host, guest, fox),
          secret = await befriend(host, guest, fox);
      await guest.store.setPattern([0, 1, 2, 5]);
      guest.store.setHidden(secret, true);
      await guest.store.settled();
      await guest.store.lock();

      expect(await guest.store.deleteIdentity(fox), isTrue);
      expect(named(guest), isEmpty);
      expect(guest.line.reaches(seen.id), isFalse);
      expect(guest.line.reaches(secret.id), isTrue);

      expect(await guest.store.unlock([0, 1, 2, 5]), isTrue);
      expect(named(guest), ['Sunny Fox']);
      expect(guest.store.friends.single.id, secret.id);
      expect(await guest.store.deleteIdentity(fox), isTrue);
      expect(guest.store.friends, isEmpty);
      await until(() => guest.boxes.isEmpty, 'nothing is left');
    });
  });
}
