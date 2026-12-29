// What a phone notices when somebody holds messages back, takes a place, or
// writes different things to different people. Real server, port 5323.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/groups.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/letterbox.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/ratchet.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/core/xmpp.dart';

import 'people.dart';

void main() {
  late Process server;
  late Directory dir;
  final people = <Person>[];

  setUp(() async {
    Person.port = 5323;
    Store.missingAfter = const Duration(milliseconds: 300);
    Store.agreeWithin = Duration.zero;
    XmppTransport.grace = const Duration(milliseconds: 600);
    dir = Directory.systemTemp.createTempSync('nudge-missing');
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

  Future<(Person, Person)> friends() async {
    final a = await person('Asha'), b = await person('Ravi');
    b.store.addFriend((await a.store.newInvite())!);
    await until(() => a.chat(b) != null, 'request');
    a.store.accept(a.chat(b)!);
    await until(() => b.chat(a)!.name != newFriend, 'accepted');
    return (a, b);
  }

  List<String> lines(Chat c) => [
    for (final m in c.messages)
      if (m.kind == MsgKind.event) m.body,
  ];
  Future<void> say(Person from, Chat c, String text, [Chat? to]) async {
    from.store.send(c, MsgKind.text, text);
    final m = c.messages.last;
    await until(() => m.sent, '$text is stored');
    if (to == null) return;
    await until(() => to.messages.any((m) => m.body == text), text);
  }

  Future<void> quiet([int ms = 900]) =>
      Future.delayed(Duration(milliseconds: ms));

  test('a message that the server threw away is noticed', () async {
    final (a, b) = await friends();
    final ab = a.chat(b)!, ba = b.chat(a)!;
    await say(a, ab, 'one', ba);
    await say(b, ba, 'two', ab);
    await say(a, ab, 'three', ba);
    await quiet();
    expect(lines(ab) + lines(ba), isEmpty);
    a.wire.swallow = (_) => true;
    await say(a, ab, 'lost');
    a.wire.swallow = null;
    await say(a, ab, 'four', ba);
    await until(() => lines(ba).isNotEmpty, 'the gap');
    expect(lines(ba), ['A message from Asha may be missing here']);
    final at = ba.messages.indexWhere((m) => m.kind == MsgKind.event);
    expect(ba.messages[at + 1].body, 'four');
    // Said once, also after a restart.
    await say(a, ab, 'five', ba);
    await b.restart();
    await a.restart();
    await say(a, ab, 'six', ba);
    await quiet();
    expect(lines(ba), hasLength(1));
    expect(lines(ab), isEmpty);
    expect((ab.unfit, ba.unfit), (0, 0));
    // Deleting is not losing.
    await a.store.deleteForBoth(ab, [ab.messages.last]);
    await say(a, ab, 'seven', ba);
    // Neither is a bad connection.
    a.wire.lose = 2;
    for (var i = 0; i < 5; i++) {
      a.store.send(ab, MsgKind.text, 'fast $i');
      b.store.send(ba, MsgKind.text, 'quick $i');
    }
    await a.wire.cut();
    a.store.send(ab, MsgKind.text, 'while away');
    a.wire.down = false;
    await until(() => ba.messages.any((m) => m.body == 'while away'), 'back');
    await until(() => ab.messages.any((m) => m.body == 'quick 4'), 'as well');
    await quiet();
    expect(lines(ba), hasLength(1));
    expect(lines(ab), isEmpty);
    expect((ab.unfit, ba.unfit), (0, 0));
  });

  test('what comes late takes the line away again', () async {
    final (a, b) = await friends();
    final ab = a.chat(b)!, ba = b.chat(a)!;
    await say(a, ab, 'one', ba);
    final late = Message(MsgKind.text, 'late', mine: true);
    final next = Message(MsgKind.text, 'next', mine: true);
    a.line.send(ab.id, next, 'Asha', '', before: late.id);
    await until(() => lines(ba).isNotEmpty, 'the gap');
    a.line.send(ab.id, late, 'Asha', '');
    await until(() => ba.messages.any((m) => m.body == 'late'), 'late');
    expect(lines(ba), isEmpty);
    expect(ba.missing, isEmpty);
    final again = Chat.fromJson(
      jsonDecode(
        jsonEncode(
          (ba
                ..missing['x' * 32] = (0, 'y')
                ..unfit = 2)
              .toJson(),
        ),
      ),
    );
    expect(again.missing, {'x' * 32: (0, 'y')});
    expect((again.sentLast, again.broken), (ba.sentLast, true));
  });

  test('old mail that comes again is no alarm', () async {
    final (a, b) = await friends();
    final ab = a.chat(b)!, ba = b.chat(a)!;
    for (var i = 0; i < 4; i++) {
      await say(a, ab, 'to $i', ba);
      await say(b, ba, 'fro $i', ab);
    }
    await quiet();
    for (final mail in b.wire.got.toList()) {
      b.wire.again(mail);
    }
    await say(a, ab, 'still here', ba);
    await quiet();
    expect(ba.unfit, 0);
    expect(lines(ba), isEmpty);
  });

  test('both sides notice when somebody with a copy writes', () async {
    final (a, b) = await friends();
    final ab = a.chat(b)!, ba = b.chat(a)!;
    // Otherwise a receipt of the real phone is faster than the thief.
    for (final p in [a, b]) {
      p.store.saveProfile(
        (p) => p
          ..shareSeen = false
          ..shareDelivered = false,
      );
    }
    await say(a, ab, 'one', ba);
    await say(b, ba, 'two', ab);
    await say(a, ab, 'three', ba);
    await quiet();
    // Everything Asha's phone has for this chat, at this moment.
    final box = a.boxes.firstWhere((x) => x.people.containsKey(ab.id));
    final copy = Ratchet.load(
      box.account,
      ab.id,
      jsonDecode(jsonEncode(a.line.ratchets.of(box, ab.id).now!.toJson())),
    );
    final post = Letterbox(Uri.parse('ws://127.0.0.1:${Person.port}/ws'));
    addTearDown(post.close);
    final door = Uint8List.fromList(
      base64Url.decode(base64Url.normalize(box.keyFor(ab.id))),
    );
    Future<void> thief(String text) async {
      final words = Envelope.encode(
        Message(MsgKind.text, text, mine: true),
        'Asha',
        '',
        before: ab.sentLast,
      );
      final code = await post.post(
        ab.id,
        box.people[ab.id]!.door!,
        '${newId()}${newId()}',
        box.account.sealFor(
          box.people[ab.id]!.card!,
          copy.close([...door, ...words]),
        ),
        patience: const Duration(seconds: 5),
      );
      expect(code, 204);
      await until(() => ba.messages.any((m) => m.body == text), text);
    }

    // One message at the same place in the chain: the real one is lost, and
    // that shows with the next.
    await thief('I am Asha');
    await say(a, ab, 'no, I am');
    await say(a, ab, 'do you hear me?', ba);
    await until(() => lines(ba).isNotEmpty, 'the gap');
    expect(ba.messages.any((m) => m.body == 'no, I am'), isFalse);
    // Now the thief reads the answer as well, and is the first to go on.
    await say(b, ba, 'who is there?', ab);
    final mail = a.wire.got.last.$2;
    final cipher = base64Decode(
      RegExp(r'>([A-Za-z0-9+/=]{1000,})<').firstMatch(mail)![1]!,
    );
    expect(copy.open(box.account.unseal(cipher)!), isNotNull);
    await thief('me, Asha');
    expect(ba.broken, isFalse);
    await say(a, ab, 'I am the real one');
    await say(a, ab, 'are you there?');
    await until(() => ba.broken, 'Ravi notices');
    await say(b, ba, 'what is going on?');
    await say(b, ba, 'hello?');
    await until(() => ab.broken, 'Asha notices');
    expect(ba.messages.any((m) => m.body == 'I am the real one'), isFalse);
    b.store.trustAgain(ba);
    expect(ba.broken, isFalse);
    // A new link is a new start.
    b.store.addFriend((await a.store.newInvite())!);
    await until(
      () => a.store.visibleChats.any((c) => c.request),
      'a new request',
    );
  });

  test('members notice when one writes different things', () async {
    final a = await person('Asha'), b = await person('Ravi');
    final c = await person('Meena');
    Chat g(Person p) => p.store.friends.firstWhere((c) => c.group != null);
    await a.store.createGroup('Trip', []);
    for (final p in [b, c]) {
      await p.store.joinGroup(Invite.parse((await a.store.groupLink(g(a)))!)!);
    }
    await until(
      () =>
          {for (final p in people) g(p).group!.stamp}.length == 1 &&
          g(c).group!.people.length == 3,
      'three',
    );
    Future<void> everybody(Person from, String text) async {
      from.store.send(g(from), MsgKind.text, text);
      await until(
        () => people.every((p) => g(p).messages.any((m) => m.body == text)),
        text,
      );
    }

    for (final p in people) {
      await everybody(p, 'hello from ${p.store.profile.name}');
    }
    await quiet(1500);
    for (final p in people) {
      await everybody(p, 'and again ${p.store.profile.name}');
    }
    await quiet();
    bool odd(String l) => l.contains('something else') || l.contains('missing');
    for (final p in people) {
      expect(lines(g(p)).where(odd), isEmpty);
      expect(g(p).group!.shared, isNotEmpty);
      expect(g(p).missing, isEmpty);
    }

    // Ravi's app is changed.
    final me = g(b).group!.me, id = groupMessageId(me);
    String to(Person p) => g(p).group!.me;
    void send(Person p, String text, [String? as]) => b.line.sendRaw(
      me,
      to(p),
      'x@${newId()}',
      () => Envelope.encode(
        Message(MsgKind.text, text, mine: true, id: as ?? id),
        'Ravi',
        '',
        stamp: g(b).group!.stamp,
      ),
    );
    send(a, 'We meet at 6');
    send(c, 'We meet at 8');
    await until(
      () => g(a).messages.any((m) => m.body.endsWith('at 6')),
      'the first one',
    );
    await until(
      () => g(c).messages.any((m) => m.body.endsWith('at 8')),
      'the other one',
    );
    expect(lines(g(a)).where(odd), isEmpty);
    await everybody(c, 'see you');
    await until(() => lines(g(a)).any(odd), 'Asha is told');
    expect(
      lines(g(a)).last,
      'Ravi wrote something else to you than to Meena, or Meena says so. '
      'One of them may have a changed app.',
    );
    await everybody(a, 'when?');
    await until(() => lines(g(c)).any(odd), 'Meena is told');
    await everybody(c, 'at 8');
    await quiet();
    expect(lines(g(a)).where(odd), hasLength(1));
    expect(lines(g(b)).where(odd), isEmpty);

    // Something only one of them gets is noticed too, but later.
    final only = groupMessageId(me);
    send(c, 'only for Meena', only);
    await until(
      () => g(c).messages.any((m) => m.body == 'only for Meena'),
      'only there',
    );
    await everybody(c, 'what?');
    await until(() => g(a).missing.containsKey(only), 'noted');
    expect(lines(g(a)).where(odd), hasLength(1));
    g(a).missing[only] = (1, '');
    await a.store.expire();
    expect(
      lines(g(a)).last,
      'Others got a message from Ravi that has not reached you',
    );

    // Whoever comes later is not told of what was before.
    final d = await person('Divya');
    await d.store.joinGroup(Invite.parse((await a.store.groupLink(g(a)))!)!);
    await until(
      () => people.every((p) => g(p).group!.people.length == 4),
      'four',
    );
    for (final p in people) {
      await everybody(p, 'four of us, ${p.store.profile.name}');
    }
    await quiet();
    expect(g(d).missing, isEmpty);
    expect(lines(g(d)).where(odd), isEmpty);
  });
}
