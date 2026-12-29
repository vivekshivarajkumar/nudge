// The first start of the version that cannot read the chats from before.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/chat_log.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/core/vault.dart';
import 'package:nudge/looks/all_looks.dart';
import 'package:nudge/splash/fresh_start_screen.dart';
import 'package:nudge/stickers/added.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart'
    show ClearParameters;
import 'package:sodium/sodium_sumo.dart';

import 'store_kit.dart';

final na = SodiumSumoInit.init() as SodiumSumo;
const dots = [0, 1, 2, 5];

class CountWrites extends InMemorySharedPreferencesStore {
  CountWrites(super.data) : super.withData();
  int batches = 0;
  @override
  Future<bool> clearWithParameters(ClearParameters parameters) {
    batches++;
    return super.clearWithParameters(parameters);
  }

  @override
  Future<bool> remove(String key) =>
      throw StateError('Unexpected individual removal');
}

class Line extends ChatTransport {
  @override
  void start() => online.value = true;
  @override
  dynamic noSuchMethod(Invocation i) => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late Account me;
  var dialed = 0;
  Store? running;
  final open = <ChatLog>[];
  String person() => Account.fromSeed(na, na.randombytes.buf(32)).id;

  setUp(() {
    Vault.ops = 1;
    Vault.mem = 8192;
    dialed = 0;
    dir = Directory.systemTemp.createTempSync('nudge-fresh');
    me = Account.fromSeed(
      na,
      na.randombytes.buf(32),
      hidden: na.randombytes.buf(32),
      media: na.randombytes.buf(32),
    );
    SharedPreferences.setMockInitialValues({});
  });
  Future<void> close() async {
    await running?.settled();
    running = null;
    for (final l in open) {
      await l.close();
    }
    open.clear();
  }

  tearDown(() async {
    await close();
    dir.deleteSync(recursive: true);
  });

  Future<Store> start() async {
    await close();
    final log = await ChatLog.open(Directory('${dir.path}/chats'), me);
    open.add(log);
    return running = Store(await SharedPreferences.getInstance(), me, log: log)
      ..files = Files(dir, me)
      ..sounds.enabled = false
      ..dial = (_) {
        dialed++;
        return Line();
      };
  }

  /// What an older version leaves behind: chats, a hidden one, a voice
  /// message, a photo, a blocked person and its keys.
  Future<(String photo, String voice)> before() async {
    final s = await start();
    final photo = (await s.savePhoto(Uint8List(3000)))!;
    s.saveProfile(
      (p) => p
        ..name = 'Meena'
        ..face = photo
        ..style = allLooks[2].id,
    );
    s.packOrder = ['kylo', 'mochi'];
    final c = s.addFriend(inviteOf(person()))!;
    s.send(c, MsgKind.text, 'kakka kuruvi');
    await s.sendVoice(
      c,
      List.filled(4000, 1),
      const Duration(seconds: 2),
      List.filled(34, 3),
    );
    final voice = c.messages.last.file!.$1;
    final secret = s.addFriend(inviteOf(person()))!;
    s.send(secret, MsgKind.text, 'the secret garden');
    await s.setPattern(dots);
    s.setHidden(secret, true);
    await s.lock();
    s.block(s.addFriend(inviteOf(person()))!);
    await s.settled();
    final prefs = await SharedPreferences.getInstance();
    for (final key in [
      'door.turn',
      'olm.${person()}',
      'mailbox.x',
      'state_unreadable',
    ]) {
      await prefs.setString(key, 'old key');
    }
    await prefs.setStringList('strangers', ['a']);
    await prefs.setString('server', 'chat.example.com');
    await close();
    // Reproduce the last incompatible storage version.
    final log = await ChatLog.open(Directory('${dir.path}/chats'), me);
    final was = log.saved!;
    expect(was['system'], 5);
    await log.save({...was, 'system': 4}..remove('chats'), [
      for (final c in was['chats']) Chat.fromJson(c),
    ]);
    await log.close();
    File('${dir.path}/chats/unreadable').writeAsStringSync('old');
    return (photo.split('|')[1], voice);
  }

  Iterable<String> onDisk() => [
    for (final f in dir.listSync(recursive: true).whereType<File>()) f.path,
  ];

  /// Everything that the phone's own key opens.
  String readable() {
    final all = StringBuffer();
    for (final f in dir.listSync(recursive: true).whereType<File>()) {
      final data = f.readAsBytesSync();
      for (var at = 4; at + 4 < data.length;) {
        final n = ByteData.sublistView(data).getUint32(at);
        if (at + 4 + n > data.length) break;
        try {
          final record = Uint8List.sublistView(data, at + 4, at + 4 + n);
          all.write(utf8.decode(me.openRecord(record)));
        } catch (_) {}
        at += 4 + n;
      }
    }
    return '$all';
  }

  test('nothing happens before you say so', () async {
    await before();
    var s = await start();
    expect(s.mustBeginAgain, isTrue);
    s.goOnline();
    expect(dialed, 0);
    // Whatever the app saves meanwhile does not count as a yes.
    s.saveProfile((p) => p.vibration = false);
    s = await start();
    expect(s.mustBeginAgain, isTrue);
    expect(s.friends.single.messages, isNotEmpty);
    expect(readable(), contains('kakka'));
  });

