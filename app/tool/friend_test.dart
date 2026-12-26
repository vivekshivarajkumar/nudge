// Plays a second phone for trying the app on an emulator.
//   PORT=5290 OUT=/some/new/folder flutter test tool/friend_test.dart
// Or give SERVER=wss://HOST/ws DOMAIN=HOST for the live server.
// Writes its invite link to OUT/link. Every file OUT/say-* you create makes it
// act: say-nudge, say-text with the words inside, do-type, do-react, or do-open (seen).
import 'dart:io';

import 'package:vodozemac/vodozemac.dart' as olm;

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/xmpp.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium_sumo.dart';

void main() {
  setUpAll(
    () => olm.init(
      libraryPath: '${Directory.current.path}/build/olm-host/debug/',
    ),
  );
  test('friend', () async {
    final env = Platform.environment, out = env['OUT']!;
    final na = await SodiumSumoInit.init();
    final account = Account.fromSeed(na, na.randombytes.buf(32));
    SharedPreferences.setMockInitialValues({});
    final s = Store(
      await SharedPreferences.getInstance(),
      account,
      transport: XmppTransport(
        account,
        Uri.parse(env['SERVER'] ?? 'ws://127.0.0.1:${env['PORT']}/ws'),
        env['DOMAIN'] ?? 'localhost',
        await SharedPreferences.getInstance(),
      ),
    );
    s.sounds.enabled = false;
    s.files = Files(Directory('$out/files'), account);
    s.saveProfile(
      (p) => p
        ..name = 'Shals'
        ..sounds = false,
    );
    File('$out/link').writeAsStringSync(Invite(account.id).link);
    for (var i = 0; i < 2400; i++) {
      await Future.delayed(const Duration(milliseconds: 250));
      final real = s.visibleChats.where((c) => !c.isDemo).firstOrNull;
      if (File('$out/stop').existsSync()) break;
      if (real == null) continue;
      if (real.request) s.accept(real);
      File('$out/log').writeAsStringSync(
        [
          for (final m in real.messages)
            '${m.mine} ${m.kind.name} ${m.sent} ${m.read}',
        ].join('\n'),
      );
      String? said(String name) {
        final f = File('$out/$name');
        if (!f.existsSync()) return null;
        final t = f.readAsStringSync().trim();
        f.deleteSync();
        return t;
      }

      if (said('do-nick') case final t?) s.setNick(real, t);
      if (said('do-face') case final t?) s.saveProfile((p) => p.face = t);
      if (said('do-voice') case final path?) {
        await s.sendVoice(
          real,
          File(path).readAsBytesSync(),
          const Duration(seconds: 3),
          [for (var i = 0; i < 34; i++) i * 5 % 13 + 2],
        );
      }
      final feel = File('$out/do-react');
      if (feel.existsSync()) {
        feel.deleteSync();
        s.react(real, real.messages.lastWhere((m) => !m.mine), '🥰');
      }
      final type = File('$out/do-type'), look = File('$out/do-open');
      if (type.existsSync()) {
        type.deleteSync();
        s.typing(real);
      }
      if (look.existsSync()) {
        look.deleteSync();
        s.open(real);
        s.closeChat();
      }
      final nudge = File('$out/say-nudge'), text = File('$out/say-text');
      if (nudge.existsSync()) {
        nudge.deleteSync();
        s.send(real, MsgKind.nudge, '');
      }
      if (text.existsSync()) {
        final words = text.readAsStringSync().trim();
        text.deleteSync();
        s.send(real, MsgKind.text, words);
      }
    }
    s.transport!.dispose();
  }, timeout: const Timeout(Duration(minutes: 11)));
}
