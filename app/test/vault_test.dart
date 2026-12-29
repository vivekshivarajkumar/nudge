// Hidden chats, locked with the pattern. The attacker here has everything the
// phone has: all files, all settings and every key but the pattern.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/chat_log.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/core/vault.dart';
import 'package:nudge/voice/voice.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium_sumo.dart';

import 'store_kit.dart';

final na = SodiumSumoInit.init() as SodiumSumo;
const dots = [0, 1, 2, 5], wrong = [0, 3, 6, 7];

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
  late Directory dir;
  late Uint8List seed, half, media;
  late Account me;
  late Line line;
  var now = 0;
  Store? running;
  final open = <ChatLog>[];
  String person() => Account.fromSeed(na, na.randombytes.buf(32)).id;

  setUp(() {
    Vault.ops = 1;
    Vault.mem = 8192;
    now = 1000000;
    Tries.uptime = () async => now;
    dir = Directory.systemTemp.createTempSync('nudge-vault');
    seed = na.randombytes.buf(32);
    half = na.randombytes.buf(32);
    media = na.randombytes.buf(32);
    me = Account.fromSeed(na, seed, hidden: half, media: media);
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

  /// The app starts, as after a crash: nothing is carried over but the files.
  Future<Store> start() async {
    final log = await ChatLog.open(Directory('${dir.path}/chats'), me);
    open.add(log);
    line = Line();
    return running =
        Store(
            await SharedPreferences.getInstance(),
            me,
            log: log,
            transport: line,
          )
          ..files = Files(dir, me)
          ..sounds.enabled = false;
  }

  /// Everything the phone can read without the pattern.
  Future<String> readable() async {
    final all = StringBuffer();
    final prefs = await SharedPreferences.getInstance();
    for (final k in prefs.getKeys()) {
      all.write(prefs.get(k));
    }
    final log = await ChatLog.open(Directory('${dir.path}/chats'), me);
    all.write(jsonEncode(log.saved));
    await log.close();
    for (final f in dir.listSync(recursive: true).whereType<File>()) {
      final data = f.readAsBytesSync();
      all.write(latin1.decode(data));
      for (final from in [0, 4, 8]) {
        for (final hidden in [true, false]) {
          for (final legacy in [true, false]) {
            try {
              final part = Uint8List.sublistView(data, from);
              all.write(latin1.decode(me.openRecord(part, hidden: hidden)));
              all.write(latin1.decode(me.openBytes(part, legacy: legacy)));
            } catch (_) {}
          }
        }
      }
    }
    return '$all';
  }

  Future<void> hear(String from, String text, {String? id, String? name}) =>
      line.onMessage(
        Envelope(
          from,
          name ?? 'Meenakshi',
          Message(MsgKind.text, text, mine: false, id: id),
        ),
      );

  /// Until nothing is being written any more, however busy the computer is.
  Future<void> calm() async {
    await Future.delayed(const Duration(milliseconds: 30));
    await running?.settled();
  }

  test('without the pattern nothing of a hidden chat can be read', () async {
    final s = await start();
    s.saveProfile((p) => p.setDefault(Activity.delivery, true));
    final id = person(), c = s.addFriend(inviteOf(id))!;
    await hear(id, 'the secret garden');
    s.send(c, MsgKind.text, 'my secret answer');
    s.setNick(c, 'Sweetpea');
    await s.setPattern(dots);
    s.setHidden(c, true);
    await calm();
    await s.lock();
    await hear(id, 'arrived in the dark');
    expect(s.secretWaiting, isTrue);
    final all = await readable();
    for (final word in ['garden', 'answer', 'Sweetpea', 'Meenakshi', 'dark']) {
      expect(all, isNot(contains(word)), reason: word);
    }
    expect(all, contains(id), reason: 'the test can read what is readable');

    // It rang, and they were told it arrived, but the app cannot read it.
    await Future.delayed(const Duration(milliseconds: 300));
    expect(line.notes.where((n) => n.kind == NoteKind.delivered), isNotEmpty);

    // Not in what the app still remembers either.
    expect(s.chatById(id), isNull);
    s.hiddenOpen = true;
    expect(jsonEncode(s.chatById(id)!.toJson()), isNot(contains('garden')));
    s.hiddenOpen = false;

    expect(await s.unlock(wrong), isFalse);
    expect(await s.unlock(dots), isTrue);
    final back = s.chatById(id)!;
    expect(back.title, 'Sweetpea');
    expect(
      [
        for (final m in back.messages)
          if (m.kind == MsgKind.text) m.body,
      ],
      // The answer has not left yet.
      ['the secret garden', 'arrived in the dark', 'my secret answer'],
    );
    expect(back.unread, 2);
  });

  test('what happens in the dark is there after a restart', () async {
    var s = await start();
    final id = person(), c = s.addFriend(inviteOf(id))!;
    await hear(id, 'one', id: 'a' * 32);
    s.send(c, MsgKind.text, 'mine');
    final mine = c.messages.last.id;
    await s.setPattern(dots);
    s.setHidden(c, true);
    await s.lock();
    line.onStored(mine);
    await hear(id, 'two', id: 'b' * 32);
    await hear(id, 'two', id: 'b' * 32);
    s.saveProfile((p) => p.activity.addAll(Activity.values));
    Future<void> note(NoteKind k, String body) =>
        line.onNote(Note(k, newId(), body, id));
    await note(NoteKind.seen, mine);
    await note(NoteKind.react, '$mine|❤️');
    await note(NoteKind.nick, 'Laddu');
    await note(NoteKind.retract, 'a' * 32);
    await calm();
    s = await start();
    expect(s.friends, isEmpty);
    expect(s.addFriend(inviteOf(id)), isNull, reason: 'still hidden');
    await hear(id, 'three');
    await hear(id, 'one', id: 'a' * 32); // was already there once
    s = await start();
    expect(await s.unlock(dots), isTrue);
    final back = s.chatById(id)!;
    String said() => [
      for (final m in back.messages)
        if (m.kind == MsgKind.text) m.body,
    ].join(' ');
    expect(said(), 'mine two three');
    final m = back.message(mine)!;
    expect((m.sent, m.read, m.theirReaction), (true, true, '❤️'));
    expect((back.myNick, back.name), ('Laddu', 'Meenakshi'));
    await s.lock();
    await s.unlock(dots);
    expect(s.chatById(id)!.messages.length, back.messages.length);
  });

  test('the old pattern opens a vault the first time it is drawn', () async {
    final prefs = await SharedPreferences.getInstance();
    var s = await start();
    final ids = [for (var i = 0; i < 3; i++) person()];
    for (final id in ids) {
      s.addFriend(inviteOf(id));
      await hear(id, 'from ${ids.indexOf(id)}');
    }
    s.setHidden(s.chatById(ids[1])!, true);
    s.saveProfile((p) => p.fingerprint = true);
    List<int> h = utf8.encode('salt:${dots.join('-')}');
    for (var i = 0; i < 20000; i++) {
      h = sha256.convert(h).bytes;
    }
    await prefs.setString('pattern', 'salt|${base64Encode(h)}');
    await calm();

    s = await start();
    expect((s.hasPattern, s.fingerReady), (true, false));
    expect(await s.unlock(wrong), isFalse);
    expect(await s.unlock(dots), isTrue);
    expect(prefs.containsKey('pattern'), isFalse);
    expect(s.fingerAsleep, isTrue);
    expect(s.chatById(ids[1])!.last!.body, 'from 1');
    await s.lock();
    final all = await readable();
    expect(all, isNot(contains('from 1')));
    expect(all, contains('from 2'));
    s = await start();
    expect(await s.unlock(dots), isTrue);
    expect(s.friends.length, 3);
    expect(s.chatById(ids[1])!.last!.body, 'from 1');
  });

  test('hiding while it is locked, showing again, and resetting', () async {
    var s = await start();
    final a = person(), b = person();
    await s.setPattern(dots);
    await s.lock();
    for (final id in [a, b]) {
      s.addFriend(inviteOf(id));
      await hear(id, 'words of ${id.substring(0, 6)}');
      s.setHidden(s.chatById(id)!, true);
    }
    await calm();
    expect(s.friends, isEmpty);
    expect(await readable(), isNot(contains('words of')));
    s = await start();
    await s.unlock(dots);
    expect(s.friends.length, 2);
    s.setHidden(s.chatById(a)!, false);
    await calm();
    await s.lock();
    expect(s.friends.single.last!.body, startsWith('words of'));
    s = await start();
    expect(s.friends.single.id, a);

    await s.resetHidden();
    expect((s.hasPattern, s.friends.length), (false, 1));
    expect(Directory('${dir.path}/chats/hidden').existsSync(), isFalse);
    // They are still a friend, and can be reached with a new pattern.
    await hear(b, 'hello again');
    await s.setPattern(wrong);
    expect(s.chatById(b)!.messages.single.body, 'hello again');
    expect(s.chatById(b)!.name, 'Meenakshi');
    expect(await readable(), isNot(contains('hello again')));
  });

  test('voice messages are locked with their chat', () async {
    var s = await start();
    final id = person(), c = s.addFriend(inviteOf(id))!;
    final sound = utf8.encode('spoken secret ' * 20);
    Future<void> talk(String file) async {
      await line.onPart(Part(file, file, 0, sound, id));
      await line.onMessage(
        Envelope(
          id,
          'M',
          Message(
            MsgKind.voice,
            '${Voice(const Duration(seconds: 1), const [1, 2, 3], 1)}',
            mine: false,
            id: file,
          ),
        ),
      );
    }

    final before = newId(), during = newId();
    await talk(before);
    await s.setPattern(dots);
    s.setHidden(c, true);
    await calm();
    await s.lock();
    await talk(during);
    expect(await readable(), isNot(contains('spoken secret')));
    s.tidyFiles();
    for (final f in [before, during]) {
      expect(await s.files!.read(f, 1), isNull);
    }
    await s.unlock(dots);
    for (final f in [before, during]) {
      expect(await s.files!.read(f, 1), sound);
    }
    s.setHidden(s.chatById(id)!, false);
    await s.lock(); // at once
    expect(await s.files!.read(during, 1), sound, reason: 'shown again');
  });

  test('a locked chat keeps the order in which things left', () async {
    final s = await start();
    final id = person(), c = s.addFriend(inviteOf(id))!;
    await s.setPattern(dots);
    s.setHidden(c, true);
    s.send(c, MsgKind.text, 'stuck');
    final stuck = c.message(line.sent.last.id)!.id;
    await calm();
    await s.lock();
    await hear(id, 'one');
    await Future.delayed(const Duration(milliseconds: 5));
    await hear(id, 'two');
    await Future.delayed(const Duration(milliseconds: 5));
    line.onReady();
    line.sent.lastWhere((m) => m.id == stuck).leave();
    line.onStored(stuck);
    await calm();
    await Future.delayed(const Duration(milliseconds: 5));
    await hear(id, 'three');
    expect(await s.unlock(dots), isTrue);
    expect(
      [
        for (final m in s.chatById(id)!.messages)
          if (m.kind == MsgKind.text) m.body,
      ],
      ['one', 'two', 'stuck', 'three'],
    );
  });

  test('messages waiting to go out leave while it is locked', () async {
    final s = await start();
    final id = person(), c = s.addFriend(inviteOf(id))!;
    await s.setPattern(dots);
    s.setHidden(c, true);
    s.send(c, MsgKind.text, 'on its way');
    await s.lock();
    line.sent.clear();
    line.onReady();
    expect(line.sent.map((m) => m.body), contains('on its way'));
    line.onStored(line.sent.firstWhere((m) => m.body == 'on its way').id);
    await calm();
    line.sent.clear();
    line.onReady();
    expect(line.sent.map((m) => m.body), isNot(contains('on its way')));
    await s.unlock(dots);
    expect(s.chatById(id)!.last!.sent, isTrue);
  });

  test('leaving while the pattern is checked keeps it locked', () async {
    final s = await start();
    final id = person(), c = s.addFriend(inviteOf(id))!;
    await hear(id, 'garden');
    await s.setPattern(dots);
    s.setHidden(c, true);
    await s.lock();
    for (final leave in [s.wentAway, s.lock]) {
      final opening = s.unlock(dots);
      leave();
      await opening;
      expect((s.hiddenOpen, s.friends.length), (false, 0));
      await calm();
      s.hiddenOpen = true;
      // Only what I have not sent yet.
      expect(s.friends.single.messages.single.kind, MsgKind.hello);
      s.hiddenOpen = false;
    }
    expect(await s.unlock(dots), isTrue);
    expect(s.hiddenOpen, isTrue);
  });

  test('a full phone never loses a hidden chat', () async {
    var s = await start();
    final id = person(), c = s.addFriend(inviteOf(id))!;
    await s.setPattern(dots);
    s.setHidden(c, true);
    await hear(id, 'kept');
    s.log.failNext = true;
    await hear(id, 'newer').then((_) {}, onError: (_) {});
    await s.lock();
    await s.unlock(dots);
    expect(s.chatById(id)!.last!.body, 'newer');
    await s.lock();
    s = await start();
    await s.unlock(dots);
    expect(s.chatById(id)!.last!.body, 'newer');
  });

  test('random use and crashes lose nothing and show nothing', () async {
    for (var seed = 0; seed < 12; seed++) {
      final r = Random(seed);
      SharedPreferences.setMockInitialValues({});
      final chats = Directory('${dir.path}/chats');
      if (chats.existsSync()) chats.deleteSync(recursive: true);
      var s = await start();
      final want = <String, List<String>>{}, hidden = <String>{};
      for (var i = 0; i < 4; i++) {
        final id = person();
        want[id] = [];
        s.addFriend(inviteOf(id));
      }
      await s.setPattern(dots);
      for (var i = 0; i < 60; i++) {
        final id = want.keys.elementAt(r.nextInt(4));
        switch (r.nextInt(7)) {
          case 0 || 1 || 2:
            want[id]!.add('secret$i.');
            await hear(id, 'secret$i.');
          case 3:
            final c = s.chatById(id);
            if (c == null) break;
            hidden.remove(id) || hidden.add(id);
            s.setHidden(c, hidden.contains(id));
            if (r.nextBool()) await calm();
          case 4:
            await s.lock();
          case 5:
            expect(await s.unlock(dots), isTrue);
          case 6:
            await calm(); // what was hidden or shown has to be on disk
            s = await start();
        }
      }
      await calm();
      await s.lock();
      final all = await readable();
      for (final id in hidden) {
        for (final text in want[id]!) {
          expect(all, isNot(contains(text)), reason: 'seed $seed');
        }
      }
      s = await start();
      expect({
        for (final c in s.friends) c.id,
      }, {...want.keys}..removeAll(hidden));
      await s.unlock(dots);
      for (final id in want.keys) {
        final c = s.chatById(id)!;
        expect(
          [
            for (final m in c.messages)
              if (m.kind == MsgKind.text) m.body,
          ],
          want[id],
          reason: 'seed $seed',
        );
        expect(c.hidden, hidden.contains(id));
      }
    }
  });

  test('dying at any moment loses nothing that was confirmed', () async {
    var cuts = 0;
    for (var seed = 0; seed < 40; seed++) {
      final r = Random(seed);
      SharedPreferences.setMockInitialValues({});
      final chats = Directory('${dir.path}/chats');
      if (chats.existsSync()) chats.deleteSync(recursive: true);
      var s = await start();
      final ids = [person(), person()];
      final want = {for (final id in ids) id: <String>[]};
      for (final id in ids) {
        s.addFriend(inviteOf(id));
      }
      await s.setPattern(dots);
      for (var i = 0; i < 14; i++) {
        final id = ids[r.nextInt(2)];
        // None of these is waited for.
        switch (r.nextInt(4)) {
          case 0:
            s.lock().ignore();
          case 1:
            s.unlock(dots).ignore();
          default:
            final c = s.chatById(id);
            if (c != null) s.setHidden(c, !c.hidden);
        }
        if (r.nextBool()) {
          await Future.delayed(Duration(microseconds: r.nextInt(4000)));
        }
        await hear(id, 's$i');
        want[id]!.add('s$i');
      }
      s.lock().ignore();
      await Future.delayed(Duration(microseconds: r.nextInt(6000)));
      // The battery dies: this is what is on the disk right now.
      final prefs = await SharedPreferences.getInstance();
      final left = {for (final k in prefs.getKeys()) k: prefs.get(k)!};
      final files = {
        for (final f in chats.listSync(recursive: true).whereType<File>())
          f.path: f.readAsBytesSync(),
      };
      await calm();
      for (final l in open) {
        await l.close();
      }
      chats.deleteSync(recursive: true);
      files.forEach(
        (path, data) => File(path)
          ..createSync(recursive: true)
          ..writeAsBytesSync(data),
      );
      SharedPreferences.setMockInitialValues(left);
      s = await start();
      expect(await s.unlock(dots), isTrue);
      for (final id in ids) {
        expect(
          [
            for (final m in s.chatById(id)!.messages)
              if (m.kind == MsgKind.text) m.body,
          ],
          want[id],
          reason: 'seed $seed',
        );
        cuts++;
      }
      await s.lock();
    }
    expect(cuts, 80);
    // Ten seconds, but the hash makes it much slower on a busy computer.
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('wrong patterns wait longer and longer, also after a restart', () async {
    var s = await start();
    await s.setPattern(dots);
    await s.lock();
    for (var i = 0; i < 5; i++) {
      expect(await s.unlock(wrong), isFalse);
    }
    expect(await s.tries.left(), 30);
    expect(await s.unlock(dots), isFalse, reason: 'too soon, right or not');
    s = await start();
    expect(await s.tries.left(), 30);
    now += 29000;
    expect(await s.unlock(dots), isFalse);
    now = 5000; // the phone was switched off and on
    expect(await s.tries.left(), 25);
    now = 31000;
    expect(await s.unlock(wrong), isFalse);
    expect(await s.tries.left(), 60);
    now += 60000;
    expect(await s.unlock(dots), isTrue);
    expect(await s.tries.left(), 0);
  });

  test('the real hash is slow, and right', () async {
    Vault.ops = 3;
    Vault.mem = 64 << 20;
    final s = await start();
    await s.setPattern(dots);
    await s.lock();
    final w = Stopwatch()..start();
    expect(await s.unlock(wrong), isFalse);
    expect(w.elapsedMilliseconds, greaterThan(40));
    expect(await s.unlock(dots), isTrue);
  });

  test('a date needs both the sender and the server', () {
    final at = DateTime(2026, 12, 27, 15, 20), now = DateTime(2026, 12, 28);
    final hour = at.millisecondsSinceEpoch ~/ 3600000;
    DateTime when(DateTime said, [int? h]) => Envelope.when(said, now, h);
    expect(when(at, hour), at);
    expect(when(DateTime(2019), hour), now);
    expect(when(at.subtract(const Duration(hours: 3)), hour), now);
    expect(when(at, hour - 5000), now, reason: 'a lying server');
    expect(when(DateTime(2030), hour), now);
    // Older servers say nothing.
    expect(when(at), at);
    expect(when(DateTime(2019)), now);
  });
}
