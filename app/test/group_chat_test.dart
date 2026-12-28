// Groups between several phones on a real server, port 5295.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/groups.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/mailbox.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/ratchet.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/core/xmpp.dart';

import 'people.dart';

extension on Person {
  List<Chat> get groups => store.friends.where((c) => c.group != null).toList();
  Chat get g => groups.single;
  Member of(Person p) => g.group!.members[p.g.group!.me]!;
  List<String> get says => [
    for (final m in g.messages)
      if (m.kind == MsgKind.event) m.body,
  ];
  bool has(String text) => g.messages.any((m) => m.body == text);
}

void main() {
  late Process server;
  late Directory dir;
  final people = <Person>[];

  /// Every ID that was ever made for a group, and what was sent wrongly.
  final inGroups = <String>{}, slips = <String>[];

  setUp(() async {
    Person.port = 5295;
    Store.agreeWithin = Duration.zero;
    XmppTransport.grace = const Duration(milliseconds: 600);
    dir = Directory.systemTemp.createTempSync('nudge-group');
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
    expect(slips, isEmpty, reason: 'sent under another ID');
    expect(
      {4096, 4050, 4098}.containsAll(Wire.sizes),
      isTrue,
      reason: 'lengths',
    );
    Wire.sizes.clear();
    slips.clear();
    inGroups.clear();
    for (final p in people) {
      p.store.transport?.dispose();
      await p.wire.stop();
    }
    people.clear();
    server.kill();
    await server.exitCode;
    dir.deleteSync(recursive: true);
  });

  /// Members must never hear from an ID that others know a phone by.
  void watch(Person p) => p.line.sentAs = (peer, as) {
    for (final q in people) {
      for (final a in q.boxes) {
        if (a.group != null) inGroups.add(a.id);
      }
    }
    if (inGroups.contains(peer) != inGroups.contains(as)) {
      slips.add('${p.store.profile.name}: $as to $peer');
    }
  };

  Future<Person> person(String name) async {
    final p = Person();
    people.add(p);
    await p.start(name);
    watch(p);
    return p;
  }

  Future<void> befriend(Person a, Person b) async {
    b.store.addFriend((await a.store.newInvite())!);
    await until(() => a.chat(b) != null, 'request');
    a.store.accept(a.chat(b)!);
    await until(() => b.chat(a)!.name != newFriend, 'accepted');
  }

  /// Through the link, as somebody would who got it from a friend.
  Future<void> enter(Person admin, Person p) async {
    final link = await admin.store.groupLink(admin.g);
    await p.store.joinGroup(Invite.parse(link!)!);
  }

  Future<void> all(List<Person> who, int n) => until(
    () =>
        who.every(
          (p) =>
              p.groups.length == 1 &&
              p.g.group!.isIn &&
              p.g.group!.people.length == n,
        ) &&
        {for (final p in who) p.g.group!.stamp}.length == 1,
    '$n members on every phone',
  );

  /// Goes offline, but not before the server knows how it is reached.
  Future<void> leave(Person p) async {
    await until(() => p.line.isSettled(p.g.group!.me), 'settled');
    await p.wire.cut();
    await until(() => !p.store.online, 'away');
  }

  Future<void> say(Person from, List<Person> to, String text) async {
    from.store.send(from.g, MsgKind.text, text);
    await until(() => to.every((p) => p.has(text)), text);
    await until(
      () => from.g.messages.any((m) => m.body == text && m.sent),
      '$text is marked sent',
    );
    for (final p in to) {
      final m = p.g.messages.firstWhere((m) => m.body == text);
      expect(p.g.group!.members[m.from]!.name, from.store.profile.name);
    }
  }

  test('friends are asked, come in, and everybody hears everybody', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await befriend(a, b);
    await befriend(a, c);
    await a.store.createGroup('  Trip  to Goa ', [a.chat(b)!, a.chat(c)!]);
    expect(a.g.title, 'Trip to Goa');
    for (final p in [b, c]) {
      await until(
        () => p.chat(a)!.last?.kind == MsgKind.invited,
        'the invitation',
      );
      expect(p.groups, isEmpty, reason: 'nobody is put in without asking');
      final (invite, name) = groupInviteOf(p.chat(a)!.last!.body)!;
      await p.store.joinGroup(invite, name);
      expect(p.g.title, 'Trip to Goa');
    }
    final everyone = [a, b, c];
    await all(everyone, 3);
    // Ravi and Meena are no friends and never swapped anything themselves.
    for (final from in everyone) {
      await say(
        from,
        [...everyone]..remove(from),
        'from ${from.store.profile.name}',
      );
    }
    expect(b.store.friends.where((c) => c.direct), hasLength(1));
    // Nothing in the group leads to anybody's other IDs.
    for (final p in everyone) {
      for (final m in p.g.group!.members.keys) {
        for (final o in everyone) {
          for (final f in o.store.friends.where((c) => c.direct)) {
            expect(m, isNot(f.id));
          }
        }
      }
      expect(p.wire.signed.where((s) => s.$2.startsWith('<message')), isEmpty);
    }
    // It is all there after a restart.
    for (final p in everyone) {
      await p.restart();
      watch(p);
    }
    await say(b, [a, c], 'again');
    await say(c, [a, b], 'and again');
  });

  test('coming in works every time', () async {
    final a = await person('Asha'), b = await person('Ravi');
    await befriend(a, b);
    for (var n = 0; n < 6; n++) {
      final g = (await a.store.createGroup('G$n', [a.chat(b)!]))!;
      await until(
        () => b.chat(a)!.last!.body.endsWith('|G$n'),
        'the invitation',
      );
      final (invite, name) = groupInviteOf(b.chat(a)!.last!.body)!;
      final h = (await b.store.joinGroup(invite, name))!;
      await until(() => h.group!.isIn, 'in group $n');
      // Out again, while words are still under way to them.
      b.store.send(h, MsgKind.text, 'hello $n');
      a.store.send(g, MsgKind.text, 'welcome $n');
      if (n.isEven) {
        a.store.removeMember(g, g.group!.others.single);
      } else {
        b.store.leaveGroup(h);
      }
      await until(() => !h.group!.isIn && g.group!.people.length == 1, 'out');
    }
  });

  test(
    'whoever was out comes back in, with the old chat still there',
    () async {
      final a = await person('Asha'), b = await person('Ravi');
      await befriend(a, b);
      final g = (await a.store.createGroup('Hills', [a.chat(b)!]))!;
      await until(() => b.chat(a)!.last!.body.endsWith('|Hills'), 'invitation');
      final (invite, name) = groupInviteOf(b.chat(a)!.last!.body)!;
      var h = (await b.store.joinGroup(invite, name))!;
      await until(() => h.group!.isIn, 'in');
      for (var n = 0; n < 4; n++) {
        final old = h;
        if (n.isEven) {
          a.store.removeMember(g, g.group!.others.single);
        } else {
          b.store.leaveGroup(h);
        }
        await until(
          () => !old.group!.isIn && g.group!.others.isEmpty,
          'out $n',
        );
        final link = Invite.parse((await a.store.groupLink(g))!)!;
        h = (await b.store.joinGroup(link))!;
        expect(h.id, isNot(old.id));
        await until(() => h.group!.isIn, 'back in $n');
        expect((h.name, old.group!.isIn), ('Hills', false));
        a.store.send(g, MsgKind.text, 'again $n');
        b.store.send(h, MsgKind.text, 'thanks $n');
        await until(() => h.messages.any((m) => m.body == 'again $n'), 'hears');
        await until(
          () => g.messages.any((m) => m.body == 'thanks $n'),
          'heard',
        );
        expect(old.messages.any((m) => m.body == 'again $n'), isFalse);
      }
    },
  );

  test('a link for anybody, until somebody is removed', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await a.store.createGroup('Trip', []);
    final link = (await a.store.groupLink(a.g))!;
    expect(await a.store.groupLink(a.g), link);
    await b.store.joinGroup(Invite.parse(link)!);
    await b.store.joinGroup(Invite.parse(link)!); // tapped twice
    expect(b.groups, hasLength(1));
    await c.store.joinGroup(Invite.parse(link)!);
    await all([a, b, c], 3);
    await say(c, [a, b], 'hello');

    final ravi = b.g.group!.me;
    a.store.removeMember(a.g, a.of(b));
    await until(() => !b.g.group!.isIn, 'Ravi is out');
    expect(b.says.last, 'Asha removed you');
    await all([a, c], 2);
    expect(c.says.last, 'Asha removed Ravi');
    a.store.send(a.g, MsgKind.text, 'secret');
    await until(() => c.has('secret'), 'secret');
    b.store.send(b.g, MsgKind.text, 'let me in');
    expect(b.has('let me in'), isFalse);
    await b.store.joinGroup(Invite.parse(link)!);
    await Future.delayed(const Duration(seconds: 1));
    expect(a.g.group!.people, hasLength(2));
    expect(
      b.groups.any((g) => g.messages.any((m) => m.body == 'secret')),
      isFalse,
    );
    // A new link works.
    final d = await person('Divya');
    await enter(a, d);
    await all([a, c, d], 3);
    // Whoever comes later does not hear who was here, only that they are out.
    expect(d.g.group!.members[ravi]!.name, newFriend);
    expect(d.g.group!.members[ravi]!.isIn, isFalse);
    expect(d.says.join(), isNot(contains('Ravi')));
    for (final p in [a, c]) {
      expect(p.g.group!.members[ravi]!.name, 'Ravi');
    }
    await d.restart();
    await say(d, [a, c], 'hello from me');
    final old = (await a.store.groupLink(a.g))!;
    await a.store.resetGroupLink(a.g);
    final e = await person('Esha');
    await e.store.joinGroup(Invite.parse(old)!);
    await Future.delayed(const Duration(milliseconds: 800));
    expect(a.g.group!.people, hasLength(3));
  });

  test('admins make admins, and the last one passes it on', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await a.store.createGroup('Trip', []);
    await enter(a, b);
    await enter(a, c);
    await all([a, b, c], 3);
    // Not an admin yet: nothing happens.
    b.store.removeMember(b.g, b.of(c));
    b.store.renameGroup(b.g, 'Mine');
    expect(await b.store.groupLink(b.g), isNull);
    expect(b.g.group!.people, hasLength(3));

    a.store.setAdmin(a.g, a.of(b), true);
    await until(() => b.g.group!.isAdmin, 'Ravi is an admin');
    expect(b.says.last, 'You are an admin now');
    b.store.renameGroup(b.g, 'Goa 2027');
    await until(
      () => c.g.title == 'Goa 2027' && a.g.title == 'Goa 2027',
      'name',
    );
    final d = await person('Divya');
    await enter(b, d);
    await all([a, b, c, d], 4);
    await say(d, [a, b, c], 'hi all');
    a.store.setAdmin(a.g, a.of(b), false);
    await until(() => !b.g.group!.isAdmin, 'no admin any more');
    a.store.leaveGroup(a.g);
    await all([b, c, d], 3);
    final admins = b.g.group!.people.where((m) => m.role == Role.admin);
    expect(admins.single.name, 'Ravi', reason: 'the longest one here');
    expect(b.g.group!.isAdmin, isTrue);
    expect(a.g.group!.isIn, isFalse);
    await say(c, [b, d], 'still here');
    expect(a.has('still here'), isFalse);
    await until(() => a.boxes.isEmpty, 'the ID is thrown away');
  });

  test('stickers, answers, hearts and deleting reach everybody', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await a.store.createGroup('Trip', []);
    await enter(a, b);
    await enter(a, c);
    await all([a, b, c], 3);
    await say(a, [b, c], 'who is in?');
    Message find(Person p, String text) =>
        p.g.messages.firstWhere((m) => m.body == text);
    b.store.send(b.g, MsgKind.text, 'me', reply: find(b, 'who is in?'));
    await until(() => a.has('me') && c.has('me'), 'the answer');
    expect(find(c, 'me').reply, find(c, 'who is in?').id);
    b.store.react(b.g, find(b, 'who is in?'), '❤️');
    c.store.react(c.g, find(c, 'who is in?'), '👍');
    await until(
      () => find(a, 'who is in?').reactions.length == 2,
      'both reactions',
    );
    b.store.react(b.g, find(b, 'who is in?'), '');
    await until(
      () => find(a, 'who is in?').reactions.values.join() == '👍',
      'taken back',
    );
    await a.store.deleteForBoth(a.g, [find(a, 'who is in?')]);
    await until(
      () => !b.has('who is in?') && !c.has('who is in?'),
      'deleted everywhere',
    );
    b.store.send(b.g, MsgKind.nudge, '');
    await until(() => c.g.last!.kind == MsgKind.nudge, 'a nudge');
  });

  test('somebody who was away catches up on everything', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await a.store.createGroup('Trip', []);
    await enter(a, b);
    await enter(a, c);
    await all([a, b, c], 3);
    await say(b, [a, c], 'before');
    await c.wire.cut();
    await until(() => !c.store.online, 'away');
    a.store.send(a.g, MsgKind.text, 'one');
    a.store.setAdmin(a.g, a.of(b), true);
    await until(() => b.g.group!.isAdmin, 'admin');
    // Meena is let in on this by somebody she does not know is an admin.
    final d = await person('Divya');
    await enter(b, d);
    await all([a, b, d], 4);
    d.store.send(d.g, MsgKind.text, 'two');
    await until(() => a.has('two') && b.has('two'), 'two');
    // Meena is away and has never met Divya. It waits for her all the same.
    await until(() => d.g.last!.sent, 'kept for Meena');
    c.wire.down = false;
    await until(() => c.has('one') && c.has('two'), 'caught up');
    await all([a, b, c, d], 4);
    await until(
      () => d.g.messages.any((m) => m.body == 'two' && m.sent),
      'sent',
    );
    await say(c, [a, b, d], 'back');
  });

  test('two who never met can write first, whichever is away', () async {
    // Both ways round, as it once depended on whose ID was lower.
    for (var round = 0; round < 4; round++) {
      final a = await person('Asha'), c = await person('Meena$round');
      await a.store.createGroup('Trip', []);
      await enter(a, c);
      await all([a, c], 2);
      await leave(c);
      final d = await person('Divya$round');
      await enter(a, d);
      await all([a, d], 3);
      for (final text in ['one', 'two', 'three']) {
        d.store.send(d.g, MsgKind.text, text);
      }
      await until(
        () => d.g.messages
            .where((m) => m.kind == MsgKind.text)
            .every((m) => m.sent),
        'kept for Meena, round $round',
      );
      // Divya goes as well, so only what the server has can reach Meena.
      await leave(d);
      c.wire.down = false;
      await until(() => c.has('three'), 'all three, round $round');
      expect(
        c.g.messages.where((m) => m.kind == MsgKind.text).map((m) => m.body),
        ['one', 'two', 'three'],
      );
      c.store.send(c.g, MsgKind.text, 'back');
      d.wire.down = false;
      await until(() => d.has('back'), 'back, round $round');
      await say(d, [a, c], 'and again');
    }
  });

  test('two who start at the same moment lose nothing', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await a.store.createGroup('Trip', []);
    await enter(a, b);
    await all([a, b], 2);
    await leave(b);
    b.store.send(b.g, MsgKind.text, 'from b');
    await enter(a, c);
    await until(() => c.g.group!.isIn && c.g.group!.people.length == 3, 'in');
    c.store.send(c.g, MsgKind.text, 'from c');
    b.wire.down = false;
    await until(() => b.has('from c') && a.has('from b'), 'both ways');
    for (var i = 0; i < 6; i++) {
      b.store.send(b.g, MsgKind.text, 'b$i');
      c.store.send(c.g, MsgKind.text, 'c$i');
    }
    await until(
      () => [
        for (var i = 0; i < 6; i++) ...[c.has('b$i'), b.has('c$i')],
      ].every((x) => x),
      'everything both wrote',
    );
    final all_ = b.g.messages.map((m) => m.body).toList();
    expect(all_.where((t) => t == 'c0'), hasLength(1));
  });

  /// The first packets of a ratchet among what [p] was given, as those are
  /// the only ones that a key which stays can open again.
  List<(String, String)> firsts(Person p, bool Function(Mailbox) where) => [
    for (final mail in p.wire.got)
      if (p.boxes.where((b) => b.id == mail.$1 && where(b)).firstOrNull
          case final box?)
        if (RegExp(' seq="[^>]*>([^<]+)<').firstMatch(mail.$2)
            case final found?)
          if (box.account.unseal(base64Decode(found[1]!)) case final inside?)
            if (!Ratchet.isNameless(inside)) mail,
  ];

  /// Everything a phone keeps about the group and those in it.
  String state(Person p) => jsonEncode([
    p.g.group!.stamp,
    p.g.group!.list(),
    [for (final m in p.g.messages) '${m.id} ${m.kind} ${m.body}'],
    p.groups.length,
    p.store.visibleChats.length,
    for (final box in p.boxes.where((b) => b.group != null && !b.link))
      for (final m in p.g.group!.others) p.line.ratchets.of(box, m.id),
  ]);

  Future<void> quiet() => Future.delayed(const Duration(milliseconds: 1200));

  test('old first packets between members change nothing', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await a.store.createGroup('Trip', []);
    await enter(a, b);
    await enter(a, c);
    await all([a, b, c], 3);
    for (var i = 0; i < 3; i++) {
      await say(b, [a, c], 'b$i');
      await say(c, [a, b], 'c$i');
      await say(a, [b, c], 'a$i');
    }
    await quiet();
    final before = [for (final p in people) state(p)];
    var replayed = 0;
    for (final p in people) {
      for (final mail in firsts(p, (box) => !box.link && box.group != null)) {
        expect(p.wire.again(mail), isTrue);
        replayed++;
      }
    }
    expect(replayed, greaterThanOrEqualTo(3), reason: 'one for each pair');
    await quiet();
    expect([for (final p in people) state(p)], before);
    await say(b, [a, c], 'still b');
    await say(c, [a, b], 'still c');
    await say(a, [b, c], 'still a');
    for (final p in people) {
      expect(p.g.messages.where((m) => m.body == 'b0'), hasLength(1));
    }
  });

  test('an old request to join changes nothing', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await a.store.createGroup('Trip', []);
    final link = Invite.parse((await a.store.groupLink(a.g))!)!;
    await b.store.joinGroup(link);
    await c.store.joinGroup(link);
    await all([a, b, c], 3);
    for (var i = 0; i < 2; i++) {
      await say(b, [a, c], 'b$i');
      await say(c, [a, b], 'c$i');
      await say(a, [b, c], 'a$i');
    }
    final door = a.boxes.singleWhere((box) => box.link);
    await until(
      () =>
          [b, c].every((p) => a.line.ratchets.of(door, p.g.group!.me) == null),
      'the ratchets of the link are forgotten',
    );
    await quiet();
    final before = [for (final p in people) state(p)];
    final knocks = firsts(a, (box) => box.link);
    expect(knocks, hasLength(greaterThanOrEqualTo(2)));
    for (final mail in knocks) {
      expect(a.wire.again(mail), isTrue);
    }
    await quiet();
    expect([for (final p in people) state(p)], before);
    await say(b, [a, c], 'still b');
    await say(c, [a, b], 'still c');
    await say(a, [b, c], 'still a');

    // One of the two started with the other. That one is removed, and the
    // server tries to bring them back.
    bool from(Person p, Person who, (String, String) mail) {
      final box = p.boxes.singleWhere((x) => x.id == mail.$1);
      final sealed = RegExp(' seq="[^>]*>([^<]+)<').firstMatch(mail.$2)![1]!;
      final inside = box.account.unseal(base64Decode(sealed))!;
      return [?box.secret, ...box.older].any(
        (secret) =>
            Ratchet.accept(
              box.account,
              box.offer!,
              inside,
              secret: secret,
            )?.peer ==
            who.g.group!.me,
      );
    }

    List<(String, String)> started(Person p, Person who) => [
      for (final mail in firsts(p, (x) => !x.link && x.group != null))
        if (from(p, who, mail)) mail,
    ];
    final (out, stays) = started(c, b).isNotEmpty ? (b, c) : (c, b);
    final old = {
      for (final p in [a, stays]) p: started(p, out),
    };
    expect(old[stays], isNotEmpty);
    final id = out.g.group!.me, name = out.store.profile.name;
    a.store.removeMember(a.g, a.of(out));
    await until(() => !out.g.group!.isIn, 'out');
    await all([a, stays], 2);
    await until(() => !a.boxes.any((x) => x.id == door.id), 'link is closed');
    await quiet();
    final after = [
      for (final p in [a, stays]) state(p),
    ];
    for (final mail in knocks) {
      expect(a.wire.again(mail), isFalse, reason: 'nobody listens there');
    }
    for (final MapEntry(key: p, value: mails) in old.entries) {
      for (final mail in mails) {
        expect(p.wire.again(mail), isTrue);
      }
    }
    // Even if the request still got through.
    final answer = await a.line.onKnock(a.g.id, id, {'o': 'knock', 'n': name});
    expect(answer, {'o': 'no'});
    await quiet();
    expect([
      for (final p in [a, stays]) state(p),
    ], after);
    expect(a.g.group!.members[id]!.isIn, isFalse);
    await say(a, [stays], 'only us');
    await say(stays, [a], 'yes');
    expect(out.has('only us'), isFalse);
  });

  /// What the server still has for phones that are away is gone, as after three
  /// days.
  Future<void> threeDays() async {
    await Future.delayed(const Duration(seconds: 1));
    final out = Process.runSync('sqlite3', [
      '${dir.path}/q.db',
      'select count(*) from mail; delete from mail;',
    ]);
    expect(int.parse('${out.stdout}'.trim()), greaterThan(0));
  }

  test('an admin who missed a removal does not undo it', () async {
    final a = await person('Asha'), b = await person('Ravi');
    final c = await person('Meena'), r = await person('Rob');
    await a.store.createGroup('Trip', []);
    for (final p in [b, c, r]) {
      await enter(a, p);
    }
    await all([a, b, c, r], 4);
    a.store.setAdmin(a.g, a.of(b), true);
    await until(() => b.g.group!.isAdmin, 'an admin');
    await all([a, b, c, r], 4);
    for (final p in [a, b, c, r]) {
      await say(p, [...people]..remove(p), 'from ${p.store.profile.name}');
    }
    final rob = r.g.group!.me, old = a.g.group!.key;
    await leave(a);
    b.store.removeMember(b.g, b.of(r));
    await until(() => !r.g.group!.isIn, 'out');
    await all([b, c], 3);
    await threeDays();

    a.wire.down = false;
    await until(() => a.store.online, 'back');
    expect(a.g.group!.members[rob]!.isIn, isTrue, reason: 'does not know yet');
    await say(a, [b, c], 'I am back');
    await say(c, [a, b], 'hello Asha');
    await all([a, b, c], 3);
    await say(b, [a, c], 'without Rob');
    for (final p in [a, b, c]) {
      expect(p.g.group!.members[rob]!.isIn, isFalse);
      expect(p.g.group!.key, isNot(old));
      expect(p.says.where((s) => s == 'Rob joined').length, lessThan(2));
    }
    expect(a.says, contains('Ravi removed Rob'));
    expect(r.has('hello Asha') || r.has('without Rob'), isFalse);
  });

  test('somebody who left stays out, also when the only admin missed it, '
      'and phones do not go on about it', () async {
    final a = await person('Asha'), b = await person('Ravi');
    final c = await person('Meena');
    await a.store.createGroup('Trip', []);
    await enter(a, b);
    await enter(a, c);
    await all([a, b, c], 3);
    for (final p in [a, b, c]) {
      await say(p, [...people]..remove(p), 'from ${p.store.profile.name}');
    }
    final gone = c.g.group!.me;
    await leave(a);
    c.store.leaveGroup(c.g);
    await until(() => !b.g.group!.members[gone]!.isIn, 'left');
    await threeDays();
    a.wire.down = false;
    await until(() => a.store.online, 'back');
    // As in real life: a minute before anything is said about it.
    Store.agreeWithin = const Duration(milliseconds: 100);
    var lists = 0;
    final before = b.line.sentAs;
    b.line.sentAs = (peer, as) {
      lists++;
      before?.call(peer, as);
    };
    for (var i = 0; i < 12; i++) {
      a.store.send(a.g, MsgKind.text, 'word $i');
      await until(() => b.has('word $i'), 'word $i');
      await Future.delayed(const Duration(milliseconds: 150));
    }
    expect(lists, lessThan(5));
    expect(b.g.group!.members[gone]!.isIn, isFalse);
    expect(b.says.where((s) => s == 'Meena joined').length, lessThan(2));
    // Asha takes them out by hand, and all is well.
    a.store.removeMember(a.g, a.g.group!.members[gone]!);
    await all([a, b], 2);
  });

  test('a phone that lost track is put right again', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await a.store.createGroup('Trip', []);
    await enter(a, b);
    await enter(a, c);
    await all([a, b, c], 3);
    // The news never came: mail is only kept for three days.
    final g = c.g.group!;
    g.change(c.of(b), Role.admin);
    expect(g.stamp, isNot(a.g.group!.stamp));
    for (var i = 0; i < 3; i++) {
      await say(c, [a, b], 'word $i');
      await say(a, [b, c], 'answer $i');
    }
    await all([a, b, c], 3);
    expect(c.of(b).role, Role.member);
  });

  test('a link for one person does not let in a second', () async {
    final a = await person('Asha'), b = await person('Ravi');
    final c = await person('Meena');
    await befriend(a, b);
    await a.store.createGroup('Trip', [a.chat(b)!]);
    await until(() => b.chat(a)!.last?.kind == MsgKind.invited, 'asked');
    final (invite, name) = groupInviteOf(b.chat(a)!.last!.body)!;
    await b.store.joinGroup(invite, name);
    await all([a, b], 2);
    await c.store.joinGroup(invite, name); // passed on
    await Future.delayed(const Duration(seconds: 1));
    expect(a.g.group!.people, hasLength(2));
    expect(c.g.group!.isIn, isFalse);
  });
}
