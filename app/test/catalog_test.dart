import 'dart:io';
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/phone.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/updates.dart';
import 'package:nudge/stickers/added.dart';
import 'package:nudge/stickers/catalog.dart';
import 'package:sodium/sodium_sumo.dart';

import 'store_kit.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'local imports report progress across packs and recover after errors',
    () async {
      final na = await SodiumSumoInit.init();
      final account = Account.fromSeed(na, na.randombytes.buf(32));
      final dir = Directory.systemTemp.createTempSync('import');
      addTearDown(() => dir.deleteSync(recursive: true));
      final store = await startStore(account)
        ..files = Files(dir, account);
      addTearDown(store.dispose);
      final progress = <StickerProgress?>[];
      store.stickerImport.addListener(
        () => progress.add(store.stickerImport.value),
      );
      final bytes = File('../sticker-packs/bangaram/bangaram_0.webp')
          .readAsBytesSync();
      final message = await store.importStickers(() async {
        expect(
          await store.importStickers(() async => fail('duplicate picker')),
          isNull,
        );
        return [
          ('Cats', [bytes, Uint8List(0)]),
          ('Dogs', [bytes]),
        ];
      });
      expect(message, 'Added 2 stickers to your tray · 1 skipped');
      expect(progress.map((p) => p?.label), [
        'Reading sticker files…',
        'Adding sticker 1 of 3',
        'Adding sticker 2 of 3',
        'Adding sticker 3 of 3',
        null,
      ]);
      expect(progress[3]?.fraction, 2 / 3);
      expect(store.myStickers.length, 2);
      expect(
        await store.importStickers(() async => throw Exception()),
        contains('Couldn’t add'),
      );
      expect(store.stickerImport.value, isNull);
      expect(
        await store.importStickers(() async => []),
        contains('No stickers found'),
      );
      expect(await store.importStickers(() async => null), isNull);
      expect(store.stickerImport.value, isNull);

      // Five packs at once, whatever was chosen. Single pictures still come.
      final before = store.myStickers.length;
      expect(
        await store.importStickers(
          () async => [
            for (var i = 0; i < 8; i++) ('Pack $i', [bytes]),
            ('', [bytes, bytes]),
          ],
        ),
        'Added 7 stickers to your tray · Only 5 packs at once: 3 left out',
      );
      expect(
        store.myStickers.map((p) => p.name),
        containsAll(['Pack 0', 'Pack 4']),
      );
      expect(store.myStickers.map((p) => p.name), isNot(contains('Pack 5')));
      expect(store.myStickers.length, before + 6);
    },
  );
  test('the phone hands over picked files one at a time', () async {
    const android = MethodChannel('nudge/android');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final was = Phone.android;
    Phone.android = true;
    addTearDown(() {
      Phone.android = was;
      messenger.setMockMethodCallHandler(android, null);
    });
    final asked = <Object?>[];
    final one = Uint8List.fromList([1]), two = Uint8List.fromList([2]);
    messenger.setMockMethodCallHandler(android, (call) async {
      if (call.method == 'pickStickers') return 5;
      if (call.method != 'readStickers') return null;
      asked.add(call.arguments);
      return switch (call.arguments as int) {
        0 => {
          'name': '',
          'files': [one],
        },
        1 => {
          'name': 'Cats',
          'files': [one, two],
        },
        2 => null, // could not be read
        3 => {
          'name': '',
          'files': [two],
        },
        // More packs than are taken at once: named, and empty.
        _ => {'name': 'Dogs', 'files': <Uint8List>[]},
      };
    });
    final got = (await Phone.pickStickers())!;
    expect(asked, [0, 1, 2, 3, 4]);
    expect(got.map((p) => p.$1), ['Cats', 'Dogs', '']);
    expect(got[0].$2, [one, two]);
    expect(got[1].$2, isEmpty);
    expect(got[2].$2, [one, two]);
    messenger.setMockMethodCallHandler(android, (call) async => null);
    expect(await Phone.pickStickers(), isNull);
  });
  test('signed downloads survive restart and reject tampering before replacing a pack', () async {
    HttpOverrides.global = null;
    final na = await SodiumSumoInit.init();
    final key = na.crypto.sign.keyPair();
    final account = Account.fromSeed(na, na.randombytes.buf(32));
    final hex = key.publicKey
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final dir = Directory.systemTemp.createTempSync('stickers');
    addTearDown(() => dir.deleteSync(recursive: true));
    final updates = Updates(
      account,
      Uri.parse('http://127.0.0.1:${server.port}/'),
      hex,
    );
    final store = await startStore(account)
      ..updates = updates
      ..files = Files(dir, account);
    addTearDown(store.dispose);
    final catalog = StickerCatalog(updates);
    late List<int> zip;
    late String index;
    void prepare(int i) {
      final bytes = File('../sticker-packs/bangaram/bangaram_$i.webp')
          .readAsBytesSync();
      final archive = Archive()
        ..addFile(
          ArchiveFile.bytes('00.webp', bytes)
            ..compression = CompressionType.none,
        )
        ..addFile(ArchiveFile.string('title.txt', 'Hi'));
      zip = ZipEncoder().encode(archive);
      final manifest = jsonEncode({
        'version': 1,
        'packs': [
          {
            'id': 'hi',
            'name': 'Hi',
            'tags': ['Hello'],
            'cover': base64Encode(bytes),
            'count': 1,
            'size': zip.length,
            'hash': sha256.convert(zip).toString(),
          },
        ],
      });
      index = jsonEncode({
        'manifest': manifest,
        'sig': base64Encode(
          na.crypto.sign.detached(
            message: Uint8List.fromList(
              utf8.encode('nudge-stickers-v1\n$manifest'),
            ),
            secretKey: key.secretKey,
          ),
        ),
      });
    }

    server.listen((r) {
      if (r.uri.path == '/stickers/catalog.json') {
        r.response.write(index);
      } else {
        r.response.add(zip);
      }
      r.response.close();
    });
    prepare(0);
    index = index.replaceFirst('Hello', 'Bad');
    await expectLater(catalog.load(), throwsFormatException);
    prepare(0);
    final first = (await catalog.load()).single;
    expect(first.matches('hello'), isTrue);
    final phases = <StickerProgress>[];
    await store.installPack(first, onProgress: phases.add);
    expect(
      phases.map((p) => p.label),
      containsAllInOrder(['Checking pack…', 'Adding 1 of 1']),
    );
    prepare(1);
    final second = (await catalog.load()).single;
    zip[0] ^= 1;
    await expectLater(store.installPack(second), throwsFormatException);
    expect(store.myStickers.single.hash, first.hash);
    zip[0] ^= 1;
    await store.installPack(second);
    final restored = await startStore(account, fresh: false);
    addTearDown(restored.dispose);
    expect(restored.myStickers.single.hash, second.hash);
    final ref = AddedRef.parse(restored.myStickers.single.stickers.single)!;
    expect(
      await store.files!.read(ref.file, ref.parts),
      File('../sticker-packs/bangaram/bangaram_1.webp').readAsBytesSync(),
    );
  });

  test(
    'an update keeps your name, order and deletions; restore brings all back',
    () async {
      HttpOverrides.global = null;
      final na = await SodiumSumoInit.init();
      final key = na.crypto.sign.keyPair();
      final account = Account.fromSeed(na, na.randombytes.buf(32));
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final dir = Directory.systemTemp.createTempSync('stickers');
      addTearDown(() => dir.deleteSync(recursive: true));
      final updates = Updates(
        account,
        Uri.parse('http://127.0.0.1:${server.port}/'),
        key.publicKey.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
      );
      final store = await startStore(account)
        ..updates = updates
        ..files = Files(dir, account);
      addTearDown(store.dispose);
      late List<int> zip;
      late String index;
      Uint8List art(int i) =>
          File('../sticker-packs/bangaram/bangaram_$i.webp').readAsBytesSync();
      Future<CatalogPack> publish(int count) async {
        final archive = Archive();
        for (var i = 0; i < count; i++) {
          archive.addFile(
            ArchiveFile.bytes('0$i.webp', art(i))
              ..compression = CompressionType.none,
          );
        }
        archive.addFile(ArchiveFile.string('title.txt', 'Hi'));
        zip = ZipEncoder().encode(archive);
        final manifest = jsonEncode({
          'version': 1,
          'packs': [
            {
              'id': 'hi',
              'name': 'Hi',
              'tags': <String>[],
              'cover': base64Encode(art(0)),
              'count': count,
              'size': zip.length,
              'hash': sha256.convert(zip).toString(),
            },
          ],
        });
        index = jsonEncode({
          'manifest': manifest,
          'sig': base64Encode(
            na.crypto.sign.detached(
              message: Uint8List.fromList(
                utf8.encode('nudge-stickers-v1\n$manifest'),
              ),
              secretKey: key.secretKey,
            ),
          ),
        });
        return (await StickerCatalog(updates).load()).single;
      }

      server.listen((r) {
        if (r.uri.path == '/stickers/catalog.json') {
          r.response.write(index);
        } else {
          r.response.add(zip);
        }
        r.response.close();
      });
      // Which pictures the pack holds, in order.
      Future<List<int>> shown(Store s) async => [
        for (final body in s.myStickers.single.stickers)
          await () async {
            final ref = AddedRef.parse(body)!;
            final bytes = await store.files!.read(ref.file, ref.parts);
            return [for (var i = 0; i < 5; i++) i].firstWhere(
              (i) => sha256.convert(art(i)) == sha256.convert(bytes!),
            );
          }(),
      ];

      await store.installPack(await publish(4));
      final pack = store.myStickers.single;
      expect(await shown(store), [0, 1, 2, 3]);
      store.arrangeStickers(pack, [pack.stickers[2]]);
      store.renameStickers(pack, 'Mine');
      final gone = AddedRef.parse(pack.stickers[1])!;
      await store.removeStickers(pack, [pack.stickers[1]]);
      expect(await shown(store), [2, 1, 3]);
      await Future.delayed(const Duration(milliseconds: 100));
      expect(await store.files!.read(gone.file, gone.parts), isNull);

      final next = await publish(5);
      await store.installPack(next);
      final again = await startStore(account, fresh: false);
      addTearDown(again.dispose);
      for (final s in [store, again]) {
        expect(await shown(s), [2, 1, 3, 4]);
        expect(s.myStickers.single.name, 'Mine');
      }
      await store.installPack(next);
      expect(await shown(store), [2, 1, 3, 4, 0]);
      expect(store.myStickers.single.name, 'Mine');
      await Future.delayed(const Duration(milliseconds: 200));
      expect(
        dir
            .listSync()
            .map((f) => f.uri.pathSegments.last.split('.').first)
            .toSet(),
        hasLength(5),
        reason: 'replaced and skipped pictures are erased',
      );
    },
  );
}
