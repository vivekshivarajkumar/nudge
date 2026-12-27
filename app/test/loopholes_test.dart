// Ways to hurt a phone from outside, each tried for real. Server on port 5297.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/chat_server.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/doors.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/olm.dart';
import 'package:nudge/core/quantum.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/core/xmpp.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium_sumo.dart';
import 'package:vodozemac/vodozemac.dart' as olm;

import 'store_kit.dart';

final na = SodiumSumoInit.init() as SodiumSumo;
const port = 5297;
Account person() => Account.fromSeed(na, na.randombytes.buf(32));
Uint8List hex(String s) => Uint8List.fromList([
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
]);

/// The phone these letters were made for.
Account victim() => Account.fromSeed(na, Uint8List(32)..fillRange(0, 32, 7));

/// Signed by a key with a small-order part. The signature is good, but nothing
/// can be encrypted for such a key.
Uint8List oddLetter(Account to) => na.crypto.box.seal(
  message: Uint8List.fromList([
    ...Uint8List(160)..setAll(0, [0x82, 2, 0x80]),
    ...hex('131604d01865fbedf9f662d25311c68a197cf286f2683724873a147fed6ada35'),
    ...hex(
      '5866666666666666666666666666666666666666666666666666666666666666'
      'c91e7b71a842a25ae4e3425d8196de88d2d017971b489a28f3e8e5b6b831990a',
    ),
  ]),
  publicKey: na.crypto.sign.pkToCurve25519(keyFromId(to.id)!),
);

/// Has a good checksum and is no key at all.
String brokenId() {
  final r = Random(1);
  while (true) {
    final key = Uint8List.fromList(List.generate(32, (_) => r.nextInt(256)));
    try {
      na.crypto.sign.pkToCurve25519(key);
    } on SodiumException {
      return encodeId(key);
    }
  }
}

Future<void> until(bool Function() ok, String what) async {
  final end = DateTime.now().add(const Duration(seconds: 12));
  while (!ok()) {
    if (DateTime.now().isAfter(end)) fail('never happened: $what');
    await Future.delayed(const Duration(milliseconds: 15));
  }
}

