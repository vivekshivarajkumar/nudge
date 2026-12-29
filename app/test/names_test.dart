// Another name and picture for one friend or one group. Whoever got one must
// never hear the name or the picture in Profile. Real server, port 5307.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/transport.dart' show groupInviteOf;
import 'package:nudge/core/xmpp.dart';
import 'package:nudge/faces/face.dart';
import 'package:nudge/text/fun_names.dart';

import 'people.dart';

const otter = (
  localId: 'saved-heart-love~4',
  name: 'Disco Otter',
  face: 'heart-love~4',
);
const yeti = (
  localId: 'saved-orb-mint~7',
  name: 'Sleepy Yeti',
  face: 'orb-mint~7',
);

void main() {
  group('over the network', () {
    late Process server;
    late Directory dir;
    final people = <Person>[];

    /// What each phone said to whom, before it was locked.
    final said = <Person, Map<String, List<String>>>{};

    setUp(() async {
      Person.port = 5307;
      Store.agreeWithin = Duration.zero;
      XmppTransport.grace = const Duration(milliseconds: 600);
      dir = Directory.systemTemp.createTempSync('nudge-names');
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
      said.clear();
      server.kill();
      await server.exitCode;
      dir.deleteSync(recursive: true);
    });

    void listen(Person p) => p.line.said = (peer, plain) => said
        .putIfAbsent(p, () => {})
        .putIfAbsent(peer, () => [])
        .add(utf8.decode(plain, allowMalformed: true));

    Future<Person> person(String name) async {
      final p = Person();
      people.add(p);
      await p.start(name);
      p.store.saveProfile((p) => p.face = 'orb-sunset~2');
      listen(p);
      return p;
    }

    Future<void> talk(Person from, Person to, String text) async {
      from.store.send(from.chat(to)!, MsgKind.text, text);
      await until(
        () => to.chat(from)!.messages.any((m) => m.body == text),
        text,
      );
    }

    /// Neither the name nor the picture in Profile was ever said to [peer].
    void nothingOf(Person p, String peer, {required String name}) {
      final words = said[p]![peer]!;
      expect(words, isNotEmpty);
      for (final w in words) {
        expect(w, isNot(contains(name)));
        expect(w, isNot(contains('orb-sunset')));
        expect(w, isNot(contains('orb-blue')));
      }
    }

    test(
      'creating a group never silently crosses identities without a selection',
      () async {
        final a = await person('Vivian'), b = await person('Ravi');
        b.store.addFriend((await a.store.newInvite())!);
        await until(() => a.chat(b) != null, 'request');
        final friend = a.chat(b)!;
        a.store.accept(friend);
        await until(() => b.chat(a)!.name == 'Vivian', 'accepted');
        final group = (await a.store.createGroup('Private trip', [
          friend,
        ], as: otter))!;
        expect(await a.store.inviteToGroup(group, friend), isFalse);
        expect(
          friend.messages.where((m) => m.kind == MsgKind.invited),
          isEmpty,
        );
        expect(a.boxes.where((box) => box.link), isEmpty);
        final link = (await a.store.groupLink(group))!;
        final joined = (await b.store.joinGroup(
          Invite.parse(link)!,
          null,
          yeti,
        ))!;
        await until(() => group.group!.requests.isNotEmpty, 'separate request');
        await a.store.reviewRequest(
          group,
          group.group!.requests.values.single,
          allow: true,
        );
        await until(() => joined.group!.isIn, 'group admission');
        expect(joined.group!.owner!.name, otter.name);
        expect(joined.group!.owner!.face, otter.face);
        expect(b.chat(a)!.name, 'Vivian');
        expect(
          b.chat(a)!.messages.where((m) => m.kind == MsgKind.invited),
          isEmpty,
        );
        for (final w in said[a]![friend.id]!) {
          expect(w, isNot(contains('Private trip')));
          expect(w, isNot(contains(otter.name)));
          expect(w, isNot(contains(link)));
        }
        a.store.send(group, MsgKind.text, 'Private hello');
        await until(
          () => joined.messages.any((m) => m.body == 'Private hello'),
          'group message on a separate endpoint',
        );
        nothingOf(
          a,
          b.line.boxes.pair(joined.id, group.group!.me)!.id,
          name: 'Vivian',
        );
      },
    );

    test(
      'direct corrections reach the other phone with the original intact',
      () async {
        final a = await person('Asha'), b = await person('Ravi');
        b.store.addFriend((await a.store.newInvite())!);
        await until(() => a.chat(b) != null, 'request');
        a.store.accept(a.chat(b)!);
        await until(() => b.chat(a)!.name == 'Asha', 'accepted');
        await talk(a, b, 'Monday');
        final m = a.chat(b)!.last!;
        await until(() => m.sent, 'stored');
        final text = 'Tuesday ' * 100;
        expect(await a.store.editText(a.chat(b)!, m, text), isTrue);
        await until(() => m.edits.single.pending.isEmpty, 'acknowledged');
        final other = b.chat(a)!.message(m.id)!;
        expect(other.original, 'Monday');
        expect(other.body, text.trim());
        expect(other.edits.length, 1);
      },
    );

    test(
      'a saved name follows its chats and group, never a lookalike',
      () async {
        final a = await person('My profile'),
            b = await person('Rahul'),
            c = await person('Riya');
        const vk = (
          localId: 'private-reference-1',
          name: 'VK',
          face: 'orb-mint~7',
        );
        const twin = (
          localId: 'private-reference-2',
          name: 'VK',
          face: 'orb-mint~7',
        );
        for (final (p, chosen) in [(b, vk), (c, twin)]) {
          p.store.addFriend((await a.store.newInvite(as: chosen))!);
          await until(() => a.chat(p) != null, 'request');
          a.store.accept(a.chat(p)!);
          await until(() => p.chat(a)?.name == 'VK', 'accepted');
        }
        final direct = a.chat(b)!, other = a.chat(c)!;
        final group = (await a.store.createGroup('Team', [], as: vk))!;
        final me = group.group!.me;
        expect(a.store.identityChats.keys, unorderedEquals([vk, twin]));
        expect(await a.store.inviteToGroup(group, other), isFalse);
        expect(await a.store.inviteToGroup(group, direct), isTrue);
        await until(() => b.chat(a)?.last?.kind == MsgKind.invited, 'invite');
        final (link, title) = groupInviteOf(b.chat(a)!.last!.body)!;
        final joined = (await b.store.joinGroup(link, title))!;
        await until(() => joined.group!.isIn, 'joined');
        final route = a.line.boxes.pair(group.id, joined.group!.me)!.id;
        expect(route, isNot(link.id));
        expect(route, isNot(a.line.boxes.of(direct.id)!.id));
        expect(joined.group!.owner!.name, 'VK');
        expect(await a.store.renameIdentity(vk, 'Vivek'), isTrue);
        await until(
          () =>
              b.chat(a)!.name == 'Vivek' &&
              joined.group!.owner!.name == 'Vivek' &&
              group.namePending.isEmpty &&
              direct.namePending.isEmpty,
          'both name changes confirmed',
        );
        expect(c.chat(a)!.name, 'VK');
        expect(other.messages.where((m) => m.kind == MsgKind.invited), isEmpty);
        expect(group.group!.me, me);
        expect(a.line.boxes.pair(group.id, joined.group!.me)!.id, route);
        expect(
          a.store.groupInviteChoice(direct, group: group)!.differentIdentities,
          isFalse,
        );
        expect(
          a.store.groupInviteChoice(other, group: group)!.differentIdentities,
          isTrue,
        );
        expect(await a.store.renameIdentity(vk, 'Stale'), isFalse);
        b.store.saveProfile((p) => p.name = 'Rahul Kumar');
        await until(
          () =>
              group.group!.members[joined.group!.me]?.name == 'Rahul Kumar' &&
              direct.name == 'Rahul Kumar',
          'profile follows direct and group',
        );
        for (final data in said[a]!.values.expand((s) => s)) {
          expect(data, isNot(contains(vk.localId)));
          expect(data, isNot(contains(twin.localId)));
        }
        await a.restart();
        expect(a.store.seenAs(direct)!.name, 'Vivek');
        expect(a.store.seenAs(group)!.localId, vk.localId);
        expect(a.store.seenAs(other), twin);
      },
    );

    test('one friend, two mailboxes and independent one-use links', () async {
      final a = await person('Vivian'), b = await person('Ravi');
      const pancake = (
        localId: 'saved-orb-mint~7',
        name: 'Quiet Pancake',
        face: 'orb-mint~7',
      );
      const lemon = (
        localId: 'saved-heart-love~4',
        name: 'Doodly Lemon',
        face: 'heart-love~4',
      );
      const owner = (
        localId: 'saved-orb-blue~5',
        name: 'Blue Star',
        face: 'orb-blue~5',
      );
      final first = b.store.addFriend(
        (await a.store.newInvite(as: otter))!,
        as: pancake,
      )!;
      final second = b.store.addFriend(
        (await a.store.newInvite(as: yeti))!,
        as: lemon,
      )!;
      await until(
        () => a.store.friends.where((c) => c.request).length == 2,
        'both requests',
      );
      final one = a.store.friends.singleWhere(
        (c) => a.store.seenAs(c) == otter,
      );
      final two = a.store.friends.singleWhere((c) => a.store.seenAs(c) == yeti);
      a.store
        ..accept(one)
        ..accept(two);
      await until(
        () => first.name == otter.name && second.name == yeti.name,
        'accepted both',
      );
      final group = (await a.store.createGroup('Trip', [], as: owner))!;
      final choice = a.store.groupInviteChoice(one, group: group)!;
      expect(choice.sender, otter);
      expect(choice.member, owner);
      expect(
        await a.store.inviteToGroup(group, two, expected: choice),
        isFalse,
      );
      expect(await a.store.inviteToGroup(group, one), isFalse);
      final other = a.store.groupInviteChoice(two, group: group)!;
      expect(await a.store.inviteToGroup(group, one, expected: choice), isTrue);
      expect(await a.store.inviteToGroup(group, two, expected: other), isTrue);
      await until(
        () =>
            first.last?.kind == MsgKind.invited &&
            second.last?.kind == MsgKind.invited,
        'both one-use invitations',
      );
      final (link, _) = groupInviteOf(first.last!.body)!;
      final (spare, _) = groupInviteOf(second.last!.body)!;
      expect(spare.id, isNot(link.id));
      expect(a.boxes.where((b) => b.link && b.once).length, 2);
      expect(Invite.parse(first.last!.body.split('|').first)!.id, link.id);
      final joined = (await b.store.joinGroup(link, null, pancake))!;
      await until(() => joined.group!.isIn, 'private link accepted');
      expect(joined.group!.owner!.name, owner.name);
      expect(first.name, otter.name);
      expect(second.name, yeti.name);
      for (final data in said[a]![one.id]!) {
        expect(data, isNot(contains(spare.code)));
        expect(data, isNot(contains(owner.name)));
        expect(data, isNot(contains(yeti.name)));
      }
      for (final data in said[a]![two.id]!) {
        expect(data, isNot(contains(link.code)));
        expect(data, isNot(contains(owner.name)));
        expect(data, isNot(contains(otter.name)));
      }
    });

    test('two friends who compare notes know two people', () async {
      final a = await person('Vivian');
      final b = await person('Ravi'), c = await person('Meena');
      b.store.addFriend((await a.store.newInvite(as: otter))!);
      c.store.addFriend((await a.store.newInvite())!);
      await until(() => a.chat(b) != null && a.chat(c) != null, 'requests');
      a.store
        ..accept(a.chat(b)!)
        ..accept(a.chat(c)!);
      await until(() => b.chat(a)!.name == otter.name, 'the other name');
      await until(() => b.chat(a)!.face == otter.face, 'the other picture');
      await until(() => c.chat(a)!.name == 'Vivian', 'the real name');
      expect(a.store.seenAs(a.chat(b)!), otter);
      expect(a.store.seenAs(a.chat(c)!), isNull);

      await talk(a, b, 'hi');
      a.store
        ..react(a.chat(b)!, a.chat(b)!.last!, '❤️')
        ..setNick(a.chat(b)!, 'Rav')
        ..typing(a.chat(b)!);
      // Another name and picture in Profile are news for the others only.
      a.store.saveProfile(
        (p) => p
          ..name = 'Vivian Two'
          ..face = 'orb-blue~5',
      );
      await until(() => c.chat(a)!.face == 'orb-blue~5', 'the new picture');
      await a.restart();
      listen(a);
      await talk(b, a, 'who is this?');
      await talk(a, b, 'guess');
      await Future.delayed(const Duration(milliseconds: 500));
      expect(b.chat(a)!.name, otter.name);
      expect(b.chat(a)!.face, otter.face);
      expect(a.store.seenAs(a.chat(b)!), otter, reason: 'kept');
      nothingOf(a, a.chat(b)!.id, name: 'Vivian');
    });

    test('whoever opens a link chooses before the first word', () async {
      final a = await person('Asha'), b = await person('Vivian');
      b.store.addFriend(await a.link(), as: yeti);
      await until(() => a.chat(b) != null, 'request');
      expect(a.chat(b)!.name, yeti.name, reason: 'also while it is a request');
      a.store.accept(a.chat(b)!);
      await talk(a, b, 'hello');
      await talk(b, a, 'hello you');
      await until(() => a.chat(b)!.face == yeti.face, 'the picture');
      nothingOf(b, b.chat(a)!.id, name: 'Vivian');
    });

    test(
      'the code on the screen takes another name until it is used',
      () async {
        final a = await person('Vivian'), b = await person('Ravi');
        final code = (await a.store.newInvite(toShow: true))!;
        await a.store.inviteAs(code, otter);
        expect(a.store.invitedAs(code), otter);
        await a.restart();
        listen(a);
        final again = (await a.store.newInvite(toShow: true))!;
        expect(again.id, code.id);
        expect(a.store.invitedAs(again), otter);
        b.store.addFriend(again);
        await until(() => a.chat(b) != null, 'request');
        await a.store.inviteAs(code, null);
        expect(a.store.seenAs(a.chat(b)!), otter, reason: 'somebody has it');
        a.store.accept(a.chat(b)!);
        await until(() => b.chat(a)!.name == otter.name, 'the name');
        final next = (await a.store.newInvite(toShow: true))!;
        expect(next.id, isNot(code.id));
        expect(
          a.store.invitedAs(next),
          isNull,
          reason: 'every code starts anew',
        );
        nothingOf(a, a.chat(b)!.id, name: 'Vivian');
      },
    );

    test(
      'a group knows the name you chose for it, also who comes later',
      () async {
        final a = await person('Vivian');
        final b = await person('Meenakshi'), c = await person('Ravi');
        Chat in_(Person p) =>
            p.store.visibleChats.firstWhere((c) => c.group != null);
        // The one with nothing to hide, whose picture is in every list.
        c.store.saveProfile((p) => p.face = 'heart-love~1');
        await a.store.createGroup('Trip', [], as: otter);
        final link = Invite.parse(
          (await a.store.groupLink(in_(a), review: false))!,
        )!;
        expect(b.store.inBy(link), isFalse);
        await b.store.joinGroup(link, null, yeti);
        expect(b.store.inBy(link), isTrue);
        await until(() => in_(b).group!.people.length == 2, 'in');
        await c.store.joinGroup(link);
        final everyone = [a, b, c];
        await until(
          () => everyone.every((p) => in_(p).group!.people.length == 3),
          'three',
        );
        for (final p in everyone) {
          if (p != c) p.store.saveProfile((q) => q.face = 'orb-blue~5');
          p.store.send(in_(p), MsgKind.text, 'from ${everyone.indexOf(p)}');
        }
        await until(
          () => everyone.every(
            (p) =>
                in_(p).messages.where((m) => m.kind == MsgKind.text).length ==
                3,
          ),
          'all three texts',
        );
        for (final p in everyone) {
          expect(
            {for (final m in in_(p).group!.members.values) m.name},
            {otter.name, yeti.name, 'Ravi'},
          );
        }
        for (final (p, name) in [(a, 'Vivian'), (b, 'Meenakshi')]) {
          for (final peer in said[p]!.keys) {
            nothingOf(p, peer, name: name);
          }
        }
      },
    );
  });

  test('surprise names fit, and pictures can be drawn', () {
    final random = Random(3), names = <String>{};
    for (var i = 0; i < 4000; i++) {
      final name = funName(random), face = randomFace(random);
      names.add(name);
      expect(cleanName(name), name);
      expect(isFace(face), isTrue, reason: face);
      // The light blue one is the logo.
      expect(face, isNot(startsWith('orb~')));
    }
    expect(names.length, greaterThan(3100));
  });
}
