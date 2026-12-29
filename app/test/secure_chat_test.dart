// Two phones talking through the real server in ../server.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/vault.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/faces/photo.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/xmpp.dart';
import 'package:nudge/voice/voice.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium_sumo.dart';

import 'store_kit.dart';

final na = SodiumSumoInit.init() as SodiumSumo;
Account person() => Account.fromSeed(na, na.randombytes.buf(32));
Uint8List bytes(String s) => utf8.encode(s);

Future<void> until(bool Function() ok, String what) async {
  final end = DateTime.now().add(const Duration(seconds: 8));
  while (!ok()) {
    if (DateTime.now().isAfter(end)) fail('never happened: $what');
    await Future.delayed(const Duration(milliseconds: 15));
  }
}

class Server {
  static const port = 5299;
  final String db;
  Server(this.db);
  late Process _p;
  final log = StringBuffer();
  Future<void> start() async {
    // WORKER=1 runs the Cloudflare version in its local runtime instead.
    final worker = Platform.environment['WORKER'] == '1';
    _p = await Process.start(
      'node',
      worker
          ? [
              'node_modules/wrangler/bin/wrangler.js',
              'dev',
              '--ip=127.0.0.1',
              '--port=$port',
              '--persist-to=$db',
              '--log-level=error',
              '--var=DOMAIN:localhost',
            ]
          : ['src/index.js'],
      workingDirectory: '../server',
      environment: {'PORT': '$port', 'DB_FILE': db, 'CI': '1'},
    );
    final up = Completer<void>();
    _p.stdout.transform(utf8.decoder).listen((s) {
      log.write(s);
      if (!up.isCompleted) up.complete();
    });
    _p.stderr.transform(utf8.decoder).listen(log.write);
    if (!worker) return up.future.timeout(const Duration(seconds: 10));
    final http = HttpClient();
    for (var i = 0; i < 60; i++) {
      try {
        final r = await http.getUrl(Uri.parse('http://127.0.0.1:$port/health'));
        if ((await r.close()).statusCode == 200) return;
      } on IOException {
        // Not up yet.
      }
      await Future.delayed(const Duration(milliseconds: 250));
    }
    fail('worker did not start');
  }

  Future<void> stop() async {
    _p.kill();
    await _p.exitCode;
  }
}

final sessionStores = <String, SharedPreferences>{};
Future<Store> phone(Account a, String name, {int? port}) async {
  final s = await startStore(
    a,
    line: (prefs) => XmppTransport(
      a,
      Uri.parse('ws://127.0.0.1:${port ?? Server.port}/ws'),
      'localhost',
      sessionStores[a.id] ??= prefs,
    ),
  );
  s.saveProfile(
    (p) => p
      ..activity.addAll(Activity.values)
      ..name = name
      ..sounds = false,
  );
  return s;
}

Chat? chatWith(Store s, Store other) =>
    s.visibleChats.where((c) => other.isMine(c.id)).firstOrNull;