  test('the chats go, and what is yours stays', () async {
    final (photo, voice) = await before();
    expect(onDisk().where((p) => p.contains(voice)), isNotEmpty);
    var s = await start();
    final face = s.profile.face;
    await s.beginAgain();
    Future<void> check() async {
      expect(s.mustBeginAgain, isFalse);
      expect((s.profile.name, s.profile.face), ('Meena', face));
      expect(s.profile.style, allLooks[2].id);
      expect(s.packOrder, ['kylo', 'mochi']);
      expect(s.friends, isEmpty);
      expect(s.blockedPeople, isEmpty);
      // The pattern still opens hidden mode, with nobody in it.
      expect(await s.unlock([0, 3, 6, 7]), isFalse);
      expect(await s.unlock(dots), isTrue);
      expect(s.friends, isEmpty);
      await s.lock();
    }

    await check();
    await s.settled();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().difference({'ageing', 'tries'}), {
      'server',
      'vault',
    });
    expect(onDisk().where((p) => p.contains(voice)), isEmpty);
    expect(onDisk().where((p) => p.contains('unreadable')), isEmpty);
    expect(onDisk().where((p) => p.contains(photo)), isNotEmpty);
    expect(readable(), allOf(contains('Meena'), isNot(contains('kakka'))));
    s = await start();
    await check();
    s.goOnline();
    expect((dialed, s.server!.host), (1, 'chat.example.com'));
  });

  test(
    'a fresh start keeps personal art within the new packet limits',
    () async {
      await before();
      final s = await start();
      final photo = newId(), sticker = newId();
      for (final (id, count) in [(photo, 5), (sticker, 20)]) {
        for (var i = 0; i < count; i++) {
          await File('${dir.path}/$id.$i').writeAsBytes(
            me.sealBytes(Uint8List(30000)..fillRange(0, 30000, i)),
          );
        }
      }
      s.profile.face = 'photo|$photo|5';
      s.myStickers.add(AddedPack('Art', ['$sticker|20']));
      await s.beginAgain();
      final fresh = await start();
      final face = fresh.profile.face.split('|')[1];
      final ref = AddedRef.parse(fresh.myStickers.single.stickers.single)!;
      expect(ref.parts, Part.most);
      expect((await fresh.files!.read(face, 5))!.length, photoLimit);
      final data = (await fresh.files!.read(ref.file, ref.parts))!;
      expect(data.length, mediaLimit);
      expect(data.last, 19);
      expect(await fresh.files!.part(sticker, 0), isNull);
    },
  );

  test(
    'one reset transaction removes 1000 keys and reports each stage',
    () async {
      await before();
      final s = await start();
      final backend = CountWrites({
        ...await SharedPreferencesStorePlatform.instance.getAll(),
        for (var i = 0; i < 1000; i++) 'flutter.mailbox.$i': 'old',
      });
      SharedPreferencesStorePlatform.instance = backend;
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final steps = <FreshStep>[];
      await s.beginAgain(onStep: steps.add);
      expect(steps, FreshStep.values);
      expect(backend.batches, 1);
      expect(prefs.getKeys().where((k) => k.startsWith('mailbox.')), isEmpty);
      expect(prefs.getString('server'), 'chat.example.com');
      expect(prefs.containsKey(Vault.saved), isTrue);
    },
  );

  test('bulk removal keeps other files, including shared artwork', () async {
    final storage = Files(dir, me);
    final gone = {for (var i = 0; i < 100; i++) newId()};
    for (final id in gone) {
      File('${dir.path}/$id.0').writeAsStringSync('part');
      File('${dir.path}/$id.1.h').writeAsStringSync('part');
    }
    final keep = newId();
    await storage.save(keep, Uint8List.fromList([1, 2, 3]));
    final unrelated = File('${dir.path}/settings.txt')
      ..writeAsStringSync('kept');
    await storage.removeMany({...gone, 'settings'});
    expect(dir.listSync(), hasLength(2));
    expect(unrelated.existsSync(), isTrue);
    expect(await storage.read(keep, 1), [1, 2, 3]);
  });

  test('a phone that dies halfway is asked again', () async {
    await before();
    // The vault and the keys are gone, the list is not.
    final prefs = await SharedPreferences.getInstance();
    Directory('${dir.path}/chats/hidden').deleteSync(recursive: true);
    await prefs.remove('door.turn');
    final s = await start();
    expect(s.mustBeginAgain, isTrue);
    await s.beginAgain();
    expect((s.mustBeginAgain, s.friends.length), (false, 0));
  });

  test('new phones and later starts are never asked', () async {
    var s = await start();
    expect(s.mustBeginAgain, isFalse);
    s.saveProfile((p) => p.name = 'Asha');
    s.send(s.addFriend(inviteOf(person()))!, MsgKind.text, 'hi');
    s = await start();
    expect(s.mustBeginAgain, isFalse);
    expect(s.friends.single.last!.body, 'hi');
    await s.beginAgain(); // does nothing then
    expect(s.friends.single.last!.body, 'hi');
  });

  testWidgets('the screen fits a small phone in every theme', (t) async {
    t.view.physicalSize = const Size(320, 560);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final s = await startStore(me);
    for (final kit in allLooks) {
      s.saveProfile(
        (p) => p
          ..name = 'Asha'
          ..wear(kit),
      );
      await t.pumpWidget(
        StoreScope(
          store: s,
          child: MaterialApp(
            theme: buildTheme(s.skin),
            home: const FreshStartScreen(),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Nudge is starting fresh'), findsOneWidget);
      expect(find.text('Delete old chats and start'), findsOneWidget);
      for (final text in ['Nudge is starting fresh', 'The rest stays']) {
        final ink = t.widget<Text>(find.text(text)).style!.color!;
        final (a, b) = (ink.computeLuminance(), s.skin.page.computeLuminance());
        final contrast = (max(a, b) + .05) / (min(a, b) + .05);
        expect(contrast, greaterThan(4.5), reason: '$text in ${kit.name}');
      }
      expect(t.takeException(), isNull, reason: kit.name);
    }
    await t.pumpWidget(const SizedBox());
  });
}
