import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/updates.dart';
import 'package:nudge/stickers/catalog.dart';
import 'package:nudge/stickers/added.dart';
import 'package:sodium/sodium_sumo.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'verify the catalog, classic IDs, offline cache and optional packs',
    () async {
      HttpOverrides.global = null;
      const live = bool.fromEnvironment('LIVE');
      final na = await SodiumSumoInit.init();
      final account = Account.fromSeed(na, na.randombytes.buf(32));
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      server.listen((r) async {
        r.response.add(
          await File('build/sticker-catalog/${r.uri.pathSegments.last}')
              .readAsBytes(),
        );
        await r.response.close();
      });
      final url = Uri.parse(
        live
            ? 'https://nudge.fastapps.workers.dev'
            : 'http://127.0.0.1:${server.port}/',
      );
      final key = File(
        live
            ? '../signing-keys/nudge-updates.pub'
            : 'build/sticker-catalog/test.pub',
      ).readAsStringSync().trim();
      final catalog = StickerCatalog(Updates(account, url, key));
      final dir = Directory.systemTemp.createTempSync();
      addTearDown(() => dir.deleteSync(recursive: true));
      final cache = ClassicCache(dir, catalog, () {});
      await cache.refresh();
      expect(cache.failed, false);
      expect(cache.images.length, 153);
      for (final entry in cache.images.entries) {
        final folder = entry.key.split('_').first;
        final file = File('../sticker-packs/$folder/${entry.key}.webp');
        expect(entry.value, await file.readAsBytes(), reason: entry.key);
      }
      final offline = StickerCatalog(
        Updates(account, Uri.parse('http://127.0.0.1:1/'), key),
      );
      final saved = ClassicCache(dir, offline, () {});
      await saved.refresh();
      expect(saved.failed, true);
      expect(saved.images.length, 153);
      final fresh = ClassicCache(
        Directory('${dir.path}/fresh'),
        offline,
        () {},
      );
      await fresh.refresh();
      expect(fresh.failed, true);
      expect(fresh.images, isEmpty);
      for (final pack in cache.entries.where((p) => !p.classic && !p.hidden)) {
        final images = await catalog.download(pack);
        expect(images.length, pack.count);
        for (final bytes in images) {
          expect(await shrinkSticker(bytes), isNotNull);
        }
      }
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
