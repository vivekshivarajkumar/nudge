// Plays a second phone for trying the app on an emulator.
//   PORT=5290 OUT=/some/new/folder flutter test tool/friend_test.dart
// Or give SERVER=wss://HOST/ws DOMAIN=HOST for the live server.
// Writes its invite link to OUT/link. Every file OUT/say-* you create makes it
// act: say-nudge, say-text or say-group with the words inside, do-type, do-react, or do-open (seen).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/core/xmpp.dart';
import 'package:sodium/sodium_sumo.dart';

import '../test/store_kit.dart';

void main() {
  test('friend', () async {
    final env = Platform.environment, out = env['OUT']!;
    final na = await SodiumSumoInit.init();
    final account = Account.fromSeed(na, na.randombytes.buf(32));
    final s = await startStore(
      account,
      line: (prefs) => XmppTransport(
        account,
        Uri.parse(env['SERVER'] ?? 'ws://127.0.0.1:${env['PORT']}/ws'),
        env['DOMAIN'] ?? 'localhost',
        prefs,
      ),
    );
    s.files = Files(Directory('$out/files'), account);
    s.saveProfile(
      (p) => p
        ..name = 'Shals'
        ..sounds = false,
    );
    File('$out/link').writeAsStringSync((await s.newInvite())!.link);
    for (var i = 0; i < 2400; i++) {
      await Future.delayed(const Duration(milliseconds: 250));
      final real = s.visibleChats.where((c) => c.direct).firstOrNull;
      if (File('$out/stop').existsSync()) break;
      if (real == null) continue;
      if (real.request) s.accept(real);
      // Goes into every group it is asked into.
      if (real.last case final m? when m.kind == MsgKind.invited && !m.mine) {
        final (invite, name) = groupInviteOf(m.body)!;
        await s.joinGroup(invite, name);
      }
      final group = s.friends.where((c) => c.group != null).firstOrNull;
      if (File('$out/say-group') case final f when f.existsSync()) {
        if (group != null) s.send(group, MsgKind.text, f.readAsStringSync());
        f.deleteSync();
      }
      File('$out/log').writeAsStringSync(
        [
          for (final c in [real, ?group]) ...[
            '== ${c.title}, messages stay ${c.life} hours',
            for (final m in c.messages)
              '${m.mine} ${m.kind.name} sent:${m.sent} delivered:${m.delivered} read:${m.read} ${m.body}',
          ],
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
