// Disappearing messages: when they go, and that nothing of them stays.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/ageing.dart';
import 'package:nudge/core/chat_log.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/core/vault.dart';
import 'package:nudge/core/xmpp.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'people.dart';

const minute = 60000, hour = 60 * minute, day = 24 * hour;
const dots = [0, 1, 2, 5];

class Line extends ChatTransport {
  final notes = <Note>[], sent = <Message>[];
  @override
  void start() => online.value = true;
  @override
  void send(String to, Message m, String name, String face, {String? before}) =>
      sent.add(m);
  @override
  void sendNote(String to, Note n) => notes.add(n);
  @override
  void sendPart(String to, Part p) {}
  @override
  void wake() {}
  @override
  void dispose() {}
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // The real network, for the phones at the end.
  HttpOverrides.global = null;

  /// The phone's clocks: starts, milliseconds since, and the date it shows.
  var boot = 1, up = 0, shown = 0;
  void pass(int ms) {
    up += ms;
    shown += ms;
  }

  setUp(() {
    (boot, up, shown) = (1, hour, DateTime.now().millisecondsSinceEpoch);
    Ageing.clock = () async => (boot, up);
    Ageing.date = () => DateTime.fromMillisecondsSinceEpoch(shown);
    Vault.ops = 1;
    Vault.mem = 8192;
  });
  tearDown(() {
    Ageing.date = DateTime.now;
  });

  group('the clock', () {
    late Ageing clock;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      clock = Ageing(await SharedPreferences.getInstance());
    });

    test('another date changes nothing while the phone runs', () async {
      final from = await clock.tick();
      shown -= 400 * day;
      pass(hour);
      expect(await clock.tick() - from, hour);
      shown += 900 * day;
      pass(hour);
      expect(await clock.tick() - from, 2 * hour);
    });

    test('the time the phone was off counts by the date', () async {
      final from = await clock.tick();
      (boot, up) = (2, 5 * minute);
      shown += 2 * day;
      expect(await clock.tick() - from, 2 * day);
      // Off again, and the date was set back: at least what it ran since.
      (boot, up) = (3, 5 * minute);
      shown -= 50 * day;
      expect(await clock.tick() - from, 2 * day + 5 * minute);
    });

