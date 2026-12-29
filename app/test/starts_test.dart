// How two phones begin, and what somebody can do who has broken Ed25519, or
// who runs the server. Server on port 5303.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/dsa.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/letterbox.dart';
import 'package:nudge/core/mailbox.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/ratchet.dart';
import 'package:nudge/core/ratchets.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/core/xmpp.dart';

import 'people.dart';
import 'store_kit.dart';

extension on Person {
  Chat get g => store.friends.singleWhere((c) => c.group != null);
  Mailbox box(Person p) => line.boxes.pair(g.id, p.g.group!.me)!;
  Talk with_(Person p) => line.ratchets.of(box(p), p.box(this).id);
  List<String> said(Chat c) => [
    for (final m in c.messages)
      if (m.kind == MsgKind.text) m.body,
  ];
}

void main() {
  test('signatures are those of another library, bit for bit', () async {
    // The server's one, which other people wrote.
    final seeds = [for (var i = 0; i < 25; i++) na.randombytes.buf(32)];
    final random = [for (var i = 0; i < 25; i++) na.randombytes.buf(32)];
    final words = [for (var i = 0; i < 25; i++) na.randombytes.buf(i * i)];
    final r = Process.runSync('node', [
      '--input-type=module',
      '-e',
      '''
import { ml_dsa65 as dsa } from '@noble/post-quantum/ml-dsa.js';
const b = (s) => new Uint8Array(Buffer.from(s, 'base64'));
console.log(JSON.stringify(JSON.parse(process.argv[1]).map(([s, r, m]) => {
  const k = dsa.keygen(b(s));
  return [k.publicKey, dsa.sign(b(m), k.secretKey, { extraEntropy: b(r) })]
    .map((x) => Buffer.from(x).toString('base64'));
})));''',
      jsonEncode([
        for (var i = 0; i < 25; i++)
          [seeds[i], random[i], words[i]].map(base64Encode).toList(),
      ]),
    ], workingDirectory: '../server');
    final theirs = jsonDecode('${r.stdout}') as List;
    for (var i = 0; i < 25; i++) {
      final key = Dsa.public(seeds[i]);
      final sig = Dsa.sign(seeds[i], random[i], words[i]);
      expect([base64Encode(key), base64Encode(sig)], theirs[i]);
      expect(Dsa.good(key, words[i], sig), isTrue);
      for (final at in [0, 31, 32, 2000, 3308]) {
        final bad = Uint8List.fromList(sig)..[at] ^= 1;
        expect(Dsa.good(key, words[i], bad), isFalse);
      }
      expect(Dsa.good(key, [...words[i], 0], sig), isFalse);
    }
  });

  group('on a real server', () {
    late Process server;
    late Directory dir;
    final people = <Person>[];
    final (grace, manners, check, quiet) = (
      XmppTransport.grace,
      XmppTransport.manners,
      XmppTransport.checkTime,
      XmppTransport.quietAfter,
    );

    setUp(() async {
      Person.port = int.parse(Platform.environment['TEST_PORT'] ?? '5303');
      Store.agreeWithin = Duration.zero;
      XmppTransport.grace = const Duration(milliseconds: 600);
      dir = Directory.systemTemp.createTempSync('nudge-starts');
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
      Wire.sizes.clear();
      XmppTransport.grace = grace;
      XmppTransport.manners = manners;
      XmppTransport.checkTime = check;
      XmppTransport.quietAfter = quiet;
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

    Future<void> enter(Person admin, Person p) async {
      final link = await admin.store.groupLink(admin.g, review: false);
      await p.store.joinGroup(Invite.parse(link!)!);
    }

    Future<void> all(List<Person> who, int n) => until(
      () =>
          who.every((p) => p.g.group!.isIn && p.g.group!.people.length == n) &&
          {for (final p in who) p.g.group!.stamp}.length == 1,
      '$n members on every phone',
    );

    Future<void> settled(Person a, Person b) => until(() {
      final x = a.with_(b), y = b.with_(a);
      return x.now != null &&
          y.now != null &&
          listEquals(x.now!.start, y.now!.start);
    }, 'both use the same start');

    /// b and c are in the group and have never spoken, as c was offline, or
    /// the wire between them was cut.
    Future<(Person a, Person b, Person c)> strangers() async {
      final a = await person('Asha');
      await a.store.createGroup('Trip', []);
      final b = await person('Ravi'), c = await person('Meena');
      await enter(a, b);
      await all([a, b], 2);
      // Neither can write to the other yet.
      b.wire.stuck = (to) => !a.boxes.any((x) => x.id == to);
      c.wire.stuck = b.wire.stuck;
      await enter(a, c);
      await until(() => c.store.friends.isNotEmpty && c.g.group!.isIn, 'in');
      await all([a, b, c], 3);
      await until(
        () =>
            b.line.paired(b.g.id, c.g.group!.me) &&
            c.line.paired(c.g.id, b.g.group!.me),
        'pair introductions',
      );
      return (a, b, c);
    }

    void free(Iterable<Person> who) {
      for (final p in who) {
        p.wire.stuck = null;
      }
    }

    test(
      'both start at the same moment, and nothing is lost or twice',
      () async {
        XmppTransport.manners = Duration.zero;
        final (_, b, c) = await strangers();
        b.store.send(b.g, MsgKind.text, 'from b');
        c.store.send(c.g, MsgKind.text, 'from c');
        await until(
          () => b.with_(c).mine != null && c.with_(b).mine != null,
          'both have started',
        );
        free([b, c]);
        await settled(b, c);
        await until(
          () => [b, c].every((p) => p.said(p.g).toSet().length == 2),
          'both messages on both phones',
        );
        await until(
          () => [b, c].every((p) => p.g.messages.every((m) => m.doubt == null)),
          'no doubt is left',
        );
        for (var i = 0; i < 3; i++) {
          b.store.send(b.g, MsgKind.text, 'b$i');
          c.store.send(c.g, MsgKind.text, 'c$i');
          await b.restart();
        }
        await until(
          () => [b, c].every((p) => p.said(p.g).toSet().length == 8),
          'all the others',
        );
        for (final p in [b, c]) {
          expect(p.said(p.g), hasLength(8), reason: 'each of them once');
          expect(p.g.messages.where((m) => m.mine && !m.sent), isEmpty);
        }
        await settled(b, c);
        // The smaller ID made the one that stays.
        final smaller = b.box(c).id.compareTo(c.box(b).id) < 0 ? b : c;
        final talk = b.with_(c);
        expect(talk.now!.startedHere, smaller == b);
        expect(talk.inDoubt, isEmpty);
      },
    );

    test('false starts change nothing, however many there are', () async {
      XmppTransport.checkTime = const Duration(seconds: 1);
      final (_, b, c) = await strangers();
      // Somebody has the opening secret for this pair, and the Ed25519 key of Ravi.
      final his = b.box(c), hers = c.box(b), eve = Person().account;
      final post = Letterbox(Uri.parse('ws://127.0.0.1:${Person.port}/ws'));
      addTearDown(post.close);
      final offer = Ratchet.offered(
        hers.account,
        hers.offer!.public,
        hers.secret!,
      );
      for (var i = 0; i < 9; i++) {
        final fake = Ratchet.answer(
          Thief(his.account, his.account.checkKey, opens: eve),
          hers.account.card,
          offer,
          print: Ratchet.fingerprint(hers.offer!.public),
          secret: hers.secret!,
        )!;
        expect(
          await post.post(
            hers.id,
            b.box(c).people[hers.id]!.door!,
            '$i'.padLeft(64, '0'),
            eve.sealFor(
              hers.account.card,
              // A door of the thief's, so that answers go nowhere.
              fake.close([
                ...List.filled(16, i),
                ...Envelope.encode(
                  Message(MsgKind.text, 'fake $i', mine: true),
                  'Ravi',
                  '',
                ),
              ]),
            ),
            patience: const Duration(seconds: 5),
          ),
          204,
        );
      }
      await until(() => c.with_(b).inDoubt.length == 4, 'no more than four');
      expect(c.with_(b).now, isNull);
      expect(
        c.g.messages.where((m) => m.body.startsWith('fake')),
        isEmpty,
        reason: 'under an ID that is not from him',
      );
      // Now the real ones.
      free([b, c]);
      b.store.send(b.g, MsgKind.text, 'it is me');
      c.store.send(c.g, MsgKind.text, 'who else');
      await settled(b, c);
      await until(() => c.said(c.g).contains('it is me'), 'his word');
      await until(() => b.said(b.g).contains('who else'), 'her word');
      await until(
        () => c.g.messages.every((m) => m.doubt == null),
        'and certain',
      );
      await c.restart();
      b.store.send(b.g, MsgKind.text, 'again');
      await until(() => c.said(c.g).contains('again'), 'after a restart');
    });

    test('a server that offers another card gets nobody', () async {
      final a = await person('Asha'), link = await a.link();
      final eve = Person().account;
      final box = a.boxes.singleWhere((x) => x.id == link.id);
      final offer = box.offer!.public;
      final locks = Ratchet.offered(box.account, offer, link.secret);
      expect(locks, hasLength(1328));
      for (final (i, bad) in [
        // The card of somebody else, locked with the right secret.
        Ratchet.offered(eve, offer, link.secret),
        // Its own key in front of the right card.
        [...Ratchet.invitation(eve).public, ...locks.sublist(1216)],
        // Damaged.
        [...locks.sublist(0, 1327), locks.last ^ 1],
      ].indexed) {
        final b = await person('Ravi $i');
        b.wire.swap = bad;
        final c = b.store.addFriend(link)!;
        await until(
          () => c.messages.any((m) => m.body.contains('no longer works')),
          'told',
        );
        expect(b.line.settled(c.id), isFalse);
        expect(
          b.wire.unsigned.every((h) => h.value('x-nudge-mid') == null),
          isTrue,
          reason: 'nothing was sent',
        );
      }
      expect(a.store.friends, isEmpty);
      final b = await person('Ravi');
      b.store.addFriend(link);
      await until(() => a.chat(b) != null, 'the real one works');
    });

    test(
      'whoever made a link says nothing before it is certain who came',
      () async {
        final a = await person('Asha'), b = await person('Ravi');
        b.store.addFriend(await a.link());
        await until(() => a.chat(b) != null, 'request');
        final told = <int>[];
        a.line.said = (_, plain) => told.add(plain.length);
        // His phone goes away before it can answer the check.
        await b.wire.cut();
        a.store.accept(a.chat(b)!);
        a.store.send(a.chat(b)!, MsgKind.text, 'only for Ravi');
        await Future.delayed(const Duration(seconds: 2));
        expect(told, isNotEmpty);
        expect(told.toSet(), {0}, reason: 'checks have no words in them');
        expect(a.chat(b)!.messages.last.sent, isFalse);
        b.wire.down = false;
        await until(
          () => b.said(b.chat(a)!).contains('only for Ravi'),
          'as soon as he is there',
        );
      },
    );

    group('somebody who only reads', () {
      setUp(() {
        XmppTransport.quietAfter = const Duration(milliseconds: 200);
      });
      Future<void> renews(
        Person from,
        Person to,
        Future<void> Function() say,
        Ratchet Function() his,
      ) async {
        await say();
        // Whatever was on its way at first, like the list, which is longer.
        await Future.delayed(const Duration(seconds: 2));
        Wire.sizes.clear();
        final sent = to.line.effort.sent;
        String root() => his().toJson()['root'] as String;
        final before = root();
        await say();
        await until(() => to.line.effort.sent > sent, 'a quiet answer');
        await say();
        expect(root(), isNot(before));
        // One for each time that something came, and no answers to answers.
        await Future.delayed(const Duration(seconds: 2));
        final now = to.line.effort.sent, there = from.line.effort.sent;
        await Future.delayed(const Duration(seconds: 2));
        expect((to.line.effort.sent, from.line.effort.sent), (now, there));
      }

      test('in a group', () async {
        final a = await person('Asha');
        await a.store.createGroup('Trip', []);
        final b = await person('Ravi');
        await enter(a, b);
        await all([a, b], 2);
        var i = 0;
        await renews(a, b, () async {
          a.store.send(a.g, MsgKind.text, 'word ${++i}');
          await until(() => b.said(b.g).contains('word $i'), 'word $i');
        }, () => a.with_(b).now!);
        expect(Wire.sizes.toSet(), {4096});
      });

      test('with "delivered" switched off', () async {
        final a = await person('Asha'), b = await person('Ravi');
        b.store.addFriend(await a.link());
        await until(() => a.chat(b) != null, 'request');
        a.store.accept(a.chat(b)!);
        await until(() => b.chat(a)!.name != newFriend, 'accepted');
        for (final p in [a, b]) {
          p.store.saveProfile((p) => p..activity.clear());
        }
        var i = 0;
        await renews(
          a,
          b,
          () async {
            a.store.send(a.chat(b)!, MsgKind.text, 'word ${++i}');
            await until(
              () => b.said(b.chat(a)!).contains('word $i'),
              'word $i',
            );
          },
          () {
            final box = a.boxes.singleWhere(
              (x) => x.people.containsKey(a.chat(b)!.id),
            );
            return a.line.ratchets.of(box, a.chat(b)!.id).now!;
          },
        );
        expect(
          a.chat(b)!.messages.any((m) => m.delivered && m.body == 'word 2'),
          isFalse,
          reason: 'nobody is told that it came',
        );
      });
    });
  });
}
