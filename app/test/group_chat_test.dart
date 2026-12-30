// Groups between several phones on a real server, port 5295.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:nudge/core/crypto.dart' show Seen;
import 'package:nudge/core/files.dart';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/groups.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/letterbox.dart';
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
  Mailbox edge(Person p) => line.boxes.pair(g.id, p.g.group!.me)!;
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

  var largeControl = false;
  setUp(() async {
    largeControl = false;
    Person.port = int.parse(Platform.environment['TEST_PORT'] ?? '5295');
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
    for (final p in people) {
      p.store.transport?.dispose();
      await p.wire.stop();
    }
    people.clear();
    server.kill();
    await server.exitCode;
    dir.deleteSync(recursive: true);
    final sizes = Wire.sizes.toSet();
    Wire.sizes.clear();
    expect(slips, isEmpty, reason: 'sent under another ID');
    expect(
      // A list with the first answer, which has a check, takes the second.
      {4096, 8192, 16384, if (largeControl) 45056}.containsAll(sizes),
      isTrue,
      reason: 'lengths $sizes',
    );
    Wire.sizes.clear();
    slips.clear();
    inGroups.clear();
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
    await p.start(name);
    p.store.saveProfile((profile) => profile.activity.clear());
    people.add(p); // not before, as [watch] asks everybody
    watch(p);
    return p;
  }

  Future<void> befriend(Person a, Person b, {SeenAs? as}) async {
    b.store.addFriend((await a.store.newInvite(as: as))!);
    await until(() => a.chat(b) != null, 'request');
    a.store.accept(a.chat(b)!);
    await until(() => b.chat(a)!.name != newFriend, 'accepted');
  }

  /// Through the link, as somebody would who got it from a friend.
  Future<void> enter(Person admin, Person p) async {
    final link = await admin.store.groupLink(admin.g, review: false);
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

  Future<void> say(
    Person from,
    List<Person> to,
    String text, {
    String? as,
  }) async {
    from.store.send(from.g, MsgKind.text, text);
    await until(() => to.every((p) => p.has(text)), text);
    await until(
      () => from.g.messages.any((m) => m.body == text && m.sent),
      '$text is marked sent',
    );
    for (final p in to) {
      final m = p.g.messages.firstWhere((m) => m.body == text);
      expect(p.g.group!.members[m.from]!.name, as ?? from.store.profile.name);
    }
  }

  Future<void> quiet() => Future.delayed(const Duration(milliseconds: 1200));

  /// No phone is in doubt about anybody.
  void certain(List<Person> who) {
    for (final p in who) {
      for (final m in p.g.messages) {
        expect(m.doubt, isNull, reason: '${p.store.profile.name}: ${m.body}');
      }
      for (final o in p.g.group!.others) {
        final box = p.line.boxes.pair(p.g.id, o.id)!;
        final talk = p.line.ratchets.of(box, box.people.keys.single);
        expect(talk.now?.certain, isTrue);
        expect(talk.inDoubt, isEmpty);
        expect(box.people.values.single.held, isEmpty);
      }
    }
  }

  test(
    'reviewed links disclose no membership before the owner approves',
    () async {
      final a = await person('Asha'),
          b = await person('Ravi'),
          c = await person('Meena');
      await a.store.createGroup('Team');
      final link = Invite.parse((await a.store.groupLink(a.g, review: true))!)!;
      await b.store.joinGroup(link);
      final g = a.g.group!;
      await until(() => g.requests.length == 1, 'pending request');
      expect(b.g.group!.members, isEmpty);
      expect(g.people, hasLength(1));
      expect(jsonEncode(g.list()), isNot(contains('Ravi')));
      await a.store.reviewRequest(a.g, g.requests.values.single, allow: true);
      await all([a, b], 2);
      await c.store.joinGroup(link);
      await until(() => g.requests.length == 1, 'second request');
      await a.store.reviewRequest(a.g, g.requests.values.single, allow: false);
      await until(() => c.g.group!.joining == null, 'declined');
      expect(c.g.group!.members, isEmpty);
      expect(g.people, hasLength(2));
    },
  );

  test(
    'private activity and individual verification stay inside the group',
    () async {
      final a = await person('Asha'), b = await person('Ravi');
      await befriend(a, b);
      a.store.saveProfile((p) => p.defaultHours = 168);
      await a.store.createGroup('Team');
      await enter(a, b);
      await all([a, b], 2);
      expect(b.g.life, 168);
      expect(a.chat(b)!.life, 24);
      await say(a, [b], 'hello');
      await say(b, [a], 'hi');
      a.store.open(a.g);
      b.store.open(b.g);
      await quiet();
      expect(a.store.isHere(a.g), isFalse);
      expect(a.g.lastRead, isNull);
      expect(a.g.lastDelivered, isNull);
      for (final p in [a, b]) {
        p.store.setPreference(p.g, Activity.typing, Preference.enabled);
      }
      b.store.typing(b.g);
      await until(() => a.store.isTyping(a.g), 'group typing');
      expect(a.store.isHere(a.g), isFalse);
      expect(a.store.isTyping(a.chat(b)!), isFalse);
      b.store.setPreference(b.g, Activity.delivery, Preference.enabled);
      await say(a, [b], 'delivery only');
      await until(
        () => a.g.lastDelivered?.body == 'delivery only',
        'delivered',
      );
      expect(a.g.lastRead, isNull);
      b.store.setPreference(b.g, Activity.delivery, Preference.disabled);
      b.store.setPreference(b.g, Activity.read, Preference.enabled);
      await say(a, [b], 'read');
      await until(() => a.g.lastRead?.body == 'read', 'read');
      expect(b.chat(a)!.shares(Activity.read, b.store.profile), isFalse);
      b.store.showMemberCode(b.g, b.of(a));
      await until(() => a.of(b).proof != null, 'member verification proof');
      final code = b.store
          .memberIdentity(b.g, b.of(a))!
          .contactCode(a.edge(b).id);
      expect(await a.store.verifyMember(a.g, a.of(b), code), Seen.right);
      await until(() => b.of(a).verifiedMe, 'verified by member');
      expect(a.of(b).verified, isTrue);
      expect(a.chat(b)!.verified, isFalse);
      expect(jsonEncode(a.g.group!.list()), isNot(contains('verified')));
      a.store.closeChat();
      b.store.closeChat();
    },
  );

  test('only the initiator seeds the shared lifetime, then direct overrides persist', () async {
    final a = await person('Asha'), b = await person('Ravi');
    b.store.saveProfile((p) => p.defaultHours = 168);
    await befriend(a, b);
    final ab = a.chat(b)!, ba = b.chat(a)!;
    await until(() => ab.life == 168 && !ba.lifetime.pending, 'initial policy');
    b.store.saveProfile((p) => p.defaultHours = 0);
    expect(ba.life, 168);
    a.store.setLife(ab, 24);
    await until(() => ba.life == 24 && !ab.lifetime.pending, 'agreed change');
    b.store.setPreference(ba, Activity.delivery, Preference.enabled);
    a.store.send(ab, MsgKind.text, 'delivered quietly');
    await until(() => ab.last!.delivered, 'delivery override');
    expect(ab.last!.read, isFalse);
    expect(a.store.isHere(ab), isFalse);
  });

  test(
    'owner departure freezes administration and leaves messaging available',
    () async {
      final a = await person('Asha'),
          b = await person('Ravi'),
          c = await person('Meena');
      await a.store.createGroup('Team');
      await enter(a, b);
      await enter(a, c);
      await all([a, b, c], 3);
      await until(
        () =>
            b.line.paired(b.g.id, c.g.group!.me) &&
            c.line.paired(c.g.id, b.g.group!.me),
        'established peers',
      );
      a.store.leaveGroup(a.g);
      await all([b, c], 2);
      for (final p in [b, c]) {
        expect(p.g.group!.owner, isNull);
        expect(await p.store.groupLink(p.g, review: false), isNull);
        p.store.renameGroup(p.g, 'denied');
        p.store.setLife(p.g, 0);
        expect((p.g.title, p.g.life), ('Team', 24));
      }
      await say(b, [c], 'still here');
      c.store.leaveGroup(c.g);
      await all([b], 1);
    },
  );

  test(
    'a document travels in encrypted parts and is checked on receipt',
    () async {
      final a = await person('Asha'), b = await person('Ravi');
      await befriend(a, b);
      a.store.files = Files(Directory('${dir.path}/a'), a.account);
      b.store.files = Files(Directory('${dir.path}/b'), b.account);
      final bytes = Uint8List(partSize + 5)..last = 123;
      expect(
        await a.store.sendDocument(a.chat(b)!, 'notes.bin', bytes),
        isTrue,
      );
      await until(() => b.chat(a)!.last?.kind == MsgKind.document, 'document');
      final m = b.chat(a)!.last!, ref = DocumentRef.parse(m.body)!;
      final got = (await b.store.files!.read(m.id, ref.parts))!;
      expect(ref.matches(got), isTrue);
      expect(Wire.sizes.where((n) => n > 4096), [45056, 45056]);
      Wire.sizes.clear();
      got[0] ^= 1;
      expect(ref.matches(got), isFalse);
      expect(
        await a.store.sendDocument(
          a.chat(b)!,
          'too big',
          Uint8List(DocumentRef.limit + 1),
        ),
        isFalse,
      );
    },
  );

  final photo = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );

  test(
    'limited photo keeps one replay and rejects invalid and extra openings',
    () async {
      largeControl = true;
      final a = await person('Asha'), b = await person('Ravi');
      await befriend(a, b);
      a.store.files = Files(Directory('${dir.path}/a'), a.account);
      b.store.files = Files(Directory('${dir.path}/b'), b.account);
      final sent = a.chat(b)!, received = b.chat(a)!;
      expect(
        await a.store.sendDocument(sent, 'photo.png', photo, views: 2),
        isTrue,
      );
      await until(() => received.last?.kind == MsgKind.document, 'photo');
      final m = received.last!;
      expect(m.document!.views, 2);
      expect(a.store.canForward(sent, sent.last!), isFalse);
      expect(b.store.canForward(received, m), isFalse);
      expect(await a.store.openMedia(sent, sent.last!, photo), isFalse);
      expect(
        await b.store.openMedia(received, m, Uint8List(photo.length)),
        isFalse,
      );
      expect(m.opened, 0);
      expect(await b.store.openMedia(received, m, photo), isTrue);
      expect(Message.fromJson(m.toJson()).opened, 1);
      expect(await b.store.files!.read(m.id, 1), photo);
      expect(
        await Future.wait([
          b.store.openMedia(received, m, photo),
          b.store.openMedia(received, m, photo),
        ]),
        [true, false],
      );
      expect(Message.fromJson(m.toJson()).exhausted, isTrue);
      expect(m.file, isNull);
      expect(await b.store.files!.read(m.id, 1), isNull);
    },
  );

  test('group photo openings are independent for each recipient', () async {
    largeControl = true;
    final a = await person('Asha'),
        b = await person('Ravi'),
        c = await person('Meena');
    final members = [a, b, c];
    for (final (i, p) in members.indexed) {
      p.store.files = Files(Directory('${dir.path}/photos$i'), p.account);
    }
    await a.store.createGroup('Study');
    await enter(a, b);
    await all([a, b], 2);
    await enter(a, c);
    await all(members, 3);
    expect(
      await a.store.sendDocument(a.g, 'photo.png', photo, views: 1),
      isTrue,
    );
    final id = a.g.last!.id;
    await until(
      () => b.g.message(id) != null && c.g.message(id) != null,
      'both photos',
    );
    final first = b.g.message(id)!, second = c.g.message(id)!;
    expect(await b.store.openMedia(b.g, first, photo), isTrue);
    expect(await b.store.openMedia(b.g, first, photo), isFalse);
    expect(second.opened, 0);
    expect(await c.store.files!.read(id, 1), photo);
    expect(await c.store.openMedia(c.g, second, photo), isTrue);
    expect(await c.store.files!.read(id, 1), isNull);
  });

  test('only the original group author edits, without sending history to later members', () async {
    final a = await person('Asha'),
        b = await person('Ravi'),
        c = await person('Meena');
    await a.store.createGroup('Study');
    await enter(a, b);
    await all([a, b], 2);
    await say(a, [b], 'First version');
    final m = a.g.messages.firstWhere((m) => m.body == 'First version');
    final end = m.ends;
    await enter(a, c);
    await all([a, b, c], 3);
    expect(await a.store.editText(a.g, m, 'Corrected | version'), isTrue);
    await until(
      () => b.has('Corrected | version') && m.edits.single.pending.isEmpty,
      'edit acknowledged',
    );
    expect(m.ends, end);
    expect(c.has('Corrected | version'), isFalse);
    expect(m.audience, {b.g.group!.me});
    final received = b.g.messages.firstWhere((it) => it.id == m.id);
    expect(received.original, 'First version');
    await b.line.onGroup(b.g.group!.me, c.g.group!.me, {
      'o': 'edit',
      'b': '${m.id}|2|1|forged',
    });
    expect(received.body, 'Corrected | version');
  });

  test(
    'A B and C see VK through a direct invitation and a separate reusable link',
    () async {
      // A direct knock carries both the pair offer and the direct-chat proof.
      largeControl = true;
      final vk = await person('Vivek');
      final a = await person('A'), b = await person('B'), c = await person('C');
      const identity = (localId: 'vk-local', name: 'VK', face: 'orb-mint~7');
      await befriend(vk, a, as: identity);
      await vk.store.createGroup('Trip', as: identity);
      final copied = (await vk.store.groupLink(vk.g))!;
      expect(
        await vk.store.sendGroupLink(vk.g, [
          vk.store.groupLinkTarget(vk.g, vk.chat(a)!)!,
        ], stillOpen: () => true),
        isTrue,
      );
      await until(
        () => a.chat(vk)!.last?.kind == MsgKind.invited,
        'A received group card',
      );
      final (inChat, _) = groupInviteOf(a.chat(vk)!.last!.body)!;
      expect(inChat.id, isNot(Invite.parse(copied)!.id));
      expect(inChat.ticket, isNotNull);
      expect(await b.store.joinGroup(inChat), isNull);
      for (final p in [a, b, c]) {
        final invite = p == a ? inChat : Invite.parse(copied)!;
        final joining = await p.store.joinGroup(
          invite, null, null, p == a ? a.chat(vk) : null,
        );
        expect(joining, isNotNull);
        expect(await p.store.joinGroup(invite), same(joining));
        await until(() => vk.g.group!.requests.length == 1, 'request');
        await vk.store.reviewRequest(
          vk.g,
          vk.g.group!.requests.values.single,
          allow: true,
        );
        await until(() => p.g.group!.isIn, 'admitted');
        expect(await p.store.joinGroup(invite), same(joining));
      }
      await all(people, 4);
      await say(vk, [a, b, c], 'Hello everyone', as: 'VK');
      expect(a.chat(vk)!.name, 'VK');
      expect(b.chat(vk), isNull);
      expect(c.chat(vk), isNull);
      expect(
        {
          for (final p in [a, b, c]) p.g.group!.owner!.name,
        },
        {'VK'},
      );
      expect({
        for (final p in [a, b, c]) vk.edge(p).id,
      }, hasLength(3));
      expect({
        for (final p in [a, b, c]) p.edge(vk).id,
      }, hasLength(3));
      expect(await vk.store.groupLink(vk.g), copied);
    },
  );

  test('friends are asked, come in, and everybody hears everybody', () async {
    largeControl = true;
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await befriend(a, b);
    await befriend(a, c);
    await a.store.createGroup('  Trip  to Goa ');
    final shared = await a.store.groupLink(a.g);
    expect(
      await a.store.sendGroupLink(a.g, [
        for (final p in [b, c]) a.store.groupLinkTarget(a.g, a.chat(p)!)!,
      ], stillOpen: () => true),
      isTrue,
    );
    expect(a.g.title, 'Trip to Goa');
    for (final p in [b, c]) {
      await until(
        () => p.chat(a)!.last?.kind == MsgKind.invited,
        'the invitation',
      );
      expect(p.groups, isEmpty, reason: 'nobody is put in without asking');
      final (invite, name) = groupInviteOf(p.chat(a)!.last!.body)!;
      expect(invite.id, isNot(Invite.parse(shared!)!.id));
      expect(invite.ticket, isNotNull);
      final wrong = (localId: 'wrong', name: 'Random identity', face: 'orb-mint~7');
      expect(await p.store.joinGroup(invite, name, wrong, p.chat(a)), isNull);
      await p.store.joinGroup(invite, name, null, p.chat(a));
      expect(p.g.title, 'Trip to Goa');
      await until(
        () => a.g.group!.requests.length == 1,
        'waiting for approval',
      );
      expect(p.g.group!.isIn, isFalse);
      await a.store.reviewRequest(
        a.g,
        a.g.group!.requests.values.single,
        allow: true,
      );
    }
    expect(Wire.sizes, contains(45056), reason: 'signed direct admission');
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
      final g = (await a.store.createGroup('G$n'))!;
      final invite = Invite.parse((await a.store.privateGroupLink(g))!)!;
      final h = (await b.store.joinGroup(invite))!;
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
      final g = (await a.store.createGroup('Hills'))!;
      final invite = Invite.parse((await a.store.privateGroupLink(g))!)!;
      var h = (await b.store.joinGroup(invite))!;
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
        final link = Invite.parse(
          (await a.store.groupLink(g, review: false))!,
        )!;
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
    await a.store.createGroup('Trip');
    final link = (await a.store.groupLink(a.g, review: false))!;
    expect(await a.store.groupLink(a.g, review: false), link);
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
    final old = (await a.store.groupLink(a.g, review: false))!;
    await a.store.resetGroupLink(a.g);
    final e = await person('Esha');
    await e.store.joinGroup(Invite.parse(old)!);
    await Future.delayed(const Duration(milliseconds: 800));
    expect(a.g.group!.people, hasLength(3));
  });

  test('only the owner can transfer authority, explicitly', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await a.store.createGroup('Trip');
    await enter(a, b);
    await enter(a, c);
    await all([a, b, c], 3);
    // Not the owner yet: nothing happens.
    b.store.removeMember(b.g, b.of(c));
    b.store.renameGroup(b.g, 'Mine');
    expect(await b.store.groupLink(b.g, review: false), isNull);
    expect(b.g.group!.people, hasLength(3));

    await a.store.transferOwnership(a.g, a.of(b));
    await until(() => b.g.group!.isOwner, 'Ravi is the owner');
    expect(b.says.last, 'You own this group now');
    b.store.renameGroup(b.g, 'Goa 2027');
    await until(
      () => c.g.title == 'Goa 2027' && a.g.title == 'Goa 2027',
      'name',
    );
    final d = await person('Divya');
    await enter(b, d);
    await all([a, b, c, d], 4);
    await say(d, [a, b, c], 'hi all');
    // The departing former owner sends two independent proofs.
    largeControl = true;
    expect(a.g.group!.isOwner, isFalse);
    a.store.renameGroup(a.g, 'No longer allowed');
    expect(a.g.title, 'Goa 2027');
    a.store.leaveGroup(a.g);
    await all([b, c, d], 3);
    final admins = b.g.group!.people.where((m) => m.role == Role.owner);
    expect(admins.single.name, 'Ravi', reason: 'explicit transfer');
    expect(b.g.group!.isOwner, isTrue);
    expect(a.g.group!.isIn, isFalse);
    await say(c, [b, d], 'still here');
    expect(a.has('still here'), isFalse);
    await until(() => a.boxes.isEmpty, 'the ID is thrown away');
  });

  test('stickers, answers, hearts and deleting reach everybody', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await a.store.createGroup('Trip');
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
    await a.store.createGroup('Trip');
    await enter(a, b);
    await enter(a, c);
    await all([a, b, c], 3);
    await say(b, [a, c], 'before');
    await c.wire.cut();
    await until(() => !c.store.online, 'away');
    a.store.send(a.g, MsgKind.text, 'one');
    await a.store.transferOwnership(a.g, a.of(b));
    await until(() => b.g.group!.isOwner, 'admin');
    // Meena is let in on this by somebody she does not know is the owner.
    final d = await person('Divya');
    await enter(b, d);
    await all([a, b, d], 4);
    d.store.send(d.g, MsgKind.text, 'two');
    await until(() => a.has('two') && b.has('two'), 'two');
    // Meena is away and has never met Divya. It waits for her all the same.
    expect(d.g.last!.sent, isFalse);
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
      await a.store.createGroup('Trip');
      await enter(a, c);
      await all([a, c], 2);
      await leave(c);
      final d = await person('Divya$round');
      await enter(a, d);
      await all([a, d], 3);
      for (final text in ['one', 'two', 'three']) {
        d.store.send(d.g, MsgKind.text, text);
      }
      expect(
        d.g.messages.where((m) => m.kind == MsgKind.text).every((m) => !m.sent),
        isTrue,
      );
      await leave(d);
      c.wire.down = false;
      await until(() => c.g.group!.people.length == 3, 'new roster');
      await c.restart();
      expect(c.has('three'), isFalse);
      d.wire.down = false;
      await until(() => c.has('three'), 'all three, round $round');
      expect(
        c.g.messages.where((m) => m.kind == MsgKind.text).map((m) => m.body),
        ['one', 'two', 'three'],
      );
      List<Message> hers() =>
          c.g.messages.where((m) => m.kind == MsgKind.text && !m.mine).toList();
      c.store.send(c.g, MsgKind.text, 'back');
      d.wire.down = false;
      await until(() => d.has('back'), 'back, round $round');
      await until(
        () => hers().every((m) => m.doubt == null),
        'certain, round $round',
      );
      await say(d, [a, c], 'and again');
    }
  });

  test('two who start at the same moment lose nothing', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await a.store.createGroup('Trip');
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
    await quiet();
    certain([a, b, c]);
  });

  test('somebody with the Ed25519 key of a member gets nowhere', () async {
    final a = await person('Asha'), c = await person('Meena');
    await a.store.createGroup('Trip');
    await enter(a, c);
    await all([a, c], 2);
    final d = await person('Divya');
    d.wire.stuck = (to) => !a.boxes.any((x) => x.id == to);
    c.wire.stuck = d.wire.stuck;
    await enter(a, d);
    await all([a, c, d], 3);
    await until(
      () =>
          d.line.paired(d.g.id, c.g.group!.me) &&
          c.line.paired(c.g.id, d.g.group!.me),
      'both introduced',
    );
    final hers = d.edge(c), his = c.edge(d), key = his.secret!;
    final fake = Ratchet.answer(
      hers.account,
      his.account.card,
      Ratchet.offered(his.account, his.offer!.public, key),
      print: Ratchet.fingerprint(his.offer!.public),
      secret: key,
    )!;
    final post = Letterbox(Uri.parse('ws://127.0.0.1:${Person.port}/ws'));
    addTearDown(post.close);
    Future<void> say_(String id, List<int> plain) async => expect(
      await post.post(
        his.id,
        groupDoor(key, his.id),
        id.padRight(64, '0'),
        hers.account.sealFor(
          his.account.card,
          fake.close([...keyBytes(hers.keyFor(his.id)), ...plain]),
        ),
        patience: const Duration(seconds: 5),
      ),
      204,
    );
    await say_(
      '1',
      Envelope.encode(
        Message(
          MsgKind.text,
          'send me money',
          mine: true,
          id: groupMessageId(d.g.group!.me),
        ),
        'Divya',
        'pals_1',
      ),
    );
    // A sticker from her own pack is no different.
    await say_(
      '3',
      Envelope.encode(
        Message(
          MsgKind.added,
          '${newId()}|1',
          mine: true,
          id: groupMessageId(d.g.group!.me),
        ),
        'Divya',
        'pals_1',
      ),
    );
    await say_('2', utf8.encode('{"v":15,"k":"pairs","o":"bye"}'));

    await until(() => c.has('send me money'), 'it came');
    Message it() => c.g.messages.firstWhere((m) => m.body == 'send me money');
    expect(it().doubt, isNotNull);
    Iterable<Message> stickers() =>
        c.g.messages.where((m) => m.kind == MsgKind.added);
    await until(() => stickers().isNotEmpty, 'the sticker came');
    expect(stickers().single.doubt, isNotNull);
    await until(
      () => his.people[hers.id]!.held.isNotEmpty,
      'the goodbye is held back',
    );
    expect(c.g.group!.members[d.g.group!.me]!.isIn, isTrue);
    d.wire.stuck = null;
    c.wire.stuck = null;
    await say(a, [c, d], 'hello all');
    await quiet();
    expect(it().doubt, isNotNull, reason: 'she never said that');
    expect(c.g.group!.members[d.g.group!.me]!.isIn, isTrue);
  });

  test('leaving and removing wait for the check of somebody away', () async {
    final a = await person('Asha'), c = await person('Meena');
    await a.store.createGroup('Trip');
    await enter(a, c);
    await all([a, c], 2);
    await say(c, [a], 'hello');
    await say(a, [c], 'welcome');
    final d = await person('Divya'), e = await person('Kabir');
    for (final p in [d, e]) {
      await enter(a, p);
    }
    await all([a, c, d, e], 4);
    await say(c, [a, d, e], 'establish all pairs');
    await quiet();
    await leave(c);
    await a.store.transferOwnership(a.g, a.of(e));
    await until(() => e.g.group!.isOwner, 'the owner');
    d.store.leaveGroup(d.g);
    await until(() => a.of(d).isIn == false, 'the others know');
    // Existing pair routes remain available for the removal.
    await until(() => !e.of(d).isIn, 'the successor received the departure');
    e.store.removeMember(e.g, e.of(c));
    await until(
      () => e.g.group!.outbox.isEmpty && d.g.group!.outbox.isEmpty,
      'authenticated mail stored for Meena',
    );
    for (final p in [d, e]) {
      await p.restart();
      watch(p);
    }
    final gone = d.g.group!.me;
    c.wire.down = false;
    await until(() => !c.g.group!.isIn, 'Meena hears that she is out');
    await until(() => e.g.group!.outbox.isEmpty, 'she knows it from Kabir');
    await quiet();
    if (d.g.group!.outbox.singleOrNull case final bye?) {
      // She read that first, and closed the mailbox with the goodbye in it. So
      // nobody answers, and Divya's phone gives up after some days.
      bye.unsure.updateAll(
        (_, at) =>
            at - (Outgoing.patience + const Duration(hours: 1)).inMilliseconds,
      );
      await d.wire.cut();
      await until(() => !d.store.online, 'away');
      d.wire.down = false;
    }
    await until(() => d.g.group!.outbox.isEmpty, 'nothing to stay for');
    await until(
      () => d.line.boxes.inGroup(d.g.id) == null,
      'the mailbox of whoever left is closed',
    );
    expect(d.line.boxes.isMine(gone) && !d.line.boxes[gone]!.over, isFalse);
    await all([a, e], 2);
  });

  test('nobody waits forever for somebody who never comes back', () async {
    final a = await person('Asha'), c = await person('Meena');
    await a.store.createGroup('Trip');
    await enter(a, c);
    await all([a, c], 2);
    await leave(c);
    final d = await person('Divya');
    await enter(a, d);
    await all([a, d], 3);
    d.store.leaveGroup(d.g);
    // No pair exists with Meena. Her eventual roster must omit Divya.
    await until(() => !a.of(d).isIn, 'the owner received the departure');
    await until(() => d.g.group!.outbox.isEmpty, 'no stranded control packets');
    c.wire.down = false;
    await all([a, c], 2);
    expect(c.line.boxes.pair(c.g.id, d.g.group!.me), isNull);
    await until(() => d.line.boxes.inGroup(d.g.id) == null, 'closed');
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
      for (final id in box.people.keys)
        [for (final r in p.line.ratchets.of(box, id).all) r.toJson()],
  ]);

  test('old first packets between members change nothing', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await a.store.createGroup('Trip');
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
    certain(people);
    for (final p in people) {
      expect(p.g.messages.where((m) => m.body == 'b0'), hasLength(1));
    }
  });

  test('an old request to join changes nothing', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await a.store.createGroup('Trip');
    final link = Invite.parse((await a.store.groupLink(a.g, review: false))!)!;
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
      () => [b, c].every(
        (p) => a.line.ratchets.of(door, a.edge(p).applicant!).all.isEmpty,
      ),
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
      return [?box.secret].any(
        (secret) =>
            Ratchet.accept(
              box.account,
              box.offer!,
              inside,
              secret: secret,
            )?.card.id ==
            who.edge(p).id,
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
        expect(p.wire.again(mail), isFalse, reason: 'retired pair mailbox');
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

  test(
    'a successor can recover an expired handoff after the sender restarts',
    () async {
      final a = await person('Asha'), b = await person('Ravi');
      await a.store.createGroup('Trip');
      await enter(a, b);
      await all([a, b], 2);
      await say(a, [b], 'one');
      await say(b, [a], 'two');
      await leave(b);
      await a.store.transferOwnership(a.g, a.of(b));
      await threeDays();
      await a.restart();
      expect(a.g.group!.handoff, isNotNull);
      b.wire.down = false;
      await until(() => b.store.online, 'back');
      await say(b, [a], 'back');
      await say(a, [b], 'welcome');
      await until(() => b.g.group!.isOwner, 'original handoff replayed');
      b.store.renameGroup(b.g, 'New title');
      await until(() => a.g.title == 'New title', 'new authority confirmed');
      expect(a.g.group!.handoff, isNull);
    },
  );

  test(
    'a stalled peer holds one part while another finishes a maximum file',
    () async {
      final a = await person('Alice'),
          b = await person('Bob'),
          c = await person('Charlie');
      for (final p in people) {
        p.store.files = Files(
          Directory('${dir.path}/${p.store.profile.name}'),
          p.account,
        );
      }
      await a.store.createGroup('Team');
      await enter(a, b);
      await enter(a, c);
      await all(people, 3);
      await say(c, [a, b], 'connected');
      await say(a, [b, c], 'ready');
      Wire.sizes.clear();
      largeControl = true;
      final peer = c.edge(a).id, slot = c.g.group!.me;
      a.wire.stuck = (id) => id == peer;
      final bytes = Uint8List(mediaLimit)..last = 17;
      expect(await a.store.sendDocument(a.g, 'report.bin', bytes), isTrue);
      final id = a.g.messages.last.id;
      await until(() => b.g.message(id) != null, 'Bob has the descriptor');
      expect(await b.store.files!.read(id, 19), bytes);
      expect(c.g.message(id), isNull);
      pending() => a.line.ratchets
          .pending(a.edge(c), peer)
          .where((p) => p.id.startsWith(id));
      final first = pending().single;
      expect(first.id, startsWith('$id-0@'));
      expect(a.line.nextPart(a.g.group!.me, slot, id), 0);
      await a.restart();
      expect(pending().single.sealed, first.sealed);
      a.wire.stuck = null;
      await until(() => c.g.message(id) != null, 'Charlie caught up');
      expect(await c.store.files!.read(id, 19), bytes);
      await until(() => a.g.message(id)!.sent, 'both accepted');
      expect(b.g.messages.where((m) => m.id == id), hasLength(1));
      await until(() => pending().isEmpty, 'descriptor retired');
    },
  );

  test('six distinct endpoints and no shared group delivery keys', () async {
    final a = await person('Rocket Raja'),
        b = await person('Two'),
        c = await person('Three');
    await befriend(a, b);
    await a.store.createGroup(
      'Team',
      as: (localId: 'saved-orb-mint~7', name: 'VK', face: 'orb-mint~7'),
    );
    await enter(a, b);
    await enter(a, c);
    await all(people, 3);
    await say(b, [a, c], 'private routes');
    await say(a, [b, c], 'same name', as: 'VK');
    expect(b.chat(a)!.name, 'Rocket Raja');
    for (final recipient in [b, c]) {
      expect(recipient.g.group!.owner!.name, 'VK');
      expect(recipient.g.group!.owner!.id, a.g.group!.me);
    }
    expect(a.edge(b).id, isNot(a.edge(c).id));
    final roster = jsonEncode(a.g.group!.list());
    final endpoints = <String>{}, keys = <String>{};
    for (final p in people) {
      final root = p.line.boxes.inGroup(p.g.id)!;
      expect(root.people, isEmpty);
      expect(root.offer, isNull);
      expect(p.wire.signed.where((e) => e.$1 == root.id), isEmpty);
      for (final q in people.where((q) => q != p)) {
        final edge = p.edge(q);
        expect(edge.people.keys.single, q.edge(p).id);
        expect(endpoints.add(edge.id), isTrue);
        expect(keys.add(base64Encode(edge.secret!)), isTrue);
        expect(roster, isNot(contains(edge.id)));
        expect(roster, isNot(contains(base64Encode(edge.secret!))));
        expect(p.line.boxes.of(q.chat(p)?.id ?? '')?.id, isNot(edge.id));
        expect(edge.id, isNot(p.g.group!.me));
        expect(edge.id, isNot(edge.applicant));
      }
    }
    expect(endpoints, hasLength(6));
    expect(a.g.group!.list().containsKey('s'), isFalse);
    await b.restart();
    expect(endpoints, contains(b.edge(c).id));
    await say(c, [a, b], 'after restart');
  });

  test(
    'a returning member authenticates the missing owner through the successor',
    () async {
      final a = await person('One'),
          b = await person('Two'),
          c = await person('Three');
      await a.store.createGroup('Team');
      await enter(a, b);
      await enter(a, c);
      await all(people, 3);
      await say(c, [a, b], 'before');
      await say(b, [a, c], 'before handoff');
      await quiet();
      await leave(c);
      await a.store.transferOwnership(a.g, a.of(b));
      await until(() => b.g.group!.isOwner, 'successor accepted the handoff');
      await until(() => a.g.group!.outbox.isEmpty, 'handoff stored');
      await leave(a);
      await threeDays();
      await b.restart();
      final record = b.g.group!.transfers.single;
      await c.line.onGroup(c.g.group!.me, b.g.group!.me, {
        'o': 'transfer',
        'transfer': {...record, 'next': c.g.group!.me},
      });
      expect(c.of(a).role, Role.owner);
      expect(c.g.group!.paused, isFalse);
      c.wire.down = false;
      await until(() => c.store.online, 'return');
      b.store.renameGroup(b.g, 'New name');
      await until(
        () => c.of(b).role == Role.owner && c.g.name == 'New name',
        'signed handoff and new snapshot recovered',
      );
      expect(a.store.online, isFalse);
      await c.restart();
      expect(c.of(b).role, Role.owner);
    },
  );

  test('the owner who missed a removal does not undo it', () async {
    final a = await person('Asha'), b = await person('Ravi');
    final c = await person('Meena'), r = await person('Rob');
    await a.store.createGroup('Trip');
    for (final p in [b, c, r]) {
      await enter(a, p);
    }
    await all([a, b, c, r], 4);
    await a.store.transferOwnership(a.g, a.of(b));
    await until(() => b.g.group!.isOwner, 'the owner');
    await all([a, b, c, r], 4);
    for (final p in [a, b, c, r]) {
      await say(p, [...people]..remove(p), 'from ${p.store.profile.name}');
    }
    final rob = r.g.group!.me, old = a.g.group!.removals;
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
      expect(p.g.group!.removals, greaterThan(old));
      expect(p.says.where((s) => s == 'Rob joined').length, lessThan(2));
    }
    expect(a.says, contains('Ravi removed Rob'));
    expect(r.has('hello Asha') || r.has('without Rob'), isFalse);
  });

  test('somebody who left stays out, also when the owner missed it, '
      'and phones do not go on about it', () async {
    final a = await person('Asha'), b = await person('Ravi');
    final c = await person('Meena');
    await a.store.createGroup('Trip');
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
    // The original signed departure can be relayed after mailbox expiry.
    await all([a, b], 2);
  });

  test('a phone that lost track is put right again', () async {
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await a.store.createGroup('Trip');
    await enter(a, b);
    await enter(a, c);
    await all([a, b, c], 3);
    // The news never came: mail is only kept for three days.
    final g = c.g.group!;
    g
      ..name = 'Missed a change'
      ..revision -= 1;
    g.nameRev = 0;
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
    await a.store.createGroup('Trip');
    final invite = Invite.parse((await a.store.privateGroupLink(a.g))!)!;
    await b.store.joinGroup(invite);
    await all([a, b], 2);
    await c.store.joinGroup(invite); // passed on
    await Future.delayed(const Duration(seconds: 1));
    expect(a.g.group!.people, hasLength(2));
    expect(c.g.group!.isIn, isFalse);
  });

  test('another key waits every week, and newcomers get the new one', () async {
    var now = DateTime.now();
    Mailboxes.clock = () => now;
    addTearDown(() {
      Mailboxes.clock = DateTime.now;
    });
    final a = await person('Asha');
    final b = await person('Ravi'), c = await person('Meena');
    await a.store.createGroup('Trip');
    await enter(a, b);
    await enter(a, c);
    await all([a, b, c], 3);
    final everyone = [a, b, c];
    for (final p in everyone) {
      await say(p, [...everyone]..remove(p), 'hi ${p.store.profile.name}');
    }
    Person target(Person p) => p == a ? b : a;
    Mailbox box(Person p) => p.edge(target(p));
    String print(Person on, Person of) =>
        base64Encode(on.edge(of).people.values.single.print!);
    String waits(Person p, [Person? on]) => base64Encode(
      Ratchet.fingerprint(p.edge(on ?? target(p)).offer!.public),
    );
    // Nothing happens within the week.
    now = now.add(const Duration(days: 6));
    final first = {for (final p in everyone) p: waits(p)};
    for (final p in everyone) {
      await p.store.expire();
    }
    await quiet();
    expect({for (final p in everyone) p: waits(p)}, first);

    // Ravi's phone has the scan from before, and it stays good.
    b.g.group!.compared = b.g.group!.everybody;
    now = now.add(const Duration(days: 2));
    for (final p in everyone) {
      await p.store.expire();
    }
    await until(
      () => everyone.every(
        (on) =>
            everyone.every((of) => on == of || print(on, of) == waits(of, on)),
      ),
      'everybody knows the new keys',
    );
    for (final p in everyone) {
      expect(waits(p), isNot(first[p]));
      expect(box(p).past, hasLength(1));
      expect(box(p).offerAt, now.millisecondsSinceEpoch);
    }
    expect({for (final p in everyone) p.g.group!.code}, hasLength(1));
    expect(b.g.group!.compared, b.g.group!.everybody);
    await say(b, [a, c], 'still fine');

    // Somebody new starts with the new ones.
    final d = await person('Divya');
    await enter(a, d);
    await all([a, b, c, d], 4);
    await say(d, [a, b, c], 'hello');
    await say(c, [a, b, d], 'welcome');
    await quiet();
    certain([a, b, c, d]);

    // The old ones go after four days, also from what is saved.
    now = now.add(const Duration(days: 4, hours: 1));
    await b.store.expire();
    await until(() => box(b).past.isEmpty, 'the old key is gone');
    await b.restart();
    watch(b);
    expect(box(b).past, isEmpty);
    expect(waits(b), print(a, b));

    // The admin was away when Ravi's key changed. Whoever comes in then has the
    // old one, and asks once the admin knows better.
    now = now.add(const Duration(days: 5));
    await leave(a);
    await b.store.expire();
    await until(() => print(c, b) == waits(b, c), 'Meena knows');
    expect(print(a, b), isNot(waits(b)));
    a.wire.down = false;
    await until(() => a.store.online, 'back');
    final e = await person('Esha');
    await enter(a, e);
    await all([a, b, c, d, e], 5);
    await say(e, [a, b, c, d], 'made it');
    await say(b, [a, c, d, e], 'good');
    await until(() => print(e, b) == waits(b, e), 'Esha has the new one');
    await quiet();
    certain([a, b, c, d, e]);
  });

  test('what was started with the key from before still opens', () async {
    var now = DateTime.now();
    Mailboxes.clock = () => now;
    addTearDown(() {
      Mailboxes.clock = DateTime.now;
    });
    final a = await person('Asha'), b = await person('Ravi');
    await a.store.createGroup('Trip');
    await enter(a, b);
    await all([a, b], 2);
    await say(b, [a], 'here');
    // Ravi's phone is off. Meena comes in and starts with Ravi's key.
    await leave(b);
    final c = await person('Meena');
    await enter(a, c);
    await all([a, c], 3);
    c.store.send(c.g, MsgKind.text, 'hello Ravi');
    expect(c.g.messages.last.sent, isFalse);
    // It is the first thing that phone does, before any mail comes.
    now = now.add(const Duration(days: 8));
    final box = b.edge(a);
    expect(box.renew(now.millisecondsSinceEpoch), isTrue);
    await b.line.boxes.save(box);
    b.wire.down = false;
    await until(() => b.has('hello Ravi'), 'opened with the old key');
    await all([a, b, c], 3);
    await say(b, [a, c], 'hello Meena');
    await quiet();
    certain([a, b, c]);
  });
}