    test('it goes on after the app was closed', () async {
      final from = await clock.tick();
      await clock.save();
      pass(3 * hour);
      final again = Ageing(await SharedPreferences.getInstance());
      expect(await again.tick() - from, 3 * hour);
    });
  });

  group('on one phone', () {
    late Directory dir;
    late Account me;
    late Line line;
    Store? running;
    final open = <ChatLog>[];
    final friend = Account.fromSeed(na, na.randombytes.buf(32)).id;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('nudge-ageing');
      me = Account.fromSeed(
        na,
        na.randombytes.buf(32),
        hidden: na.randombytes.buf(32),
        media: na.randombytes.buf(32),
      );
      SharedPreferences.setMockInitialValues({});
    });
    tearDown(() async {
      await running?.settled();
      running = null;
      for (final l in open) {
        await l.close();
      }
      open.clear();
      dir.deleteSync(recursive: true);
    });

    Future<Store> start() async {
      await running?.settled();
      for (final l in open) {
        await l.close();
      }
      open.clear();
      final log = await ChatLog.open(Directory('${dir.path}/chats'), me);
      open.add(log);
      line = Line();
      final s = running =
          Store(
              await SharedPreferences.getInstance(),
              me,
              log: log,
              transport: line,
            )
            ..files = Files(dir, me)
            ..sounds.enabled = false;
      await s.expire(); // as main does, before anything is shown
      return s;
    }

    Future<void> hear(String text, {int? life = 24, String? reply}) =>
        line.onMessage(
          Envelope(
            friend,
            'Ravi',
            Message(MsgKind.text, text, mine: false, life: life, reply: reply),
          ),
        );
    List<String> texts(Store s) => [
      for (final m in s.friends.single.messages)
        if (!m.isLine) m.body,
    ];

    /// Whether anything on the disk still has [text] in it.
    Future<bool> onDisk(Store s, String text) async {
      await s.settled();
      final all = StringBuffer();
      for (final f in dir.listSync(recursive: true).whereType<File>()) {
        final data = f.readAsBytesSync();
        // Every record of the log, also those that no longer count.
        for (var at = 4; at + 4 < data.length;) {
          final n = ByteData.sublistView(data).getUint32(at);
          if (at + 4 + n > data.length) break;
          try {
            all.write(
              utf8.decode(
                me.openRecord(Uint8List.sublistView(data, at + 4, at + 4 + n)),
              ),
            );
          } catch (_) {}
          at += 4 + n;
        }
      }
      expect('$all', contains(friend), reason: 'the log can be read');
      return '$all'.contains(text);
    }

    test('what arrived goes a day later, and out of the file', () async {
      final s = await start();
      await hear('kakka kuruvi');
      s.accept(s.friends.single);
      expect(s.friends.single.unread, 1);
      expect(await onDisk(s, 'kakka'), isTrue);
      pass(day - minute);
      await s.expire();
      expect(texts(s), ['kakka kuruvi']);
      pass(minute);
      await s.expire();
      expect(texts(s), isEmpty);
      expect(s.friends.single.unread, 0);
      expect(await onDisk(s, 'kakka'), isFalse);
      // The same letter once more is not shown again.
      expect(s.friends.single.seen, hasLength(1));
    });

    test('also when the app was closed all that time', () async {
      var s = await start();
      await hear('kakka kuruvi');
      s.accept(s.friends.single);
      s = await start();
      expect(texts(s), ['kakka kuruvi']);
      pass(2 * day);
      s = await start();
      expect(texts(s), isEmpty);
      expect(await onDisk(s, 'kakka'), isFalse);
    });

    test('yours goes a day after it was sent, "delivered" or not', () async {
      final s = await start();
      await hear('hi');
      final c = s.friends.single;
      s
        ..accept(c)
        ..send(c, MsgKind.text, 'one')
        ..send(c, MsgKind.text, 'two');
      expect(line.sent.map((m) => m.life), [24, 24]);
      final [one, two] = line.sent;
      line.onStored(one.id);
      line.onStored(two.id);
      pass(20 * hour);
      await line.onNote(Note(NoteKind.delivered, newId(), one.id, friend));
      pass(3 * hour);
      await s.expire();
      expect(texts(s), ['hi', 'one', 'two']);
      pass(hour);
      await s.expire();
      expect(texts(s), isEmpty, reason: 'the receipt did not start it anew');
      expect(await onDisk(s, 'two'), isFalse);
    });

    test('what never left stays until it does, also after a restart', () async {
      var s = await start();
      await hear('hi');
      s
        ..accept(s.friends.single)
        ..send(s.friends.single, MsgKind.text, 'no signal');
      pass(10 * day);
      await s.expire();
      expect(texts(s), ['no signal']);
      s = await start();
      expect(texts(s), ['no signal']);
      final m = s.friends.single.messages.last;
      expect((m.sent, m.ends), (false, null));
      line.onStored(m.id);
      pass(23 * hour);
      await s.expire();
      expect(texts(s), ['no signal']);
      pass(hour);
      await s.expire();
      expect(texts(s), isEmpty);
    });

    test('2.0.1 gave unsent ones an end: they wait as well', () async {
      final s = await start();
      await hear('hi');
      final c = s.friends.single;
      s
        ..accept(c)
        ..send(c, MsgKind.text, 'old');
      final m = c.messages.last..ends = shown + 4 * day;
      pass(6 * day);
      await s.expire();
      expect(texts(s), ['old']);
      line.onStored(m.id);
      await s.expire();
      expect(texts(s), isEmpty, reason: 'its time was over long ago');
    });

    test('kept ones stay, and a change counts from then on', () async {
      final s = await start();
      await hear('hi');
      final c = s.friends.single;
      s
        ..accept(c)
        ..setLife(c, 0)
        ..send(c, MsgKind.text, 'for ever')
        ..setLife(c, 168)
        ..send(c, MsgKind.text, 'a week');
      expect(line.sent.map((m) => m.life), [null, 168]);
      expect(
        [
          for (final m in c.messages)
            if (m.kind == MsgKind.event) m.body,
        ],
        [
          'You turned off disappearing messages',
          'You set messages to disappear after 7 days',
        ],
      );
      await line.onNote(
        Note(NoteKind.delivered, newId(), line.sent.last.id, friend),
      );
      pass(2 * day);
      await s.expire();
      // The first one has not left yet.
      expect(texts(s), ['a week', 'for ever']);
      pass(5 * day);
      await s.expire();
      expect(texts(s), ['for ever']);
      pass(900 * day);
      await s.expire();
      expect(texts(s), ['for ever']);
      s.setLife(c, 5); // no such choice
      expect(c.life, 168);
    });

    test('voice messages take their file along', () async {
      final s = await start();
      await hear('hi');
      final c = s.friends.single;
      s.accept(c);
      await s.sendVoice(
        c,
        List.filled(5000, 7),
        const Duration(seconds: 2),
        List.filled(34, 3),
      );
      final (file, _) = c.messages.last.file!;
      Iterable<String> found() =>
          [for (final f in dir.listSync(recursive: true)) f.path]
              .where((p) => p.contains(file));
      expect(found(), isNotEmpty);
      line.onStored(c.messages.last.id);
      pass(day);
      await s.expire();
      await s.settled();
      await Future.delayed(const Duration(milliseconds: 100));
      expect(c.messages.where((m) => !m.isLine), isEmpty);
      expect(found(), isEmpty);
    });

    test('an answer does not keep what it answers', () async {
      final s = await start();
      await hear('the secret');
      final c = s.friends.single;
      s.accept(c);
      final first = c.messages.last;
      pass(12 * hour);
      await hear('yes', reply: first.id);
      pass(12 * hour);
      await s.expire();
      expect(texts(s), ['yes']);
      expect(c.message(first.id), isNull);
      expect(await onDisk(s, 'the secret'), isFalse);
    });

    test('a locked chat counts from when it came, not from opening', () async {
      final s = await start();
      await hear('hi', life: null);
      final c = s.friends.single;
      s.accept(c);
      await s.setPattern(dots);
      s.setHidden(c, true);
      await s.lock();
      await s.settled();
      await hear('old');
      pass(23 * hour);
      await hear('new');
      pass(2 * hour);
      await s.expire();
      expect(await s.unlock(dots), isTrue);
      expect(texts(s), ['hi', 'new']);
      expect(s.friends.single.unread, 2, reason: 'neither was opened');
      pass(day);
      await s.expire();
      expect(texts(s), ['hi']);
    });

    test('a friend cannot choose another time than there is', () async {
      Uint8List letter(Object? x) => utf8.encode(
        jsonEncode({
          'v': 15,
          'id': newId(),
          'k': 'text',
          'b': 'hi',
          't': 0,
          'n': 'Ravi',
          'p': '',
          'x': ?x,
        }),
      );
      expect(Envelope.decode(friend, letter(null))!.message.life, isNull);
      expect(Envelope.decode(friend, letter(168))!.message.life, 168);
      for (final x in [0, -1, 1, 1 << 40, '24', 2.5]) {
        expect(Envelope.decode(friend, letter(x)), isNull, reason: '$x');
      }
    });
  });

  group('on two phones and more', () {
    late Process server;
    late Directory dir;
    final people = <Person>[];

    setUp(() async {
      Person.port = 5289;
      Store.agreeWithin = Duration.zero;
      XmppTransport.grace = const Duration(milliseconds: 600);
      dir = Directory.systemTemp.createTempSync('nudge-life');
      server = await Process.start(
        'node',
        ['src/index.js'],
        workingDirectory: '../server',
        environment: {'PORT': '${Person.port}', 'DB_FILE': '${dir.path}/q.db'},
      );
      final ready = Completer<void>();
      server.stdout.transform(utf8.decoder).listen((_) {
        if (!ready.isCompleted) ready.complete();
      });
      await ready.future.timeout(const Duration(seconds: 10));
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

    Future<void> befriend(Person a, Person b) async {
      b.store.addFriend(await a.link());
      await until(() => a.chat(b) != null, 'request');
      a.store.accept(a.chat(b)!);
      await until(() => b.chat(a)!.name != newFriend, 'accepted');
    }

    test('both agree, and it goes on both', () async {
      final a = await person('Asha'), b = await person('Ravi');
      await befriend(a, b);
      expect((a.chat(b)!.life, b.chat(a)!.life), (24, 24));
      a.store.send(a.chat(b)!, MsgKind.text, 'short');
      await until(() => a.chat(b)!.last!.delivered, 'delivered');
      b.store.setLife(b.chat(a)!, 168);
      await until(() => a.chat(b)!.life == 168, 'a week for both');
      expect(
        a.chat(b)!.last!.body,
        'Ravi set messages to disappear after 7 days',
      );
      await until(() => !b.chat(a)!.lifetime.pending, 'confirmed');
      a.store.send(a.chat(b)!, MsgKind.text, 'long');
      await until(() => a.chat(b)!.last!.delivered, 'delivered');
      Iterable<String> said(Person p, Person q) => [
        for (final m in p.chat(q)!.messages)
          if (!m.isLine) m.body,
      ];
      pass(day + minute);
      await a.store.expire();
      await b.store.expire();
      expect(said(a, b), ['long']);
      expect(said(b, a), ['long']);
      pass(7 * day);
      await a.store.expire();
      await b.store.expire();
      expect((said(a, b).length, said(b, a).length), (0, 0));
    });

    test('two changes at the same moment end the same', () async {
      final a = await person('Asha'), b = await person('Ravi');
      await befriend(a, b);
      for (var i = 0; i < 6; i++) {
        final x = a.chat(b)!, y = b.chat(a)!;
        if (i.isOdd) {
          await b.wire.cut();
          await until(() => !b.store.online, 'away');
        }
        a.store.setLife(x, lifetimes[(i + 1) % 3]);
        b.store.setLife(y, lifetimes[(i + 2) % 3]);
        b.wire.down = false;
        await until(
          () =>
              x.life == y.life &&
              x.lifetime.change == y.lifetime.change &&
              !x.lifetime.pending &&
              !y.lifetime.pending,
          'they agree, round $i',
        );
      }
    });

    test('in a group admins choose, for everybody', () async {
      final a = await person('Asha');
      final b = await person('Ravi'), c = await person('Meena');
      await a.store.createGroup('Trip', []);
      Chat g(Person p) => p.store.friends.singleWhere((c) => c.group != null);
      final link = await a.store.groupLink(g(a), review: false);
      for (final p in [b, c]) {
        await p.store.joinGroup(Invite.parse(link!)!);
      }
      await until(
        () => [a, b, c].every((p) => g(p).group!.people.length == 3),
        'all in',
      );
      expect([a, b, c].map((p) => g(p).life), [24, 24, 24]);
      b.store.setLife(g(b), 0); // no admin
      expect(g(b).life, 24);
      a.store.send(g(a), MsgKind.text, 'short');
      await until(
        () => [b, c].every((p) => g(p).messages.last.body == 'short'),
        'short',
      );
      await until(() => g(a).last!.sent, 'sent');
      a.store.setLife(g(a), 0);
      await until(() => g(b).life == 0 && g(c).life == 0, 'off for all');
      expect(g(b).last!.body, 'Asha turned off disappearing messages');
      c.store.send(g(c), MsgKind.text, 'long');
      await until(
        () => [a, b].every((p) => g(p).messages.last.body == 'long'),
        'long',
      );
      pass(day + minute);
      for (final p in [a, b, c]) {
        await p.store.expire();
        expect(
          [
            for (final m in g(p).messages)
              if (!m.isLine) m.body,
          ],
          ['long'],
          reason: p.store.profile.name,
        );
      }
    });
  });
}