void main() {
  Vault.ops = 1;
  Vault.mem = 8192; // the real thing is slow on purpose
  test('only the one it is for can open an envelope', () {
    final a = person(), b = person(), eve = person();
    final c = a.sealFor(b.card, bytes('வணக்கம் 💕'));
    expect(utf8.decode(b.unseal(c)!), 'வணக்கம் 💕');
    expect((eve.unseal(c), a.unseal(c)), (null, null));
    for (var i = 0; i < c.length; i++) {
      expect(b.unseal(Uint8List.fromList(c)..[i] ^= 1), isNull);
    }
    expect((b.unseal(Uint8List(0)), b.unseal(Uint8List(300))), (null, null));
  });

  test(
    'themes sync only within a pair, including offline and concurrent edits',
    () async {
      final dir = Directory.systemTemp.createTempSync('nudge-theme');
      final db = '${dir.path}/q.db';
      var server = Server(db);
      await server.start();
      final a = person(), b = person(), other = person();
      final pa = await phone(a, 'Asha'), pb = await phone(b, 'Ravi');
      try {
        await until(() => pa.online && pb.online, 'both online');
        final ab = pa.addFriend((await pb.newInvite())!)!;
        await until(() => chatWith(pb, pa) != null, 'invite');
        final ba = chatWith(pb, pa)!;
        pb.accept(ba);
        await until(() => ab.name == 'Ravi', 'accepted');
        final ac = pa.addFriend(inviteOf(other.id))!;
        pa.saveProfile((p) => p.activity.clear());
        pb.saveProfile(
          (p) => p.activity.removeWhere((f) => f != Activity.delivery),
        );
        final unread = ba.unread;
        pa.setTheme(ab, 4);
        await until(() => ba.theme == 4 && !ab.themePending, 'A to B');
        expect(ba.unread, unread);
        expect(ac.theme, 0);
        pb.setTheme(ba, 15);
        await until(() => ab.theme == 15 && !ba.themePending, 'B to A');
        expect(ac.theme, 0);

        await server.stop();
        await until(() => !pa.online && !pb.online, 'both offline');
        pa.setTheme(ab, 1);
        pb.setTheme(ba, 2);
        final winner = ab.themeChange!.compareTo(ba.themeChange!) > 0 ? 1 : 2;
        server = Server(db);
        await server.start();
        await until(
          () =>
              ab.theme == winner &&
              ba.theme == winner &&
              !ab.themePending &&
              !ba.themePending,
          'concurrent edits converge',
        );
        expect(ac.theme, 0);
        pb.setTheme(ba, 0);
        await until(() => ab.theme == 0 && !ba.themePending, 'shared reset');
      } finally {
        pa.transport!.dispose();
        pb.transport!.dispose();
        await server.stop();
        dir.deleteSync(recursive: true);
      }
    },
  );

  test(
    'withdraw a sticker and merged nudges after both phones reconnect',
    () async {
      final dir = Directory.systemTemp.createTempSync('nudge-delete');
      final db = '${dir.path}/q.db';
      var server = Server(db);
      await server.start();
      final a = person(), b = person();
      final pa = await phone(a, 'Asha'), pb = await phone(b, 'Ravi');
      try {
        await until(() => pa.online && pb.online, 'online');
        final ab = pa.addFriend((await pb.newInvite())!)!;
        await until(() => chatWith(pb, pa) != null, 'invite');
        final ba = chatWith(pb, pa)!;
        pb.accept(ba);
        await until(() => ab.name == 'Ravi', 'accepted');
        pb.saveProfile(
          (p) => p.activity.removeWhere((f) => f != Activity.delivery),
        );
        pa.send(ab, MsgKind.text, 'keep');
        final keep = ab.last!;
        pa.send(ab, MsgKind.sticker, 'yaar_1');
        final sticker = ab.last!;
        pa.send(ab, MsgKind.nudge, Message.hand);
        pa.send(ab, MsgKind.nudge, Message.hand);
        final run = messageRuns(ab.messages, merge: true).last;
        await until(() => ba.last?.id == run.last.id, 'received nudges');
        final unread = ba.unread;
        await pa.deleteForBoth(ab, [sticker]);
        await until(
          () => ba.message(sticker.id) == null && ab.pendingDeletes.isEmpty,
          'sticker deletion confirmed',
        );
        expect(ba.unread, unread - 1);
        await server.stop();
        await until(() => !pa.online && !pb.online, 'offline');
        await pa.deleteForBoth(ab, run);
        expect(ab.pendingDeletes.length, 2);
        expect(ba.last?.id, run.last.id);
        server = Server(db);
        await server.start();
        await until(
          () => ba.last?.id == keep.id && ab.pendingDeletes.isEmpty,
          'offline deletes applied and acknowledged',
        );
        expect(ba.unread, unread - 3);
      } finally {
        pa.transport!.dispose();
        pb.transport!.dispose();
        await server.stop();
        dir.deleteSync(recursive: true);
      }
    },
  );

  test('two phones: invite, accept, chat, offline, restart', () async {
    final dir = Directory.systemTemp.createTempSync('nudge');
    final db = '${dir.path}/q.db';
    var server = Server(db);
    await server.start();
    final a = person(), b = person();
    final pa = await phone(a, 'Asha');
    var pb = await phone(b, 'Ravi');
    try {
      await until(() => pa.online && pb.online, 'both online');

      // Ravi opens Asha's link. Asha sees a request, then accepts.
      final onB = pb.addFriend(Invite.parse((await pa.newInvite())!.link)!)!;
      await until(() => chatWith(pa, pb) != null, 'request arrives');
      final onA = chatWith(pa, pb)!;
      expect(onA.request, isTrue);
      expect(onA.name, 'Ravi');
      expect(onB.name, newFriend);
      pa.accept(onA);
      await until(() => onB.name == 'Asha', 'name arrives, encrypted');

      pa.send(onA, MsgKind.text, 'hello <Ravi> & "all" 💕');
      await until(() => onB.last?.body == 'hello <Ravi> & "all" 💕', 'text');
      await until(() => onA.last!.sent, 'sent mark');
      pb.send(onB, MsgKind.sticker, 'love', reply: onB.last);
      await until(() => onA.last?.body == 'love', 'sticker');
      expect(onA.message(onA.last!.reply!)!.body, startsWith('hello <Ravi>'));

      // Delivered: it is on the phone, but nobody has looked.
      await until(
        () =>
            onA.messages.any((m) => m.body.startsWith('hello') && m.delivered),
        'delivered',
      );
      await until(() => onB.gotNote == null, 'delivered note stored');

      // Seen: only after it is opened, and it survives being offline.
      expect(onA.messages.any((m) => m.read), isFalse);
      final unread = onA.unread;
      pb.open(onB);
      await until(
        () => onA.lastRead?.body.startsWith('hello') ?? false,
        'seen',
      );
      expect(onA.unread, unread, reason: 'a seen note is not a message');
      await until(() => onB.telling == null, 'seen note stored');

      // A reaction lands on the same message on the other phone.
      final said = onB.messages.lastWhere((m) => !m.mine);
      pb.react(onB, said, '🥰');
      await until(
        () => onA.message(said.id)?.theirReaction == '🥰',
        'reaction',
      );
      await until(() => said.reactNote == null, 'reaction stored');
      pb.react(onB, said, '');
      await until(
        () => onA.message(said.id)?.theirReaction == null,
        'taken back',
      );

      // A scan tells the other phone, which still has to do its own.
      pb.showsCode(onB);
      await until(() => onA.proof != null, 'the long half of the code');
      expect(
        await pa.verifyContact(onA, pb.mine(onB).contactCode(onB.id)),
        Seen.right,
      );
      await until(() => onB.verifiedMe && onA.toldVerified, 'verified note');
      expect((onA.verified, onA.verifiedMe), (true, false));
      expect((onB.verified, onB.verifiedMe), (false, true));

      // Both see a nickname, and it cannot be mistaken for the real name.
      pa.setNick(onA, 'Chellam');
      await until(() => onB.myNick == 'Chellam', 'nickname');
      await until(() => onA.nickNote == null, 'nickname stored');
      expect((onA.title, onB.last!.kind), ('Chellam', MsgKind.nick));
      expect(onB.title, onB.name);
      pa.setNick(onA, '');
      await until(() => onB.myNick == null, 'nickname removed');

      // With a chat open, each knows the other is here, until they leave.
      pa.open(onA);
      await until(() => pa.isHere(onA) && pb.isHere(onB), 'both online');
      await Future.delayed(const Duration(milliseconds: 400));
      pb.wentAway();
      await until(() => !pa.isHere(onA), 'left');
      expect(pa.lastSeen(onA), 'Last seen just now');

      // Asked later, a phone in a pocket says when it was last used.
      onA.lastSeen = null;
      await Future.delayed(const Duration(seconds: 3));
      pa.open(onA);
      await until(() => pa.lastSeen(onA) != null, 'last seen');
      expect(pa.isHere(onA), isFalse);

      // Switching it off hides it, both ways.
      pb.saveProfile(
        (p) => p.activity.removeWhere((f) => f != Activity.delivery),
      );
      expect(pb.lastSeen(onB), isNull);
      await Future.delayed(const Duration(seconds: 3));
      pa.open(onA);
      await until(() => pa.lastSeen(onA) == null, 'last seen hidden');
      pb.saveProfile((p) => p.activity.addAll(Activity.values));
      pb.cameBack();
      pa.closeChat();

      // A new picture is seen by the friend, and only one that can be drawn.
      pa.saveProfile((p) => p.face = 'heart-cool~3');
      await until(() => onB.face == 'heart-cool~3', 'picture');

      // A voice in three pieces arrives whole, and lies on disk encrypted.
      final kept = await Directory.systemTemp.createTemp('nudge');
      final fa = pa.files = Files(Directory('${kept.path}/a'), pa.account);
      final fb = pb.files = Files(Directory('${kept.path}/b'), pb.account);
      final sound = Uint8List.fromList([
        for (var i = 0; i < 75000; i++) i * 7 % 251,
      ]);
      // A photo of your own arrives whole, and is asked for when it got lost.
      final photo = (await pa.savePhoto(sound))!;
      pa.saveProfile((p) => p.face = photo);
      await until(() => onB.face.startsWith('photo|'), 'photo');
      // Under a name of its own, so no other friend can put something there.
      final theirs = onB.face;
      expect(theirs, isNot(photo));
      final ref = PhotoRef.parse(theirs)!;
      expect(await fb.read(ref.file, ref.parts), sound);
      await until(() => onA.toldFace == photo, 'told');
      await fb.remove(ref.file);
      onB.face = 'heart-love';
      pa.send(onA, MsgKind.text, 'new photo');
      await until(() => onB.face == theirs, 'photo again');
      expect(await fb.read(ref.file, ref.parts), sound);
      expect(await pa.savePhoto(Uint8List(200000)), isNull, reason: 'too big');
      // Another picture takes the photo off both phones.
      pa.saveProfile((p) => p.face = 'heart-cool~3');
      await until(() => onB.face == 'heart-cool~3', 'heart again');
      await Future.delayed(const Duration(milliseconds: 200));
      expect(await fb.part(ref.file, 0), isNull);
      expect(await fa.part(PhotoRef.parse(photo)!.file, 0), isNull);

      await pa.sendVoice(onA, sound, const Duration(seconds: 25), [1, 9, 15]);
      await until(() => onB.last!.kind == MsgKind.voice, 'voice');
      final voice = Voice.parse(onB.last!.body)!;
      expect((voice.parts, voice.length.inSeconds), (3, 25));
      expect(await fb.read(onB.last!.id, 3), sound);
      final raw = await File('${kept.path}/b/${onB.last!.id}.0').readAsBytes();
      expect(raw.sublist(24, 124), isNot(sound.sublist(0, 100)));
      await until(() => onA.last!.sent, 'voice sent');
      pb.deleteMessage(onB, onB.last!);
      await Future.delayed(const Duration(milliseconds: 100));
      expect(Directory('${kept.path}/b').listSync(), isEmpty);
      expect(await fa.read(onA.last!.id, 3), sound);
      await kept.delete(recursive: true);

      // An added sticker goes along with its picture, and can be kept.
      final kept2 = await Directory.systemTemp.createTemp('nudge');
      pa.files = Files(Directory('${kept2.path}/a'), pa.account);
      final got = pb.files = Files(Directory('${kept2.path}/b'), pb.account);
      final id = newId();
      final parts = await pa.files!.save(id, sound);
      final own = '$id|$parts';
      for (var i = 0; i < 2; i++) {
        pa.send(onA, MsgKind.added, own);
        await until(
          () =>
              onB.messages.where((m) => m.kind == MsgKind.added).length ==
              i + 1,
          'own sticker ${i + 1}',
        );
      }
      // The same one twice is still one file, under B's own name for it.
      final copied = onB.last!.body, file = copied.split('|').first;
      expect(copied, isNot(own));
      expect(onB.messages.where((m) => m.body == copied).length, 2);
      expect(await got.read(file, parts), sound);
      pb.keepSticker(copied);
      pb.keepSticker(copied);
      expect(pb.myStickers.single.stickers, [copied]);
      final withdrawn = onA.last!;
      await pa.deleteForBoth(onA, [withdrawn]);
      await until(
        () => onB.message(withdrawn.id) == null && onA.pendingDeletes.isEmpty,
        'withdraw a saved sticker',
      );
      expect(onB.messages.where((m) => m.body == copied).length, 1);
      expect(await got.read(file, parts), sound);
      for (final m in [...onB.messages.where((m) => m.body == copied)]) {
        pb.deleteMessage(onB, m);
      }
      await Future.delayed(const Duration(milliseconds: 100));
      expect(await got.read(file, parts), sound, reason: 'still among yours');
      await pb.removeStickers(pb.myStickers.single, [copied]);
      await Future.delayed(const Duration(milliseconds: 100));
      expect(await got.read(file, parts), isNull);
      await kept2.delete(recursive: true);

      // Three nudges each: hearts burst on both phones.
      final (ha, hb) = (pa.nudgeFights.value, pb.nudgeFights.value);
      int nudged(Chat c) =>
          c.messages.where((m) => m.kind == MsgKind.nudge).length;
      final (na, nb) = (nudged(onA), nudged(onB));
      for (var i = 0; i < 3; i++) {
        pb.send(onB, MsgKind.nudge, '');
        await until(() => nudged(onA) == na + i * 2 + 1, 'nudge from B');
        pa.send(onA, MsgKind.nudge, '');
        await until(() => nudged(onB) == nb + i * 2 + 2, 'nudge from A');
      }
      expect(pa.nudgeFights.value, ha + 1);
      if (pb.openChatId != onB.id) {
        expect(onB.burst, isTrue, reason: 'waits until the chat is opened');
        pb.open(onB);
      }
      expect((pb.nudgeFights.value, onB.burst), (hb + 1, false));
      pb.closeChat();

      // Typing shows, then a message ends it.
      pb.typing(onB);
      await until(() => pa.isTyping(onA), 'typing');
      pb.send(onB, MsgKind.text, 'done');
      await until(() => onA.last?.body == 'done', 'typed message');
      expect(pa.isTyping(onA), isFalse);

      // Switched off, neither is sent.
      pb.closeChat();
      pb.saveProfile(
        (p) => p.activity.removeWhere((f) => f != Activity.delivery),
      );
      pa.send(onA, MsgKind.text, 'psst');
      await until(() => onB.last?.body == 'psst', 'message without seen');
      pb.open(onB);
      pb.typing(onB);
      await Future.delayed(const Duration(milliseconds: 400));
      await until(() => onA.last!.delivered, 'delivered, switch off or not');
      expect(onA.last!.read, isFalse);
      expect(pa.isTyping(onA), isFalse);
      pb.closeChat();

      // The server file never contains the words.
      pb.transport!.dispose();
      pa.send(onA, MsgKind.text, 'while you were away');
      await until(() => onA.last!.sent, 'stored for later');
      expect(onA.last!.delivered, isFalse, reason: 'their phone is off');
      for (final f in dir.listSync(recursive: true).whereType<File>()) {
        final raw = latin1.decode(f.readAsBytesSync());
        expect(raw, isNot(contains('while you were away')));
        expect(raw, isNot(contains(base64Encode(bytes('while you')))));
      }

      // The server restarts. Asha writes while it is down.
      await server.stop();
      await until(() => !pa.online, 'notices the server is gone');
      pa.send(onA, MsgKind.text, 'server was down');
      expect(onA.last!.sent, isFalse);
      server = Server(db);
      await server.start();
      await until(() => onA.last!.sent, 'sent after reconnecting');

      pb = await phone(b, 'Ravi');
      await until(() => chatWith(pb, pa)?.messages.length == 2, 'both waited');
      expect(
        [for (final m in chatWith(pb, pa)!.messages) m.body],
        ['while you were away', 'server was down'],
      );

      // However Ravi deletes, Asha keeps everything, and stays his friend.
      final onB2 = chatWith(pb, pa)!;
      pb.accept(onB2);
      final hers = onA.messages.length;
      final hersWere = onA.messages.map((m) => '${m.id}${m.body}').join();
      pb.setHidden(onB2, true);
      await pb.setPattern([0, 1, 2, 5]);
      pb.deleteMessage(onB2, onB2.messages.first);
      pb.clearChat(onB2);
      pb.deleteChat(onB2);
      await pb.resetHidden();
      await Future.delayed(const Duration(milliseconds: 600));
      expect(onA.messages.length, hers);
      expect(onA.messages.map((m) => '${m.id}${m.body}').join(), hersWere);
      expect(chatWith(pa, pb), same(onA));
      pa.send(onA, MsgKind.text, 'still friends?');
      await until(() => onB2.last?.body == 'still friends?', 'comes back');
      expect(onB2.request, isFalse, reason: 'no need to accept again');
      expect(chatWith(pb, pa), same(onB2), reason: 'a normal chat now');

      // Blocking works.
      pb.block(chatWith(pb, pa)!);
      pa.send(onA, MsgKind.text, 'hello?');
      await Future.delayed(const Duration(milliseconds: 600));
      expect(onA.last!.sent, isFalse, reason: 'their key opens nothing');
      expect(chatWith(pb, pa), isNull);
      expect(server.log.toString(), isNot(contains('failed')));
    } finally {
      await server.stop();
      pa.transport!.dispose();
      pb.transport!.dispose();
      dir.deleteSync(recursive: true);
    }
  }, timeout: const Timeout(Duration(seconds: 50)));
}
