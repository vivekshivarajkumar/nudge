// The encrypted file with everything in it.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/chat_log.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium_sumo.dart';

import 'store_kit.dart';

final na = SodiumSumoInit.init() as SodiumSumo;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Account me;
  final open = <ChatLog>[];
  setUp(() {
    dir = Directory.systemTemp.createTempSync('nudge-log');
    me = Account.fromSeed(na, na.randombytes.buf(32));
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() async {
    for (final l in open) {
      await l.close();
    }
    open.clear();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  File file() => File('${dir.path}/log');
  Future<ChatLog> read([Account? who]) async {
    final l = await ChatLog.open(dir, who ?? me);
    open.add(l);
    return l;
  }

  Future<Store> store({ChatLog? log}) async =>
      Store(await SharedPreferences.getInstance(), me, log: log ?? await read())
        ..sounds.enabled = false;

  /// All that matters of a store, to compare two of them.
  Object about(Iterable<Chat> chats) => jsonEncode([
    // Shown by time, so their order in the file does not matter.
    for (final c in [...chats]..sort((a, b) => a.id.compareTo(b.id)))
      c.toJson(),
  ]);
  Object saved(ChatLog l) =>
      about([for (final c in l.saved!['chats']) Chat.fromJson(c)]);

  test('random changes always read back exactly the same', () async {
    for (var seed = 0; seed < 25; seed++) {
      final r = Random(seed);
      var log = await read();
      var chats = <Chat>[
        for (var i = 0; i < 4; i++) Chat('id$seed-$i', 'N$i', 'f'),
      ];
      for (var step = 0; step < 60; step++) {
        final c = chats[r.nextInt(chats.length)];
        final m = c.messages.isEmpty
            ? null
            : c.messages[r.nextInt(c.messages.length)];
        switch (r.nextInt(12)) {
          case 0:
            if (m != null) c.messages.remove(m);
          case 1:
            m
              ?..delivered = true
              ..read = true;
          case 2:
            m?.theirReaction = r.nextBool() ? '❤️' : null;
          case 3:
            c.hidden = !c.hidden;
          case 4:
            if (r.nextInt(4) == 0) c.messages.clear();
          case 5:
            c
              ..name = 'வ$step'
              ..unread = step;
          case 6:
            if (r.nextInt(5) == 0) log.tidyNext();
          case 7:
            if (r.nextInt(5) == 0 && chats.length > 2) {
              chats.remove(c);
              chats.add(Chat('id$seed-new$step', 'New', 'f'));
            }
          default:
            final m = Message(MsgKind.text, 't$step', mine: r.nextBool());
            c.put(m);
            if (!m.mine) c.seen.add(m.id);
        }
        final saving = log.save({'step': step}, chats);
        if (r.nextInt(3) == 0) await saving;
        if (r.nextInt(12) == 0) {
          await log.save({'step': step}, chats);
          await log.close();
          log = await read();
          expect(saved(log), about(chats), reason: 'seed $seed step $step');
          expect(log.saved!['step'], step);
          chats = [for (final c in log.saved!['chats']) Chat.fromJson(c)];
        }
      }
      await log.save({}, chats);
      expect(await log.holds(chats), isTrue);
      await log.destroy();
    }
  });

  test('one more message writes little, however many there are', () async {
    final log = await read();
    final chat = Chat(
      'a',
      'A',
      'f',
      messages: [
        for (var i = 0; i < 20000; i++)
          Message(MsgKind.text, 'm$i', mine: true),
      ],
    );
    await log.save({}, [chat]);
    final before = file().lengthSync();
    chat.messages.add(Message(MsgKind.text, 'one more', mine: true));
    await log.save({}, [chat]);
    expect(file().lengthSync() - before, lessThan(500));
    await log.save({}, [chat]); // nothing new
    expect(file().lengthSync() - before, lessThan(500));
  });

  test('a phone that dies while saving loses only that save', () async {
    final log = await read();
    final chat = Chat('a', 'A', 'f');
    final sizes = <int>[];
    for (var i = 0; i < 4; i++) {
      chat.messages.add(Message(MsgKind.text, 'm$i', mine: true));
      await log.save({}, [chat]);
      sizes.add(file().lengthSync());
    }
    await log.close();
    final whole = file().readAsBytesSync();
    for (var cut = sizes[2] + 1; cut < sizes[3]; cut += 9) {
      file().writeAsBytesSync(whole.sublist(0, cut));
      final again = await read();
      expect((again.saved!['chats'][0]['ms'] as List).length, 3);
      expect(File('${dir.path}/unreadable').existsSync(), isFalse);
      // And it goes on from there.
      final c = Chat.fromJson(again.saved!['chats'][0]);
      c.messages.add(Message(MsgKind.text, 'next', mine: true));
      await again.save({}, [c]);
      await again.close();
      expect(saved(await read()), about([c]));
    }
  });

  test('damage and a wrong key keep a copy, and never crash', () async {
    final log = await read();
    final chat = Chat('a', 'A', 'f');
    for (var i = 0; i < 3; i++) {
      chat.messages.add(Message(MsgKind.text, 'm$i', mine: true));
      await log.save({}, [chat]);
    }
    await log.close();
    final whole = file().readAsBytesSync();
    for (var at = 0; at < whole.length; at += 37) {
      file().writeAsBytesSync(Uint8List.fromList(whole)..[at] ^= 0x55);
      await (await read()).close();
    }
    file().writeAsBytesSync(whole);
    final other = Account.fromSeed(na, na.randombytes.buf(32));
    expect((await read(other)).saved, isNull);
    expect(File('${dir.path}/unreadable').readAsBytesSync(), whole);
  });

  test('nothing is readable, and hidden chats have their own key', () async {
    final s = await store();
    s.saveProfile((p) => p.name = 'Meenakshi');
    final id = Account.fromSeed(na, na.randombytes.buf(32)).id;
    final c = s.addFriend(inviteOf(id))!;
    s.send(c, MsgKind.text, 'top secret words');
    s.setHidden(c, true);
    await s.log.save({}, s.log.saved == null ? [c] : []);
    final raw = latin1.decode(file().readAsBytesSync());
    for (final word in ['secret', 'Meenakshi', id]) {
      expect(raw, isNot(contains(word)));
    }
  });

  test('deleted messages leave the file when you leave the app', () async {
    final s = await store();
    final id = Account.fromSeed(na, na.randombytes.buf(32)).id;
    final c = s.addFriend(inviteOf(id))!;
    s.send(c, MsgKind.text, 'x' * 5000);
    await s.log.save({}, s.friends);
    s.deleteMessage(c, c.messages.last);
    expect(s.log.untidy, isTrue);
    s.wentAway();
    await until(() => file().lengthSync() < 3000);
    expect(s.log.untidy, isFalse);
  });

  test('chats from 1.3.7 move over, and the old copy goes last', () async {
    final old = await startStore(me);
    final prefs = await SharedPreferences.getInstance();
    final ids = [
      for (var i = 0; i < 3; i++)
        Account.fromSeed(na, na.randombytes.buf(32)).id,
    ];
    old.saveProfile((p) => p.name = 'Meena');
    for (final id in ids) {
      final c = old.addFriend(inviteOf(id))!;
      for (var i = 0; i < 50; i++) {
        old.send(c, MsgKind.text, 'வணக்கம் $i 💕');
      }
      // What left stands above what waits.
      for (final m in c.messages.take(3)) {
        m.sent = true;
      }
      c.messages[3]
        ..sent = true
        ..delivered = true
        ..read = true
        ..theirReaction = '❤️';
      c.seen.addAll(['s1', 's2']);
    }
    old.setHidden(old.friends.last, true);
    // As 1.3.7 wrote it, with hidden chats under a key of their own.
    old.hiddenOpen = true;
    String chats(bool hidden) => jsonEncode([
      for (final c in old.friends)
        if (c.hidden == hidden) c.toJson(),
    ]);
    final secret = me.sealRecord(utf8.encode(chats(true)), hidden: true);
    final was = me.sealLocal(
      jsonEncode({
        'profile': old.profile.toJson(),
        'chats': jsonDecode(chats(false)),
        'hiddenVault': base64Encode(secret),
      }),
    );
    await prefs.setString('state2', was);

    final s = await store();
    s.hiddenOpen = true;
    await s.moveToLog();
    expect(prefs.containsKey('state2'), isFalse);
    final next = await store(log: await read())
      ..hiddenOpen = true;
    for (final id in ids) {
      expect(
        jsonEncode(next.chatById(id)!.toJson()),
        jsonEncode(old.chatById(id)!.toJson()),
      );
    }
    expect(next.profile.name, 'Meena');

    // The app died after writing and before clearing: the log wins.
    await prefs.setString('state2', was);
    next.send(next.chatById(ids[0])!, MsgKind.text, 'newer');
    await next.log.close();
    final last = await store();
    await last.moveToLog();
    last.hiddenOpen = true;
    expect(last.chatById(ids[0])!.last!.body, 'newer');
    expect(prefs.containsKey('state2'), isFalse);
  });

  test('a full disk fails every save until all is written again', () async {
    final log = await read();
    final chat = Chat('a', 'A', 'f');
    Future<void> add(String text) {
      chat.messages.add(Message(MsgKind.text, text, mine: true));
      return log.save({}, [chat]);
    }

    await add('first');
    log.failNext = true;
    final failed = <int>[], fine = <int>[];
    await Future.wait([
      for (var i = 0; i < 3; i++)
        add('m$i').then((_) => fine.add(i), onError: (_) => failed.add(i)),
    ]);
    // Whoever was told "saved" must be right.
    expect(fine, isEmpty);
    expect(failed, [0, 1, 2]);
    await add('last');
    expect(await log.holds([chat]), isTrue);
    await log.close();
    expect(saved(await read()), about([chat]));
  });
}

Future<void> until(bool Function() ok) async {
  for (var i = 0; i < 400 && !ok(); i++) {
    await Future.delayed(const Duration(milliseconds: 10));
  }
  expect(ok(), isTrue);
}
