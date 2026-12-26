import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/phone.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/core/updates.dart';
import 'package:nudge/widgets/update_bar.dart';
import 'package:sodium/sodium_sumo.dart';

void main() {
  test('only an update signed with the release key counts', () async {
    final na = await SodiumSumoInit.init();
    final release = na.crypto.sign.keyPair(), thief = na.crypto.sign.keyPair();
    final account = Account.fromSeed(na, na.randombytes.buf(32));
    final hex = [
      for (final b in release.publicKey) b.toRadixString(16).padLeft(2, '0'),
    ].join();
    final updates = Updates(account, Uri.parse('https://x.test/'), hex);

    String answer(
      KeyPair by,
      String text, {
      String prefix = 'nudge-update-v1\n',
    }) => jsonEncode({
      'manifest': text,
      'sig': base64Encode(
        na.crypto.sign.detached(
          message: Uint8List.fromList(utf8.encode('$prefix$text')),
          secretKey: by.secretKey,
        ),
      ),
    });
    final text = jsonEncode({
      'code': 2, 'version': '1.1', 'notes': 'n', 'size': 9, 'sha256': 'ab', //
    });

    expect(updates.read(answer(release, text))!.code, 2);
    expect(updates.read(answer(thief, text)), isNull);
    expect(updates.read(answer(release, text, prefix: '')), isNull);
    final changed = answer(
      release,
      text,
    ).replaceFirst(r'\"code\":2', r'\"code\":3');
    expect(changed, isNot(answer(release, text)));
    expect(updates.read(changed), isNull);
    expect(updates.read('<html>'), isNull);
    expect(updates.read(answer(release, '{}')), isNull);
  });

  test('an update downloads quietly and waits for a tap to install', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    HttpOverrides.global = null; // the test binding blocks real requests
    final na = await SodiumSumoInit.init();
    final release = na.crypto.sign.keyPair();
    final dir = Directory.systemTemp.createTempSync('nudge');
    final opened = <String>[];
    var allowed = false, downloads = 0, damaged = true;
    Phone.android = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('nudge/android'),
          (c) async => switch (c.method) {
            'versionCode' => 1,
            'updatesDir' => '${dir.path}/updates',
            'canInstall' => allowed,
            _ => () {
              opened.add(c.method);
            }(),
          },
        );
    final apk = List.generate(300000, (i) => i % 251);
    final text = jsonEncode({
      'code': 2,
      'version': '1.1',
      'notes': 'New things',
      'size': apk.length,
      'sha256': '${sha256.convert(apk)}',
    });
    final server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((r) {
      if (r.uri.path == '/update/latest') {
        final sig = na.crypto.sign.detached(
          message: utf8.encode('nudge-update-v1\n$text'),
          secretKey: release.secretKey,
        );
        r.response.write(
          jsonEncode({'manifest': text, 'sig': base64Encode(sig)}),
        );
      } else {
        downloads++;
        r.response.add(damaged ? [9, ...apk.skip(1)] : apk);
      }
      r.response.close();
    });
    Updates make() => Updates(
      Account.fromSeed(na, na.randombytes.buf(32)),
      Uri.parse('http://127.0.0.1:${server.port}/'),
      [for (final b in release.publicKey) b.toRadixString(16).padLeft(2, '0')]
          .join(),
    );
    try {
      final u = make();
      expect(await u.look(), isTrue);
      expect(u.offer!.version, '1.1');
      u.hide();
      await u.look();
      expect(u.hidden, isTrue, reason: 'does not nag');
      await u.look(asked: true);
      expect(u.hidden, isFalse);

      final pending = u.download();
      u.hide();
      expect(await u.look(asked: true), true);
      expect(
        u.hidden,
        false,
        reason: 'a manual check reveals a running download',
      );
      await pending;
      expect((u.ready, u.part), (null, null));
      expect(u.problem, isNotNull);
      damaged = false;
      final parts = <double>[];
      u.addListener(() => parts.add(u.part ?? -1));
      await u.download();
      expect(u.ready!.readAsBytesSync(), apk);
      expect(parts.where((p) => p > 0), isNotEmpty);
      expect(opened, isEmpty, reason: 'nothing opens without a tap');

      await u.install();
      expect(opened, ['askInstall']);
      allowed = true;
      await u.cameBack();
      expect(opened, ['askInstall', 'install']);

      final later = make(); // the app was closed before installing
      await later.look();
      await later.download();
      expect(later.ready, isNotNull);
      expect(downloads, 2, reason: 'the finished download is used again');
      final offline = make();
      await server.close(force: true);
      expect(await offline.look(), isNull, reason: 'offline is not up to date');
      later.hide();
      expect(await later.look(asked: true), isTrue);
      expect(later.hidden, isFalse);
      expect(later.ready, isNotNull);
    } finally {
      Phone.android = false;
      await server.close(force: true);
      dir.deleteSync(recursive: true);
    }
  });

  testWidgets('the update bar says so, and goes away', (t) async {
    final na = await t.runAsync(() async => await SodiumSumoInit.init());
    final u = Updates(
      Account.fromSeed(na!, na.randombytes.buf(32)),
      Uri.parse('https://x.test/'),
      '',
    )..offer = const Update(2, '1.1', 'New things', 9, 'ab');
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Skin.light),
        home: Scaffold(bottomNavigationBar: UpdateBar(u)),
      ),
    );
    await t.pump();
    expect(find.text('Nudge 1.1 is here'), findsOneWidget);
    expect(find.text('New things'), findsOneWidget);
    await t.tap(find.byTooltip('Not now'));
    await t.pumpAndSettle();
    expect(find.text('Nudge 1.1 is here'), findsNothing);
  });
  testWidgets('compact dark update bar handles progress, retry and install', (
    t,
  ) async {
    final na = await t.runAsync(() async => await SodiumSumoInit.init());
    final u = Updates(
      Account.fromSeed(na!, na.randombytes.buf(32)),
      Uri.parse('https://x.test/'),
      '',
    )..offer = const Update(2, '1.2.0', 'A new update', 9, 'ab');
    Future<void> show() => t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Skin.dark),
        home: Scaffold(
          body: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(1.4)),
            child: SizedBox(width: 320, child: UpdateBar(u)),
          ),
        ),
      ),
    );
    u.part = .42;
    await show();
    expect(find.text('Downloading 42%'), findsOneWidget);
    expect(
      t
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      .42,
    );
    u.part = null;
    u.problem = 'The download stopped. Check your connection.';
    await show();
    expect(find.text('Retry'), findsOneWidget);
    u.problem = null;
    u.ready = File('test.apk');
    await show();
    expect(find.text('Install'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
