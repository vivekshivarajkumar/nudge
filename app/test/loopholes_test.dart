// Ways to hurt a phone from outside, each tried for real. Server on port 5297.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/chat_server.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/letterbox.dart';
import 'package:nudge/core/ratchet.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/core/xmpp.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium_sumo.dart';

import 'store_kit.dart';

final na = SodiumSumoInit.init() as SodiumSumo;
const port = 5297;
Account person() => Account.fromSeed(na, na.randombytes.buf(32));
Uint8List hex(String s) => Uint8List.fromList([
  for (var i = 0; i < s.length; i += 2)
    int.parse(s.substring(i, i + 2), radix: 16),
]);

/// An account that says it has another ID than it has.
class Liar implements Account {
  final Account real;
  @override
  final String id;
  Liar(this.real, this.id);
  @override
  ({Uint8List public, Uint8List secret}) kemPair() => real.kemPair();
  @override
  ({Uint8List answer, Uint8List shared}) kemAnswer(Uint8List public) =>
      real.kemAnswer(public);
  @override
  Uint8List between(String peer) => real.between(peer);
  @override
  Uint8List lock(Uint8List plain, Uint8List key) => real.lock(plain, key);
  @override
  Uint8List lockOnce(Uint8List plain, Uint8List key, Uint8List about) =>
      real.lockOnce(plain, key, about);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// A first letter by somebody who has the link, and says they are [id].
Uint8List letterFrom(List<int> id, Invite link, Uint8List offer) {
  final me = person(), liar = Liar(me, encodeId(id));
  final r = Ratchet.answer(
    liar,
    link.id,
    offer,
    print: link.print,
    secret: link.secret,
  )!;
  return me.sealFor(link.id, r.close(Uint8List(16)));
}

/// A key with a small-order part. It can sign, but nothing can be encrypted
/// for it.
final oddKey = hex(
  '131604d01865fbedf9f662d25311c68a197cf286f2683724873a147fed6ada35',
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
  final ended = <String>[];
  @override
  void endChat(String peer) => ended.add(peer);
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;
  late Directory dir;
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

    Future<int> post(Letterbox box, Invite to, String name, Uint8List what) =>
        box.post(
          to.id,
          to.door,
          name,
          what,
          patience: const Duration(seconds: 5),
        );

    test('a friend whose mailbox was never saved is not waited for', () async {
      await serve();
      final a = await phone(person()), b = await phone(person());
      final kept = a.addFriend((await b.newInvite())!)!;
      final lost = a.addFriend((await b.newInvite())!)!;
      // As after dying at the wrong moment.
      final line = a.transport! as XmppTransport;
      await line.boxes.forget(line.boxes.of(lost.id)!);
      bool told(Chat c) => c.messages.any((m) => m.body.contains('Ask for a'));
      for (var i = 0; i < 2; i++) {
        a.connect(a.server ?? ChatServer.parse('chat.example.com')!);
        expect([told(kept), told(lost)], [false, true]);
      }
      expect(lost.messages.where((m) => m.kind == MsgKind.event).length, 1);
    });

    test('letters from broken keys cannot take a phone offline', () async {
      await serve();
      final s = await phone(person()), link = (await s.newInvite())!;
      var lost = 0;
      s.transport!.online.addListener(() => s.online ? null : lost++);
      final box = Letterbox(Uri.parse('ws://127.0.0.1:$port/ws'));
      final offer = (await box.offer(
        link.id,
        link.door,
        patience: const Duration(seconds: 5),
      )).key!;
      for (final (i, letter) in [
        letterFrom(oddKey, link, offer),
        letterFrom(keyFromId(brokenId())!, link, offer),
        letterFrom(keyFromId(link.id)!, link, offer), // from itself
        letterFrom(keyFromId(person().id)!, link, offer), // somebody else
        na.crypto.box.seal(
          message: Uint8List.fromList([Ratchet.version, 2]),
          publicKey: na.crypto.sign.pkToCurve25519(keyFromId(link.id)!),
        ),
        Uint8List(3000),
      ].indexed) {
        expect(await post(box, link, 'odd-letter-$i', letter), 204);
      }
      await Future.delayed(const Duration(seconds: 2));
      box.close();
      expect(lost, 0);
      expect(s.online, isTrue);
      expect(s.friends, isEmpty);
      // And the link still works for a real friend.
      final them = await phone(person());
      them.addFriend(link);
      await until(() => s.friends.isNotEmpty, 'request');
    });

    /// How many letters wait on the server, for anybody.
    int waiting() {
      final r = Process.runSync('node', [
        '--disable-warning=ExperimentalWarning',
        '-e',
        'const { DatabaseSync } = require("node:sqlite");'
            'try { console.log(new DatabaseSync(process.argv[1])'
            '.prepare("SELECT COUNT(*) n FROM mail").get().n) }'
            'catch { console.log(0) }',
        '${dir.path}/q.db',
      ]);
      return int.parse('${r.stdout}'.trim());
    }

    test('a stranger hears nothing until accepted', () async {
      await serve();
      final s = await phone(person()), link = (await s.newInvite())!;
      final line = s.dial;
      s
        ..dial = ((_) => Line())
        ..connect(ChatServer.main!);
      final stranger = await phone(person());
      final onTheirs = stranger.addFriend(link)!;
      await until(() => waiting() > 0, 'knock');
      await Future.delayed(const Duration(milliseconds: 500));
      // They leave, so an answer would stay on the server and be seen here.
      final back = stranger.dial;
      stranger
        ..dial = ((_) => Line())
        ..connect(ChatServer.main!);
      s
        ..dial = line
        ..connect(ChatServer.main!);
      await until(() => s.friends.isNotEmpty, 'request');
      await Future.delayed(const Duration(seconds: 1));
      expect(waiting(), 0, reason: 'an answer says that this phone is on');
      final request = s.friends.single;
      expect((request.request, request.name), (true, 'Shals'));

      // Accepted, all of it works, and nobody is announced twice.
      s.accept(request);
      stranger
        ..dial = back
        ..connect(ChatServer.main!);
      await until(() => onTheirs.messages.single.delivered, 'hello');
      s.send(request, MsgKind.text, 'hi');
      await until(() => onTheirs.last?.body == 'hi', 'answer');
      stranger.send(onTheirs, MsgKind.text, 'hey');
      await until(() => request.last?.body == 'hey', 'message');
      expect(request.messages, hasLength(3));
    });

    test('a friend with a full mailbox cannot take a phone offline', () async {
      await serve(room: 5);
      final gone = await phone(person()), link = (await gone.newInvite())!;
      gone
        ..dial = ((_) => Line())
        ..connect(ChatServer.main!); // never comes to empty it
      final s = await phone(person());
      var lost = 0;
      s.transport!.online.addListener(() => s.online ? null : lost++);
      final c = s.addFriend(link)!;
      for (var i = 0; i < 20; i++) {
        s.send(c, MsgKind.text, '$i');
      }
      await Future.delayed(const Duration(seconds: 3));
      expect(lost, 0);
    });

    test('a flood gets no room, and keeps no friend out', () async {
      await serve(room: 50);
      final me = person(), s = await phone(me), line = s.dial;
      final link = (await s.newInvite())!;
      s
        ..dial = ((_) => Line())
        ..connect(ChatServer.main!);
      final box = Letterbox(Uri.parse('ws://127.0.0.1:$port/ws'));
      Future<Set<int>> flood(String name, Invite to) async => {
        for (var i = 0; i < 60; i++)
          await post(box, to, '$name-junk-$i', Uint8List(200)),
      };
      // Without the link there is no way in. With it, there is little room.
      final guess = Invite(link.id, 'B' * 22, link.print, link.secret);
      expect(await flood('guess', guess), {403});
      expect(waiting(), 0);
      expect(await flood('link', link), {204});
      expect(waiting(), lessThanOrEqualTo(10));
      s
        ..dial = line
        ..connect(ChatServer.main!);
      final them = await phone(person());
      final onTheirs = them.addFriend(link)!;
      await until(() => s.friends.isNotEmpty, 'request');
      s.accept(s.friends.single);
      await until(() => onTheirs.messages.first.delivered, 'accepted');
      them.send(onTheirs, MsgKind.text, 'hey');
      await until(() => s.friends.single.last?.body == 'hey', 'message');
      await until(() => waiting() == 0, 'collected');
      // Used once, the link opens nothing any more.
      expect(await flood('after', link), {403});
      box.close();
    });

    test('an invite with a broken ID cannot take a phone offline', () async {
      await serve();
      final s = await phone(person());
      var drops = 0;
      s.transport!.online.addListener(() {
        if (!s.online) drops++;
      });
      s.addFriend(inviteOf(brokenId()));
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

    test(
      'one thrown away loses the mailbox, so they cannot ask again',
      () async {
        final a = person().id;
        await hello(a, 'Asha', newId());
        s.deleteChat(s.friends.single);
        expect(line.ended, [a]);
        expect(s.friends, isEmpty);
        expect(s.addFriend(inviteOf(a)), isNotNull);
      },
    );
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
        final chat = s.addFriend(inviteOf(a))!;
        s.addFriend(inviteOf(b));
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
      final chat = s.addFriend(inviteOf(a))!;
      s.addFriend(inviteOf(b));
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
        final a = person().id, chat = s.addFriend(inviteOf(a))!;
        await line.onMessage(
          Envelope(a, 'A', Message(MsgKind.text, 'hi', mine: false)),
        );
        expect(chat.messages.last.body, 'hi');
        expect(s.bellRings.value, lessThanOrEqualTo(6));
      },
    );
  });
}