class Line extends ChatTransport {
  @override
  void start() => online.value = true;
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  late Directory dir;
  setUpAll(
    () => olm.init(
      libraryPath: '${Directory.current.path}/build/olm-host/debug/',
    ),
  );
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('nudge-loopholes');
  });
  tearDown(() => dir.deleteSync(recursive: true));

  group('through the real server', () {
    late Process server;
    final stores = <Store>[];
    Future<void> serve({int room = 1000}) async {
      server = await Process.start(
        'node',
        ['src/index.js'],
        workingDirectory: '../server',
        environment: {
          'PORT': '$port',
          'DB_FILE': '${dir.path}/q.db',
          'MAX_QUEUE': '$room',
        },
      );
      final up = Completer<void>();
      server.stdout.listen((_) => up.isCompleted ? null : up.complete());
      await up.future.timeout(const Duration(seconds: 10));
    }

    tearDown(() async {
      for (final s in stores) {
        s.transport!.dispose();
      }
      stores.clear();
      server.kill();
      await server.exitCode;
    });
    Future<Store> phone(Account a) async {
      final s = await startStore(
        a,
        line: (prefs) => XmppTransport(
          a,
          Uri.parse('ws://127.0.0.1:$port/ws'),
          'localhost',
          prefs,
        ),
      );
      stores.add(s);
      s.saveProfile(
        (p) => p
          ..name = 'Shals'
          ..sounds = false,
      );
      await until(() => s.online, 'online');
      return s;
    }

    test('a letter from a broken key cannot take a phone offline', () async {
      await serve();
      final me = victim(), s = await phone(me);
      var drops = 0;
      s.transport!.online.addListener(() {
        if (!s.online) drops++;
      });
      await Future.delayed(const Duration(milliseconds: 200));
      final box = Letterbox(Uri.parse('ws://127.0.0.1:$port/ws'));
      final code = await box.post(
        me.id,
        s.transport!.door!,
        'odd-letter-1',
        oddLetter(me),
        patience: const Duration(seconds: 5),
      );
      expect(code, 204);
      await Future.delayed(const Duration(seconds: 3));
      box.close();
      expect(drops, 0);
      expect(s.online, isTrue);
    });

    /// How many letters wait on the server, for anybody.
    int waiting() {
      final r = Process.runSync('node', [
        '--disable-warning=ExperimentalWarning',
        '-e',
        'const { DatabaseSync } = require("node:sqlite");'
            'console.log(new DatabaseSync(process.argv[1])'
            '.prepare("SELECT COUNT(*) n FROM queue").get().n)',
        '${dir.path}/q.db',
      ]);
      return int.parse('${r.stdout}'.trim());
    }

    // The lower ID starts the encryption, so both ways round.
    for (final lower in [true, false]) {
      test('a stranger with a ${lower ? 'lower' : 'higher'} ID hears nothing '
          'until accepted', () async {
        await serve();
        final me = person();
        var them = person();
        while ((them.id.compareTo(me.id) < 0) != lower) {
          them = person();
        }
        final stranger = await phone(them);
        final onTheirs = stranger.addFriend(Invite(me.id))!;
        await until(() => waiting() > 0, 'knock');
        await Future.delayed(const Duration(milliseconds: 500));
        // They leave, so an answer would stay on the server and be seen here.
        final line = stranger.dial;
        stranger
          ..dial = ((_) => Line())
          ..connect(ChatServer.main!);
        final s = await phone(me);

        // Whatever else a prying app could ask for.
        final box = Letterbox(Uri.parse('ws://127.0.0.1:$port/ws'));
        SharedPreferences.setMockInitialValues({});
        final pry = OlmChannel(
          them,
          me.id,
          await SharedPreferences.getInstance(),
        );
        for (final (i, frame) in [
          const Hello(asks: true, asksKey: true).encode(),
          Uint8List.fromList([0x82, 2]),
          pry.begin(),
        ].indexed) {
          final code = await box.post(
            me.id,
            s.transport!.door!,
            'pry-letter-$i',
            them.encryptFor(me.id, frame),
            patience: const Duration(seconds: 5),
          );
          expect(code, 204);
        }
        box.close();
        await Future.delayed(const Duration(seconds: 2));
        expect(waiting(), 0, reason: 'an answer says that this phone is on');

        final request = s.friends.single;
        expect(request.request, isTrue);
        expect(request.name, 'Shals');

        // Accepted, all of it works, and nobody is announced twice.
        s.accept(request);
        stranger
          ..dial = line
          ..connect(ChatServer.main!);
        await until(() => onTheirs.messages.single.delivered, 'hello');
        s.send(request, MsgKind.text, 'hi');
        await until(() => onTheirs.last?.body == 'hi', 'answer');
        stranger.send(onTheirs, MsgKind.text, 'hey');
        await until(() => request.last?.body == 'hey', 'message');
        expect(request.messages, hasLength(3));
        await until(
          () =>
              s.transport!.lock(them.id) == SecondLock.on &&
              stranger.transport!.lock(me.id) == SecondLock.on,
          'second lock',
        );
      });
    }

    test('a friend with a full mailbox cannot take a phone offline', () async {
      await serve(room: 5);
      final s = await phone(person());
      var drops = 0;
      s.transport!.online.addListener(() {
        if (!s.online) drops++;
      });
      s.addFriend(Invite(person().id)); // never comes to empty it
      await Future.delayed(const Duration(seconds: 3));
      expect(drops, 0);
    });

    test('a flood is told nothing, and keeps no friend request out', () async {
      await serve(room: 50);
      final me = person(), s = await phone(me), line = s.dial;
      await Future.delayed(const Duration(milliseconds: 200));
      final door = s.transport!.door!;
      s
        ..dial = ((_) => Line())
        ..connect(ChatServer.main!);
      final them = await phone(person());
      them.addFriend(Invite(me.id));
      await until(() => waiting() > 0, 'knock');
      await Future.delayed(const Duration(milliseconds: 500));

      final box = Letterbox(Uri.parse('ws://127.0.0.1:$port/ws'));
      final junk = Uint8List(200);
      final answers = <int?>{};
      Future<void> flood(String name) async {
        for (var i = 0; i < 60; i++) {
          answers.add(
            await box.post(
              me.id,
              door,
              '$name-junk-$i',
              junk,
              patience: const Duration(seconds: 5),
            ),
          );
        }
      }

      await flood('before');
      expect(waiting(), lessThanOrEqualTo(20));
      s
        ..dial = line
        ..connect(ChatServer.main!);
      await until(() => s.friends.isNotEmpty, 'request');
      await until(() => waiting() == 0, 'collected');
      await flood('after');
      box.close();
      expect(answers, {204});
      expect(s.friends.single.request, isTrue);
      expect(s.friends.single.name, 'Shals');
    });

    test('an invite with a broken ID cannot take a phone offline', () async {
      await serve();
      final s = await phone(person());
      var drops = 0;
      s.transport!.online.addListener(() {
        if (!s.online) drops++;
      });
      final invite = Invite.parse('nudge://add/${brokenId()}');
      if (invite != null) s.addFriend(invite);
      await Future.delayed(const Duration(seconds: 3));
      expect(drops, 0);
      expect(s.friends, isEmpty);
    });
  });

  group('requests', () {
    late Line line;
    late Store s;
    Future<void> hello(String from, String name, String id) => line.onMessage(
      Envelope(from, name, Message(MsgKind.hello, '', mine: false, id: id)),
    );
    setUp(() async {
      line = Line();
      s = await startStore(person(), line: (_) => line);
    });

    test('an older app is announced once, and gets its name later', () async {
      final a = person().id;
      await hello(a, newFriend, Envelope.nameless);
      final c = s.friends.single;
      expect((c.request, c.name), (true, newFriend));
      s.accept(c);
      await hello(a, 'Asha', newId());
      expect((c.name, c.messages.length), ('Asha', 1));
      expect(s.bellRings.value, 1);
    });

    test('one thrown away does not come straight back', () async {
      final a = person().id;
      await hello(a, 'Asha', newId());
      s.deleteChat(s.friends.single);
      await hello(a, 'Asha', newId());
      await hello(a, newFriend, Envelope.nameless);
      expect(s.friends, isEmpty);
      expect(s.addFriend(Invite(a)), isNotNull);
    });
  });

  group('files', () {
    late Line line;
    late Store s;
    setUp(() async {
      final me = person();
      line = Line();
      s = await startStore(me, line: (_) => line)
        ..files = Files(dir, me);
    });

    test(
      'a friend cannot swap the picture in another friend\'s sticker',
      () async {
        final a = person().id, b = person().id, file = newId();
        final good = utf8.encode('from a'), bad = utf8.encode('from b');
        final chat = s.addFriend(Invite(a))!;
        s.addFriend(Invite(b));
        await line.onPart(Part(newId(), file, 0, bad, b));
        await line.onPart(Part(file, file, 0, bad, b)); // looks like a voice
        final m = newId();
        await line.onPart(Part(m, file, 0, good, a));
        await line.onMessage(
          Envelope(
            a,
            'A',
            Message(MsgKind.added, '$file|1', mine: false, id: m),
          ),
        );
        final (id, parts) = chat.messages.last.file!;
        expect(await s.files!.read(id, parts), good);
      },
    );

    test('a friend cannot swap another friend\'s profile photo', () async {
      final a = person().id, b = person().id, file = newId();
      final good = utf8.encode('from a'), bad = utf8.encode('from b');
      final chat = s.addFriend(Invite(a))!;
      s.addFriend(Invite(b));
      await line.onPart(Part(newId(), file, 0, bad, b));
      await line.onPart(Part(newId(), file, 0, good, a));
      await line.onNote(Note(NoteKind.face, newId(), 'photo|$file|1', a));
      final photo = chat.face.split('|');
      expect(photo.first, 'photo');
      expect(await s.files!.read(photo[1], 1), good);
    });

    test(
      'made-up strangers cannot bury the chat list or keep ringing',
      () async {
        for (var i = 0; i < 300; i++) {
          await line.onMessage(
            Envelope(
              person().id,
              'x',
              Message(MsgKind.text, 'spam', mine: false),
            ),
          );
        }
        expect(s.friends.length, lessThanOrEqualTo(100));
        expect(s.bellRings.value, lessThanOrEqualTo(5));
        // Friends still get through.
        final a = person().id, chat = s.addFriend(Invite(a))!;
        await line.onMessage(
          Envelope(a, 'A', Message(MsgKind.text, 'hi', mine: false)),
        );
        expect(chat.messages.last.body, 'hi');
        expect(s.bellRings.value, lessThanOrEqualTo(6));
      },
    );
  });
}
