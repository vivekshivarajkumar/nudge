import 'package:nudge/looks/all_looks.dart';
import 'package:nudge/chats/set_up.dart';
import 'package:nudge/core/tor.dart';
import 'package:nudge/core/vault.dart';
import 'package:nudge/core/updates.dart';
import 'package:nudge/stickers/pack_tab.dart';
import 'package:nudge/stickers/pack_editor.dart';
import 'package:nudge/chats/verify_contact.dart';
import 'package:nudge/widgets/verified_tick.dart';
import 'package:nudge/widgets/update_bar.dart';
import 'package:nudge/widgets/nudge_orb.dart';
import 'package:nudge/widgets/cute_icons.dart' show HeartMark;
import 'package:nudge/looks/look_chooser.dart';
import 'package:nudge/splash/welcome_screen.dart';
import 'package:nudge/widgets/wordmark.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/stickers/tray_history.dart';

import 'dart:async';

import 'package:nudge/stickers/sticker_tray.dart';
import 'package:nudge/stickers/added.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/looks/colours.dart';
import 'package:flutter/services.dart';
import 'package:nudge/chats/pattern_lock.dart';
import 'package:nudge/core/phone.dart';
import 'package:nudge/chats/add_friend.dart';
import 'package:nudge/chats/chat_screen.dart';
import 'package:nudge/core/chat_server.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/profile/log_out.dart';
import 'package:nudge/core/haptics.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/sound.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/chats/chat_themes.dart';
import 'package:nudge/chats/theme_art.dart';
import 'package:nudge/chats/friend_page.dart';
import 'package:nudge/chats/nudge_fight.dart';
import 'package:nudge/chats/reactions.dart';
import 'package:nudge/chats/reply.dart';
import 'package:nudge/faces/face.dart';
import 'package:nudge/faces/face_picker.dart';
import 'package:nudge/faces/photo.dart';
import 'package:nudge/voice/voice.dart';
import 'package:nudge/emoji/emoji_art.dart';
import 'package:nudge/emoji/emoji_view.dart';
import 'package:nudge/text/cute_names.dart';
import 'package:nudge/links/link_text.dart';
import 'package:nudge/links/video_link.dart';
import 'package:nudge/main.dart';
import 'package:nudge/home.dart';
import 'package:nudge/chats/chats_screen.dart';
import 'package:nudge/profile/profile_screen.dart';
import 'package:nudge/stickers/emoji_page.dart';
import 'package:nudge/stickers/sticker_data.dart';
import 'package:nudge/stickers/sticker_view.dart';
import 'package:nudge/stickers/sticker_shop.dart';
import 'package:nudge/text/mood.dart';
import 'package:nudge/text/word_art.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium_sumo.dart';

import 'store_kit.dart';

final account = Account.fromSeed(
  SodiumSumoInit.init() as SodiumSumo,
  Uint8List(32)..fillRange(0, 32, 7),
);
final friendId = Account.fromSeed(
  SodiumSumoInit.init() as SodiumSumo,
  Uint8List(32)..fillRange(0, 32, 9),
).id;

Future<Store> makeStore({
  bool fresh = true,
  bool samples = true,
  ChatTransport? line,
}) async =>
    await startStore(
        account,
        fresh: fresh,
        samples: samples,
        line: line == null ? null : (_) => line,
      )
      ..profile.sounds = false;

class TestUpdates extends Updates {
  TestUpdates(Account account)
    : super(account, Uri.parse('https://x.test/'), '');
  int checks = 0;
  @override
  Future<bool?> look({bool asked = false}) async => offer != null;
  @override
  Future<void> lookSometimes() async {
    checks++;
  }
}

class StickerTestFiles extends Files {
  StickerTestFiles() : super(Directory.systemTemp, account);
  @override
  Future<Uint8List?> read(String id, int parts) async =>
      File('../sticker-packs/tamil/tamil_1.webp').readAsBytesSync();
}

/// A server that answers, or not.
class FakeLine extends ChatTransport {
  final bool up;
  var closed = false;
  final IdCard? friend;
  FakeLine(this.up, {this.friend});
  @override
  IdCard? card(String peer) => friend?.id == peer ? friend : null;
  @override
  void start() => Future(() => closed ? null : online.value = up);
  @override
  dynamic noSuchMethod(Invocation i) => null;
  @override
  Future<Invite?> freshInvite({bool toShow = false, SeenAs? as}) async {
    // One that does not answer keeps you waiting first.
    if (!up) await Future.delayed(const Duration(seconds: 12));
    return up ? inviteOf(friendId) : null;
  }

  @override
  void dispose() => closed = true;
}

void main() {
  Vault.ops = 1;
  Vault.mem = 8192; // the real thing is slow on purpose
  group('servers', () {
    test('reads an address however it is written', () {
      for (final t in [
        'chat.example.com',
        ' https://Chat.Example.com/ ',
        'wss://chat.example.com/ws',
        'https://chat.example.com:443',
      ]) {
        final s = ChatServer.parse(t)!;
        expect('${s.socket}', 'wss://chat.example.com/ws', reason: t);
        expect(s.domain, 'chat.example.com');
      }
      final s = ChatServer.parse('chat.example.com:8443')!;
      expect('${s.socket}', 'wss://chat.example.com:8443/ws');
      expect((s.host, s.domain), ('chat.example.com:8443', 'chat.example.com'));
    });

    test('refuses no TLS and things that are not an address', () {
      for (final t in [
        '',
        'nudge',
        'http://chat.example.com',
        'ws://chat.example.com/ws',
        'https://me:pw@chat.example.com',
        'https://chat.example.com/other',
        'https://chat.example.com/?a=b',
        'chat example.com',
        'chat..com',
      ]) {
        expect(ChatServer.parse(t), isNull, reason: t);
      }
    });

    test('only the two official invite hosts share mailboxes', () {
      final old = ChatServer.parse('nudge.fastapps.workers.dev')!;
      final current = ChatServer.parse('nudge.turningkeys.app')!;
      expect(current.acceptsInviteFrom(old.host), isTrue);
      expect(old.acceptsInviteFrom(current.host), isTrue);
      expect(current.acceptsInviteFrom(current.host), isTrue);
      expect(old.domain, old.host);
      expect(current.domain, current.host);
      for (final other in [
        'chat.example.com',
        '${old.host}:8443',
        '${current.host}.example.org',
      ]) {
        expect(current.acceptsInviteFrom(other), isFalse);
        expect(ChatServer.parse(other)!.acceptsInviteFrom(old.host), isFalse);
      }
    });

    test('invites say which server they are for', () {
      final made = inviteOf(friendId, host: 'chat.example.com:8443');
      expect(made.link, 'https://chat.example.com:8443/add#${made.code}');
      expect(Invite.parse(made.link)!.host, 'chat.example.com:8443');
      for (final colon in [':', '%3A']) {
        final app = Invite.parse(
          'nudge://add/${made.code}?s=chat.example.com${colon}8443',
        )!;
        expect((app.id, app.host), (friendId, 'chat.example.com:8443'));
      }
    });

    test('invites carry all it takes to start, also into a group', () {
      for (final group in [false, true]) {
        final made = inviteOf(friendId, host: 'a.example.com', group: group);
        final end = group ? '?g=2' : '', more = group ? '&' : '?';
        if (group)
          expect(Invite.parse(made.link.replaceFirst('?g=2', '?g=1')), isNull);
        for (final text in [
          made.link,
          'Add me on Nudge: ${made.link}',
          'nudge://add/${made.code}$end${more}s=a.example.com',
        ]) {
          final i = Invite.parse(text)!;
          expect(
            (i.id, i.door, i.group, i.host),
            (made.id, made.door, group, 'a.example.com'),
          );
          expect(i.print, made.print);
          expect(i.secret, made.secret);
        }
      }
    });

    test('your own server is kept only once it answers', () async {
      final s = await makeStore(samples: false);
      final prefs = await SharedPreferences.getInstance();
      final to = ChatServer.parse('chat.example.com')!;
      s.dial = (_) => FakeLine(false);
      expect(await s.signIn(to), isFalse);
      expect(prefs.getString('server'), isNull);
      s.dial = (_) => FakeLine(true);
      expect(await s.signIn(to), isTrue);
      expect(prefs.getString('server'), 'chat.example.com');
      expect(await s.signIn(ChatServer.main!), isTrue);
      expect(prefs.getString('server'), isNull);
    });
  });

  testWidgets('a server that does not answer keeps you at login', (t) async {
    final s = await makeStore(samples: false);
    final lines = <FakeLine>[];
    s.dial = (_) => (lines..add(FakeLine(false))).last;
    await t.pumpWidget(ChatApp(s));
    for (var i = 0; i < 56; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.tap(find.text('Get started'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.enterText(find.byType(TextField), 'Lini');
    expect(
      find.textContaining('Using ${ChatServer.main!.host}'),
      findsOneWidget,
    );
    await t.ensureVisible(find.text('Edit'));
    await t.tap(find.text('Edit'));
    await t.pump();
    await t.enterText(find.byType(TextField).last, 'http://chat.example.com');
    await t.pump();
    await t.ensureVisible(find.text('Continue'));
    await t.tap(find.text('Continue'));
    await t.pump();
    expect(find.textContaining('Enter an address like'), findsOneWidget);
    expect(lines, isEmpty);
    await t.enterText(find.byType(TextField).last, 'chat.example.com');
    await t.pump();
    await t.ensureVisible(find.text('Continue'));
    await t.tap(find.text('Continue'));
    await t.pump();
    expect(find.text('Connecting…'), findsOneWidget);
    await t.pump(const Duration(seconds: 13));
    await t.pump();
    expect(
      find.text('No Nudge server answered at chat.example.com'),
      findsOneWidget,
    );
    expect(lines.single.closed, isTrue);
    expect(s.onboarded, isFalse);
  });

  testWidgets('logging out needs the word, then deletes everything', (t) async {
    final wiped = <String>[];
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.com/flutter_secure_storage'),
      (c) async {
        wiped.add(c.method);
        return null;
      },
    );
    final s = await makeStore();
    s.saveProfile((p) => p.name = 'Lini');
    await t.pump(const Duration(seconds: 2));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('server', 'chat.example.com');
    expect(s.log.dir.existsSync(), isTrue);
    var again = 0;
    s.restart = () async => again++;
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(
          theme: buildTheme(s.skin),
          home: Builder(
            builder: (c) => Scaffold(
              body: TextButton(
                onPressed: () => askLogOut(c),
                child: const Text('ask'),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('ask'));
    await t.pumpAndSettle();
    expect(find.text('Your friends'), findsOneWidget);
    expect(find.text('Your conversations'), findsOneWidget);
    expect(find.text('Confirm log out'), findsOneWidget);
    await t.tap(find.text('Stay'));
    await t.pumpAndSettle();
    expect(wiped, isEmpty);
    await t.tap(find.text('ask'));
    await t.pumpAndSettle();
    await t.tap(find.text('Log out'), warnIfMissed: false);
    await t.enterText(find.byType(TextField), 'nudg');
    await t.pump();
    await t.tap(find.text('Log out'), warnIfMissed: false);
    await t.pumpAndSettle();
    expect(again, 0);
    expect(wiped, isEmpty);
    await t.enterText(find.byType(TextField), 'Nudge ');
    await t.pump();
    await t.tap(find.text('Log out'));
    await t.pumpAndSettle();
    expect(again, 1);
    expect(wiped, List.filled(4, 'delete'));
    expect(prefs.getKeys(), isEmpty);
    // Nothing late may write the old account back.
    s.saveProfile((p) => p.name = 'Lini');
    await t.pump(const Duration(seconds: 2));
    expect(prefs.getKeys(), isEmpty);
    expect(s.log.dir.existsSync(), isFalse);
  });

  group('invites', () {
    test('a link has no name in it', () {
      final made = inviteOf(friendId);
      const domain = String.fromEnvironment('DOMAIN');
      final prefix = domain.isEmpty || domain == 'localhost'
          ? 'nudge://add/'
          : 'https://$domain/add#';
      expect(made.link, '$prefix${made.code}');
      expect(made.code, hasLength(131));
      expect(Invite.parse(made.link)!.id, friendId);
    });

    test('damaged, old or foreign links are refused', () {
      final code = inviteOf(friendId).code;
      expect(Invite.parse(code), isNull);
      expect(Invite.parse('nudge://add/abc?n=X'), isNull);
      expect(Invite.parse('https://example.com/add/$code'), isNull);
      expect(Invite.parse('nudge://add/${code}0'), isNull);
      expect(Invite.parse('nudge://add/${code.substring(1)}'), isNull);
      expect(Invite.parse(''), isNull);
      for (final old in [
        'nudge://add/${code.substring(3)}',
        'https://a.example.com/add#$friendId',
        'nudge://add/$friendId?s=a.example.com&k=${'A' * 22}',
      ]) {
        expect((Invite.parse(old), Invite.isOld(old)), (null, true));
      }
      expect(Invite.isOld('nudge://add/$code'), isFalse);
    });

    test('names are trimmed to a safe length', () {
      expect(cleanName('😀' * 60).runes.length, 24);
      expect(cleanName(' '), newFriend);
    });

    test('a real key makes a valid ID', () {
      expect(Invite.isValidId(account.id), isTrue);
    });
  });

  group('store', () {
    test(
      'verification requires the peer signature for this specific pair',
      () async {
        final peer = Account.fromSeed(
          SodiumSumoInit.init() as SodiumSumo,
          Uint8List(32),
        );
        final line = FakeLine(true, friend: peer.card);
        final s = await makeStore(samples: false, line: line);
        expect(s.profile.shareSeen, isFalse);
        final c = s.addFriend(inviteOf(peer.id))!;
        final good = peer.contactCode(account.id);
        expect(await s.verifyContact(c, good), Seen.waiting);
        Future<void> proof(Uint8List bytes) =>
            line.onNote(Note(NoteKind.proof, '', base64Encode(bytes), peer.id));
        await proof(peer.contactProof(friendId)); // for somebody else
        await proof(Uint8List(5261));
        expect(c.proof, isNull);
        await proof(peer.contactProof(account.id));
        expect(c.proof, isNotNull);
        for (final bad in [
          account.contactCode(peer.id),
          peer.contactCode(friendId),
          'invalid',
        ]) {
          expect(await s.verifyContact(c, bad), Seen.wrong);
        }
        expect(c.verified, isFalse);
        expect(await s.verifyContact(c, good), Seen.right);
        await s.settled();
        final copy = await makeStore(fresh: false, samples: false);
        expect(copy.visibleChats.single.verified, isTrue);
      },
    );

    test(
      'adding a friend twice keeps one chat and never reveals a hidden one',
      () async {
        final s = await makeStore();
        final before = s.visibleChats.length;
        final c = s.addFriend(inviteOf(friendId))!;
        expect(s.addFriend(inviteOf(friendId)), same(c));
        expect(s.visibleChats.length, before + 1);
        s.setHidden(c, true);
        expect(s.addFriend(inviteOf(friendId)), isNull);
      },
    );

    test('copied names are noticed, and other names are left alone', () {
      for (final copy in [
        'meera', 'MEERA', 'Meera \u2713', 'Mee\u200bra', 'Me\u3164era',
        '\u041ceera', 'M\u0435\u0435ra', 'Meera new phone', 'Mee.ra', //
      ]) {
        expect(looksLike('Meera', copy), isTrue, reason: copy);
      }
      expect(looksLike('Lini', 'Iini'), isTrue);
      for (final other in [
        'Meena',
        'Meeraj',
        'Kabir',
        '\u{1f60a}',
        newFriend,
      ]) {
        expect(looksLike('Meera', other), isFalse, reason: other);
      }
      // A vowel sign makes another name.
      expect(
        looksLike('\u092e\u0940\u0930\u093e', '\u092e\u093e\u0930\u093e'),
        isFalse,
      );
      expect(looksLike(newFriend, newFriend), isFalse);
      expect(looksLike('\u{1f60a}', '\u{1f60a}'), isFalse);
    });

    testWidgets('a request with a friend\'s name says so, unless they hide', (
      t,
    ) async {
      final line = FakeLine(true),
          s = await makeStore(samples: false, line: line);
      final friend = s.addFriend(inviteOf(friendId))!..name = 'Meera';
      final stranger = 'e' * 72;
      await line.onMessage(
        Envelope(
          stranger,
          'Meera \u2713',
          Message(MsgKind.hello, '', mine: false),
        ),
      );
      final request = s.friends.firstWhere((c) => c.request);
      await t.pumpWidget(
        StoreScope(
          store: s,
          child: MaterialApp(
            theme: buildTheme(Skin.light),
            home: ChatScreen(request),
          ),
        ),
      );
      await t.pump(const Duration(seconds: 1));
      const warning = 'This may not be the Meera you know';
      expect(find.text(warning), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);
      s.setHidden(friend, true);
      await t.pump();
      expect(find.text(warning), findsNothing);
      s.accept(request);
      expect(s.namesake(request), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 1));
    });

    testWidgets('a hidden friend\'s link answers like a broken one', (t) async {
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 2.625;
      addTearDown(t.view.reset);
      final s = await makeStore(samples: false);
      late BuildContext at;
      await t.pumpWidget(
        StoreScope(
          store: s,
          child: MaterialApp(
            theme: buildTheme(Skin.light),
            home: Scaffold(
              body: Builder(builder: (c) => (at = c, const SizedBox()).$2),
            ),
          ),
        ),
      );
      Future<List<String>> says(String link) async {
        openInvite(at, link).ignore();
        await t.pump();
        await t.pump(const Duration(milliseconds: 600));
        final out = [
          for (final w in t.widgetList<Text>(find.byType(Text))) w.data ?? '',
        ];
        await t.pump(const Duration(seconds: 6));
        await t.pumpAndSettle();
        return out;
      }

      final link = inviteOf(friendId).link;
      final broken = await says('https://nudge.fastapps.workers.dev/add#nope');
      s.setHidden(s.addFriend(inviteOf(friendId))!, true);
      final hidden = await says(link);
      expect(hidden, broken);
      expect(hidden.single, contains('not valid'));
      s.hiddenOpen = true;
      expect(await says(link), contains('Add this friend?'));
    });

    test(
      'a pending theme survives restart and ignores old or invalid changes',
      () async {
        final s = await makeStore(samples: false);
        final c = s.addFriend(inviteOf(friendId))!;
        s.setTheme(c, 1);
        s.setTheme(c, 2);
        final line = FakeLine(false);
        final restored = await makeStore(
          fresh: false,
          samples: false,
          line: line,
        );
        final chat = restored.visibleChats.single;
        expect(chat.themePending, isTrue);
        expect(chat.themeChange, c.themeChange);
        expect(chat.themeRevision, 2);
        await line.onNote(
          Note(NoteKind.themeApplied, newId(), newId(), friendId),
        );
        expect(chat.themePending, isTrue);
        await line.onNote(Note(NoteKind.theme, newId(), '3|999999', friendId));
        await line.onNote(Note(NoteKind.theme, newId(), '1|3', friendId));
        expect(chat.theme, 2);
        expect(chat.themeRevision, 2);
        await line.onNote(
          Note(NoteKind.themeApplied, newId(), c.themeChange!, friendId),
        );
        expect(chat.themePending, isFalse);
        expect(
          chat.messages.where((m) => m.kind == MsgKind.theme),
          hasLength(1),
        );
        final change = Note(NoteKind.theme, newId(), '3|1', friendId);
        await line.onNote(change);
        await line.onNote(change);
        expect(
          themeLine(chat.last!, chat),
          '${chat.title} changed the theme to Marigold',
        );
        expect(
          chat.messages.where((m) => m.kind == MsgKind.theme),
          hasLength(2),
        );
      },
    );

    test('delete for both survives restart and respects authorship and late arrivals', () async {
      final s = await makeStore(samples: false);
      final c = s.addFriend(inviteOf(friendId))!;
      s.send(c, MsgKind.nudge, Message.hand);
      s.send(c, MsgKind.nudge, Message.hand);
      final run = messageRuns(c.messages, merge: true).last;
      expect(run.length, 2);
      await s.deleteForBoth(c, run);
      final line = FakeLine(false);
      final restored = await makeStore(
        fresh: false,
        samples: false,
        line: line,
      );
      final chat = restored.visibleChats.single;
      expect(chat.pendingDeletes, run.map((m) => m.id).toSet());
      expect(chat.messages.any((m) => m.kind == MsgKind.nudge), false);
      await line.onNote(
        Note(NoteKind.retracted, newId(), run.first.id, newId()),
      );
      expect(chat.pendingDeletes.length, 2);
      await line.onNote(
        Note(NoteKind.retracted, newId(), run.first.id, friendId),
      );
      expect(chat.pendingDeletes, {run.last.id});
      restored.send(chat, MsgKind.text, 'mine');
      final mine = chat.last!;
      Future<void> retract(String id) =>
          line.onNote(Note(NoteKind.retract, newId(), id, friendId));
      await retract(mine.id);
      expect(chat.last, same(mine));
      final other = Message(MsgKind.text, 'theirs', mine: false);
      await line.onMessage(Envelope(friendId, 'Friend', other));
      expect(chat.unread, 1);
      await restored.deleteForBoth(chat, [other]);
      expect(chat.lastPlaced, same(other), reason: 'mine still waits below');
      expect(chat.last, same(mine));
      await retract(other.id);
      await retract(other.id);
      expect(chat.unread, 0);
      expect(chat.last, same(mine));
      final late = Message(MsgKind.sticker, 'yaar_1', mine: false);
      await retract(late.id);
      await line.onMessage(Envelope(friendId, 'Friend', late));
      expect(chat.message(late.id), isNull);
      expect(chat.unread, 0);
      restored.dispose();
      s.dispose();
    });

    test('everything is still there after a restart', () async {
      final s = await makeStore();
      final c = s.visibleChats.first;
      s.send(c, MsgKind.sticker, 'ta_hello');
      s.setTheme(c, 2);
      s.saveProfile(
        (p) => p
          ..name = 'Vk'
          ..vibration = false,
      );
      final again = await makeStore(fresh: false);
      final c2 = again.visibleChats.firstWhere((x) => x.id == c.id);
      expect(c2.messages.where((m) => !m.isLine).last.body, 'ta_hello');
      expect(c2.last!.kind, MsgKind.theme);
      expect(themeLine(c2.last!, c2), 'You changed the theme to Mint');
      expect(c2.theme, 2);
      expect(again.profile.vibration, isFalse);
    });

    test('hidden chats move the heart, and wait to be read', () async {
      final s = await makeStore();
      final c = s.visibleChats.first;
      final unread = c.unread;
      s.setHidden(c, true);
      s.send(c, MsgKind.text, 'hi');
      await Future.delayed(const Duration(milliseconds: 1600));
      expect(c.unread, unread + 1);
      expect(s.bellRings.value, 1);
      expect(s.secretWaiting, isTrue);
      await s.setPattern([0, 1, 2, 5]);
      expect(s.secretWaiting, isFalse);
    });

    test(
      'messages ring inside the app, hidden ones too, until told not to',
      () async {
        final s = await makeStore();
        final c = s.visibleChats.first;
        Future<Tone?> reply() async {
          s.send(c, MsgKind.text, 'hi');
          s.sounds
            ..last = null
            ..enabled = true;
          await Future.delayed(const Duration(milliseconds: 1500));
          s.sounds.enabled = false;
          return s.sounds.last;
        }

        expect(await reply(), Tone.bell);
        s.setHidden(c, true);
        expect(await reply(), Tone.bell);
        s.profile.ringForHidden = false;
        expect(await reply(), isNull);
        // The first version saved "off" for everybody, without being asked.
        final old = s.profile.toJson()
          ..remove('rh')
          ..['r'] = false;
        expect(Profile.fromJson(old).ringForHidden, isTrue);
      },
    );
  });

  test('YouTube and Instagram links are recognised, and only those', () {
    String? id(String t) => VideoLink.find(t)?.id;
    expect(id('look https://youtu.be/dQw4w9WgXcQ?si=abc'), 'dQw4w9WgXcQ');
    expect(id('https://m.youtube.com/watch?v=dQw4w9WgXcQ&t=3'), 'dQw4w9WgXcQ');
    final short = VideoLink.find('https://youtube.com/shorts/abcDEF12345')!;
    expect(short.upright, isTrue);
    expect(
      id('https://www.instagram.com/reel/C1a2B3c4D5e/?igsh=x'),
      'C1a2B3c4D5e',
    );
    expect(
      id('https://instagram.com/someone/reel/C1a2B3c4D5e/'),
      'C1a2B3c4D5e',
    );
    expect(id('https://youtube.com.evil.test/watch?v=dQw4w9WgXcQ'), isNull);
    expect(id('https://youtu.be/%22%3E%3Cscript%3E'), isNull);
    expect(id('https://www.instagram.com/someone/'), isNull);
    expect(id('no link here'), isNull);
  });

  test(
    'Nudge Friends is available without a catalog and uses unique IDs',
    () async {
      final s = await makeStore();
      s.updates = TestUpdates(s.account);
      expect(s.availablePacks, contains(friendsPack));
      expect(friendsPack.stickers.length, 8);
      for (final reply in friendsPack.stickers) {
        expect(isSticker(reply.id), isTrue);
        expect(stickerById(reply.id), same(reply));
        expect(suggestStickers(reply.words.first), contains(reply));
      }
      s.dispose();
    },
  );

  test('sticker ids are unique and words suggest stickers', () {
    final ids = [for (final p in builtInPacks) ...p.stickers.map((s) => s.id)];
    expect(ids.toSet().length, ids.length);
    List<String> hits(String t) => suggestStickers(t).map((s) => s.id).toList();
    expect(hits('Good night!'), contains('pals_4'));
    // Taken out: no longer offered, still shown in old messages.
    for (final (words, id) in [
      ('வணக்கம்', 'tamil_0'),
      ('नमस्ते', 'hindi_0'),
      ('తిన్నావా?', 'telugu_6'),
    ]) {
      expect(hits(words), isEmpty);
      expect(ids, isNot(contains(id)));
      expect(stickerById(id).id, id);
    }
    expect(
      [for (final p in packs) p.name],
      ['Panda & Chiku', 'Peachy Paws', 'Bun & Pip'],
    );
    expect(namedOf('ishq_4|Kanna'), ('ishq_4', 'Kanna'));
    expect(nameStickers, isNot(contains('ishq_4')));
    expect(hits('nothing here'), isEmpty);
    expect(hits('I am on my way!'), isEmpty);
    expect(stickerById('yaar_5').id, 'yaar_5');
    expect(hits('come over'), isEmpty);
    expect(hits("I don't love you"), isEmpty);
    expect(hits("don't cry"), contains('pals_7'));
    expect(hits('I love you. What time?'), isEmpty);
    expect(ids, isNot(contains('bb_hug')));
    expect(isSticker('bb_hug'), isTrue);
    expect(namedOf('bb_hug|Kanna'), ('bb_hug', 'Kanna'));
    for (final pack in packs) {
      for (final s in pack.stickers) {
        expect(s.illustrated, isTrue);
        if (pack.shelf == 'Flirty') expect(s.words, isEmpty);
      }
    }
  });

  testWidgets('separate local tabs, drag order and starred packs persist', (
    t,
  ) async {
    final store = await makeStore();
    store.myStickers = [
      AddedPack('Travel', ['${"a" * 32}|1'], localId: 'one'),
      AddedPack('Travel', ['${"b" * 32}|1'], localId: 'two'),
      AddedPack('Yours', ['${"c" * 32}|1']),
    ];
    await t.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: buildTheme(store.skin),
          home: Scaffold(
            body: StickerTray(
              onPick: (_) {},
              onAdded: (_) {},
              onEmoji: (_) {},
              onLink: (_) {},
              onErase: () {},
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    final first = find.byKey(const ValueKey('local:one'));
    final second = find.byKey(const ValueKey('local:two'));
    expect(t.getCenter(first).dx, lessThan(t.getCenter(second).dx));
    final drag = await t.startGesture(t.getCenter(first));
    await t.pump(const Duration(milliseconds: 600));
    for (var i = 0; i < 6; i++) {
      await drag.moveBy(const Offset(10, 0));
      await t.pump(const Duration(milliseconds: 50));
    }
    await t.pump(const Duration(milliseconds: 350));
    await drag.up();
    await t.pumpAndSettle();
    expect(store.packOrder.first, 'local:two');
    await t.tap(find.byKey(const ValueKey('pals_0')));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Add to favorites'));
    await t.pumpAndSettle();
    expect(store.packOrder.first, 'pals_0');
    final restored = await makeStore(fresh: false);
    expect(restored.favorites, contains('pals_0'));
    expect(restored.packOrder.take(3), ['pals_0', 'local:two', 'local:one']);
    expect(restored.myStickers.last.loose, isTrue);
    restored.dispose();
    await t.pumpWidget(const SizedBox());
    store.dispose();
  });

  testWidgets('find a pack by language and open it from the chat', (t) async {
    final store = await makeStore();
    final chat = store.visibleChats.first;
    await t.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: buildTheme(store.skin),
          home: ChatScreen(chat),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byTooltip('GIFs'), findsOneWidget);
    await t.tap(find.byTooltip('Sticker shop'));
    await t.pumpAndSettle();
    expect(find.byType(StickerShop), findsOneWidget);
    await t.enterText(find.byType(TextField), 'peachy');
    await t.pump();
    expect(find.text('Bun & Pip'), findsNothing);
    expect(find.text('Telugu Drama'), findsNothing);
    await t.tap(find.text('Peachy Paws'));
    await t.pumpAndSettle();
    await t.tap(find.text('Open in chat'));
    await t.pumpAndSettle();
    expect(find.text('Peachy Paws'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is StickerView && w.id == 'mochi_4'),
      findsOneWidget,
    );
  });

  test('every catalog entry has a decodable WebP asset', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final pack in packs) {
      for (final sticker in pack.stickers) {
        final data = await File(
          '../sticker-packs/${sticker.id.split('_').first}/${sticker.id}.webp',
        ).readAsBytes();
        final codec = await ui.instantiateImageCodec(
          Uint8List.sublistView(data),
        );
        final frame = await codec.getNextFrame();
        expect(
          frame.image.width,
          greaterThanOrEqualTo(250),
          reason: sticker.id,
        );
        expect(
          frame.image.height,
          greaterThanOrEqualTo(250),
          reason: sticker.id,
        );
        frame.image.dispose();
        codec.dispose();
      }
    }
  });

  testWidgets('all illustrated stickers render in the picker', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: SingleChildScrollView(
          child: Wrap(
            children: [
              for (final p in packs)
                for (final s in p.stickers) StickerView(s.id, play: true),
            ],
          ),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'update banner stays on both chat lists and out of conversations and Profile',
    (t) async {
      const events = MethodChannel('com.llfbandit.app_links/events');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        events,
        (_) async => null,
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          events,
          null,
        ),
      );
      final s = await makeStore();
      final c = s.visibleChats.first;
      final android = Phone.android;
      Phone.android = true;
      addTearDown(() => Phone.android = android);
      final updates = TestUpdates(s.account)
        ..offer = const Update(15, '1.3.6', 'A new update', 9, 'ab');
      s.updates = updates;
      await t.pumpWidget(
        StoreScope(
          store: s,
          child: MaterialApp(theme: buildTheme(s.skin), home: const Home()),
        ),
      );
      await t.pump();
      expect(updates.checks, 1);
      expect(find.text('Nudge 1.3.6 is here'), findsOneWidget);
      await s.setPattern([0, 1, 2, 5]);
      s.setHidden(c, true);
      await t.pump();
      expect(s.hiddenOpen, isTrue);
      expect(find.text('Nudge 1.3.6 is here'), findsOneWidget);
      await t.tap(find.text(c.title).first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(ChatScreen), findsOneWidget);
      expect(find.byType(UpdateBar), findsNothing);
      await t.pageBack();
      await t.pumpAndSettle();
      expect(find.byType(UpdateBar), findsOneWidget);
      await t.tap(find.text('Profile'));
      await t.pump();
      expect(find.byType(UpdateBar), findsNothing);
      await t.ensureVisible(find.text('Check for updates'));
      await t.tap(find.text('Check for updates'));
      await t.pumpAndSettle();
      await t.pump();
      expect(find.text('Nudge 1.3.6 is here'), findsOneWidget);
      await t.tap(find.byTooltip('Not now'));
      await t.pump();
      await s.lock();
      await t.pump();
      expect(find.text('Nudge 1.3.6 is here'), findsNothing);
      await t.pumpWidget(const SizedBox());
      s.dispose();
    },
  );

  test('restoring Recents discards old GIF entries', () {
    final h = TrayHistory()
      ..restore({
        'items': [
          ['gif', 'old'],
          ['sticker', 'yaar_1'],
        ],
        'placed': [],
        'uses': [],
      }, []);
    expect(h.items, [(RecentKind.sticker, 'yaar_1')]);
  });

  testWidgets(
    'Stickers shows only available packs and shares order with chat',
    (t) async {
      t.view.physicalSize = const Size(340, 680);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      const channel = MethodChannel('com.llfbandit.app_links/events');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (_) async => null,
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          null,
        ),
      );
      final s = await makeStore();
      s.myStickers.add(AddedPack('Yours', ['yaar_1']));
      s.trayHistory.remember(RecentKind.emoji, '🥰');
      await t.pumpWidget(
        StoreScope(
          store: s,
          child: MaterialApp(theme: buildTheme(s.skin), home: const Home()),
        ),
      );
      await t.pumpAndSettle();
      final tab = find.text('Stickers');
      expect(
        t.getCenter(tab).dx,
        greaterThan(t.getCenter(find.text('Chats')).dx),
      );
      expect(
        t.getCenter(tab).dx,
        lessThan(t.getCenter(find.text('Profile')).dx),
      );
      await t.tap(tab);
      await t.pumpAndSettle();
      final character = find.byWidgetPredicate(
        (w) => w is NudgeOrb && w.size == 40 && w.mood == OrbMood.wink,
      );
      expect(character, findsOneWidget);
      expect(t.getCenter(character).dy, closeTo(t.getCenter(tab.first).dy, 2));
      expect(find.text('Yours'), findsNothing);
      expect(find.text('Recents'), findsNothing);
      expect(find.text('Your stickers'), findsNothing);
      await t.tap(find.text(friendsPack.name));
      await t.pumpAndSettle();
      expect(find.byType(PackEditor), findsOneWidget);
      Navigator.of(t.element(find.byType(PackEditor))).pop();
      await t.pumpAndSettle();
      await t.tap(find.text('Add'));
      await t.pumpAndSettle();
      expect(find.text('Import from this device'), findsOneWidget);
      await t.tap(find.text('Browse sticker packs'));
      await t.pumpAndSettle();
      expect(find.byType(StickerShop), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      final handles = find.byIcon(Icons.drag_handle_rounded);
      final drag = await t.startGesture(t.getCenter(handles.first));
      await t.pump();
      await drag.moveBy(const Offset(0, 25));
      await t.pump(const Duration(milliseconds: 300));
      await drag.moveTo(t.getCenter(handles.at(1)) + const Offset(0, 20));
      await t.pump(const Duration(milliseconds: 300));
      await drag.up();
      await t.pumpAndSettle();
      expect(PackTab.ordered(s).first.name, packs.first.name);
      final copy = await makeStore(fresh: false);
      expect(PackTab.ordered(copy)[1].name, friendsPack.name);
      await t.pumpWidget(const SizedBox());
      s.dispose();
      copy.dispose();
    },
  );

  testWidgets('a scan answers clearly, and only a good one gives the tick', (
    t,
  ) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    final peer = Account.fromSeed(
      SodiumSumoInit.init() as SodiumSumo,
      Uint8List(32),
    );
    final line = FakeLine(true, friend: peer.card);
    final s = await makeStore(samples: false, line: line);
    final c = s.addFriend(inviteOf(peer.id))!;
    final name = c.title;
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(s.skin), home: VerifyContact(c)),
      ),
    );
    final page = t.state<VerifyContactState>(find.byType(VerifyContact));
    expect(find.text('Not yet'), findsNWidgets(2));
    await page.check('invalid');
    await t.pump();
    expect(find.text('Not verified'), findsOneWidget);
    expect(find.byType(VerifiedTick), findsNothing);
    // Their word alone gives no tick.
    c.verifiedMe = true;
    await page.check('invalid');
    await t.pump();
    expect(find.text('$name verified you'), findsOneWidget);
    expect(find.byType(VerifiedTick), findsNothing);
    c.verifiedMe = false;
    // Faster than the half that comes through the server.
    await page.check(peer.contactCode(account.id));
    await t.pumpAndSettle();
    expect(find.text('Almost there'), findsOneWidget);
    expect(find.text('Not verified'), findsNothing);
    expect(find.byType(VerifiedTick), findsNothing);
    line.onNote(
      Note(
        NoteKind.proof,
        '',
        base64Encode(peer.contactProof(account.id)),
        peer.id,
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Almost there'), findsNothing);
    expect(find.text('You verified $name'), findsOneWidget);
    expect(find.text('Not verified'), findsNothing);
    expect(find.byType(VerifiedTick), findsOneWidget);
    c.verifiedMe = true;
    await page.check(peer.contactCode(account.id));
    await t.pumpAndSettle();
    expect(find.text('You verified each other'), findsOneWidget);
    expect(find.text('Done'), findsNWidgets(3));
    await t.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('external pickers preserve a hidden chat for one trip only', (
    t,
  ) async {
    const events = MethodChannel('com.llfbandit.app_links/events');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      events,
      (_) async => null,
    );
    addTearDown(
      () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        events,
        null,
      ),
    );
    final s = await makeStore();
    final c = s.visibleChats.first;
    await s.setPattern([0, 1, 2, 5]);
    s.setHidden(c, true);
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(Skin.light), home: const Home()),
      ),
    );
    await t.pump();
    await t.tap(find.text(c.title).first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(ChatScreen), findsOneWidget);
    const android = MethodChannel('nudge/android');
    final oldAndroid = Phone.android;
    Phone.android = true;
    var reply = Completer<Object?>();
    var calls = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(android, (
      call,
    ) async {
      if (call.method == 'pickPhoto') return reply.future;
      if (call.method == 'pickStickers') {
        calls++;
        return reply.future;
      }
      return null;
    });
    addTearDown(() {
      Phone.android = oldAndroid;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(android, null);
    });
    await t.tap(find.byIcon(Icons.add_reaction_rounded));
    await t.pump();
    await t.pump(const Duration(milliseconds: 350));
    Future<void> lifecycle(AppLifecycleState state) async {
      t.binding.handleAppLifecycleStateChanged(state);
      await t.pump();
    }

    Future<void> leave() async {
      await lifecycle(AppLifecycleState.inactive);
      await lifecycle(AppLifecycleState.hidden);
      await lifecycle(AppLifecycleState.paused);
    }

    Future<void> resume() async {
      await lifecycle(AppLifecycleState.hidden);
      await lifecycle(AppLifecycleState.inactive);
      await lifecycle(AppLifecycleState.resumed);
    }

    final photo = s.pickIdentityPhoto();
    await t.pump();
    await leave();
    reply.complete(null);
    await t.pump();
    await resume();
    expect(await photo, isNull);
    expect(s.hiddenOpen, isTrue);
    expect(s.openChatId, c.id);
    reply = Completer<Object?>();
    await t.tap(find.text('Add stickers'));
    await t.pump();
    expect(calls, 1);
    expect(find.text('Reading sticker files…'), findsOneWidget);
    expect(find.text('Add stickers'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    await leave();
    reply.complete(null);
    await t.pump();
    await resume();
    expect(s.hiddenOpen, isTrue);
    expect(s.openChatId, c.id);
    expect(find.byType(ChatScreen), findsOneWidget);
    reply = Completer<Object?>();
    await t.tap(find.text('Add stickers'));
    await t.pump();
    expect(calls, 2);
    expect(find.text('Reading sticker files…'), findsOneWidget);
    await leave();
    await resume();
    expect(s.hiddenOpen, isTrue);
    expect(s.openChatId, c.id);
    expect(find.text('Reading sticker files…'), findsOneWidget);
    // A second trip while Android is still reading a ZIP must lock.
    await leave();
    expect(s.hiddenOpen, isFalse);
    reply.complete(0);
    await resume();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.byType(ChatScreen), findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets(
    'a screenshot overlay keeps a hidden chat open but backgrounding locks it',
    (t) async {
      const events = MethodChannel('com.llfbandit.app_links/events');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        events,
        (_) async => null,
      );
      addTearDown(
        () => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          events,
          null,
        ),
      );
      final s = await makeStore();
      final c = s.visibleChats.first;
      await s.setPattern([0, 1, 2, 5]);
      s.setHidden(c, true);
      await t.pumpWidget(
        StoreScope(
          store: s,
          child: MaterialApp(theme: buildTheme(Skin.light), home: const Home()),
        ),
      );
      await t.pump();
      await t.tap(find.text(c.title).first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.byType(ChatScreen), findsOneWidget);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
        AppLifecycleState.inactive,
      ]) {
        t.binding.handleAppLifecycleStateChanged(state);
        await t.pump();
        expect(s.hiddenOpen, isTrue);
        expect(find.byType(ChatScreen), findsOneWidget);
      }
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      expect(s.hiddenOpen, isFalse);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      expect(find.byType(ChatScreen), findsNothing);
      expect(s.visibleChats, isNot(contains(c)));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 6));
    },
  );

  testWidgets('Tor is on from the start, where the app has it', (t) async {
    expect(Profile().hideAddress, isFalse, reason: 'not here');
    Tor.here = true;
    addTearDown(() => Tor.here = false);
    expect(Profile().hideAddress, isTrue);
    // Whoever turned it off keeps it off.
    final off = Profile()..hideAddress = false;
    expect(Profile.fromJson(off.toJson()).hideAddress, isFalse);
    expect((await makeStore()).profile.hideAddress, isTrue);
  });

  testWidgets('Tor and the battery stay right above the invite', (t) async {
    final s = await makeStore();
    Tor.here = true;
    Phone.android = true;
    var free = false, asked = 0;
    const phone = MethodChannel('nudge/android');
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, (c) async {
      if (c.method == 'askBatteryFree') asked++;
      return c.method == 'batteryFree' ? free : null;
    });
    addTearDown(() {
      Tor.here = false;
      Phone.android = false;
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(phone, null);
    });
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: Builder(
          builder: (context) => MaterialApp(
            theme: buildTheme(StoreScope.of(context).skin),
            home: const Scaffold(
              body: SingleChildScrollView(
                child: Column(children: [SetUpCard(), AddressRow()]),
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1)); // it slides open
    final tor = find.text('Hide my IP through Tor');
    final time = find.text('Get nudges on time');
    final seen = find.text('Read receipts');
    Future<void> press(Finder row) async {
      await t.tap(row);
      await t.pump(const Duration(milliseconds: 400));
    }

    expect(seen, findsOneWidget);
    expect(tor, findsOneWidget);
    expect(s.profile.hideAddress, isFalse, reason: 'this phone had none');
    await press(tor);
    expect(s.profile.hideAddress, isTrue);
    expect(Profile.fromJson(s.profile.toJson()).hideAddress, isTrue);
    expect(find.text('Connecting through Tor'), findsNothing);
    expect(t.widget<Text>(tor).maxLines, 1);
    await press(tor);
    expect(s.profile.hideAddress, isFalse);
    await press(time);
    expect(asked, 1);
    expect(time, findsOneWidget, reason: 'Android has not said yes');
    free = true;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump(const Duration(seconds: 1));
    expect(time, findsNothing);
    // Android could take it back. Swiped away, it stays away.
    free = false;
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    await t.drag(time, const Offset(700, 0));
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
    expect(time, findsNothing);
    await t.drag(tor, const Offset(700, 0));
    await t.pump(const Duration(seconds: 1));
    expect(tor, findsOneWidget, reason: 'this one cannot be swiped away');
    expect(t.getTopLeft(tor).dy, greaterThan(t.getTopLeft(seen).dy));
    await press(seen);
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(seen, findsNothing);
    expect(tor, findsOneWidget, reason: 'this one always stays');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('first run: splash, welcome, profile, chats', (t) async {
    final s = await makeStore();
    WelcomeScreen.pick = (_) => 0;
    await t.pumpWidget(ChatApp(s));
    for (var i = 0; i < 56; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(Wordmark), findsOneWidget);
    expect(find.text('Choose a theme'), findsOneWidget);
    expect(find.text('No phone number needed'), findsNothing);
    for (var i = 0; i < 45; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(s.profile.style, 'bubble');
    await t.drag(find.byType(WelcomeScreen), const Offset(0, -160));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Get started'), findsOneWidget);
    await t.tap(find.text('Get started'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.enterText(find.byType(TextField), 'Lini');
    await t.pump();
    await t.ensureVisible(find.text('Continue'));
    await t.pump();
    await t.tap(find.text('Continue'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Hi Lini!'), findsOneWidget);
    await t.pump(const Duration(seconds: 2));
    expect(s.profile.name, 'Lini');
    expect(find.text('Shalini'), findsOneWidget);
    // A switch above the invite, until it is on or swiped away.
    Future<void> next(Future<void> Function() act) async {
      await act();
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 150));
      }
    }

    final seen = find.text('Read receipts');
    expect(seen, findsOneWidget);
    expect(s.profile.shareSeen, isFalse);
    await next(() => t.drag(seen, const Offset(700, 0)));
    expect(seen, findsNothing);
    expect(s.profile.shareSeen, isFalse, reason: 'swiping changes no setting');
    await next(() => t.tap(find.text('Undo')));
    expect(seen, findsOneWidget);
    await t.tap(seen);
    await t.pump(const Duration(milliseconds: 300));
    expect(seen, findsOneWidget, reason: 'one sees it switch');
    await next(() async {});
    expect(s.profile.shareSeen, isTrue);
    expect(seen, findsNothing);
    expect(Profile.fromJson(s.profile.toJson()).swiped, {'seen'});
    await t.pump(const Duration(seconds: 6));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Profile'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Invite friends'), findsOneWidget);
    Container frame() => t.widget<Container>(
      find
          .ancestor(
            of: find.byType(ProfilePicture).first,
            matching: find.byType(Container),
          )
          .first,
    );
    expect(creatureOf(s.profile.face), isNotNull);
    expect(Profile.fromJson(s.profile.toJson()).face, s.profile.face);
    expect(frame().decoration, isA<BoxDecoration>());
    s.saveProfile((p) => p.face = 'orb-mint~2');
    await t.pump();
    expect(frame().decoration, isA<BoxDecoration>());
    s.saveProfile((p) => p.face = firstFace);
    await t.pump();
    expect(frame().decoration, isNull);
    expect(frame().padding, isNull);
    await t.tap(find.byType(ProfilePicture).first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await t.tap(find.byType(CloseButton));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Dark mode'), findsOneWidget);
    expect(find.byTooltip('Show my code'), findsOneWidget);
    expect(find.byTooltip('Copy invite link'), findsOneWidget);
    for (final label in [
      'Sounds',
      'Vibration',
      'Hear the chime',
      'Privacy defaults',
      'Ring for hidden chats',
      'Hide names and messages',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    await t.ensureVisible(find.text('Vibration'));
    await t.tap(find.text('Vibration'));
    await t.pump();
    expect(s.profile.vibration, isFalse);
    await t.tap(find.text('Vibration'));
    await t.pump();
    await t.ensureVisible(find.text('Advanced settings'));
    await t.tap(find.text('Advanced settings'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Sounds'), findsNothing);
    expect(find.text('Read receipts'), findsNothing);
    expect(find.text('Log out'), findsNothing);
    final server = t.getCenter(find.text('Server'));
    final label = t.getCenter(find.text(ChatServer.main!.host));
    expect(label.dx, greaterThan(server.dx));
    expect(label.dy, closeTo(server.dy, 2));
    // Only Android tells an app what it uses.
    expect(find.text('Battery report'), findsNothing);
    expect(find.text('Licenses'), findsOneWidget);
    await t.pageBack();
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Log out'), findsOneWidget);
    // The colours open from the header, before the button for a new group.
    await t.tap(find.text('Chats'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(s.profile.look, isNot(2));
    await t.tap(find.byTooltip('Colours'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.bySemanticsLabel('Mojito'));
    // It slides to the middle, and then the colour spreads.
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
    expect(s.profile.look, 2);
    await t.tap(find.byTooltip('Close colours'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(LookChooser), findsNothing);
    // Only the arrow opens themes.
    await t.tap(find.byType(Wordmark));
    await t.pump(const Duration(milliseconds: 80));
    await t.tap(find.byType(Wordmark));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(LookChooser), findsNothing);
    await t.tap(find.text('Chats'));
    await t.pump(const Duration(milliseconds: 80));
    await t.tap(find.text('Chats'));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(LookChooser), findsNothing);
    await t.tap(find.byTooltip('Choose theme'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(LookChooser), findsOneWidget);
    await t.tapAt(t.getCenter(find.byType(LookChooser)));
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(LookChooser), findsNothing);
    expect(s.profile.look, 2);
    expect(t.takeException(), isNull);
  });

  test(
    'real installs have no sample chats, even after an old version',
    () async {
      expect((await makeStore(samples: false)).visibleChats, isEmpty);
      final old = await makeStore();
      old.togglePin(old.visibleChats.first);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final now = await makeStore(fresh: false, samples: false);
      expect(now.visibleChats, isEmpty);
    },
  );

  test('individual blur survives restart and stays off the wire', () async {
    final s = await makeStore(samples: false);
    final c = s.addFriend(inviteOf(friendId))!;
    final first = Message(MsgKind.sticker, 'mochi_4', mine: true);
    final second = Message(MsgKind.sticker, first.body, mine: true);
    c.messages.addAll([first, second]);
    final before = Envelope.encode(first, 'Asha', firstFace);
    s.toggleBlur(first);
    expect(Envelope.encode(first, 'Asha', firstFace), before);
    await s.settled();
    final restored = await makeStore(fresh: false, samples: false);
    final chat = restored.chatById(c.id)!;
    expect(chat.message(first.id)!.blurred, isTrue);
    expect(chat.message(second.id)!.blurred, isFalse);
    restored.toggleBlur(chat.message(first.id)!);
    await restored.settled();
    final again = await makeStore(fresh: false, samples: false);
    expect(again.chatById(c.id)!.message(first.id)!.blurred, isFalse);
    again.dispose();
    restored.dispose();
    s.dispose();
  });

  testWidgets('blur a single sticker, keep its twin visible and undo', (
    t,
  ) async {
    t.view.physicalSize = const Size(410, 950);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final s = await makeStore(samples: false);
    final c = s.addFriend(inviteOf(friendId))!;
    final first = Message(MsgKind.sticker, 'mochi_4', mine: false);
    final second = Message(MsgKind.sticker, first.body, mine: true);
    final reply = Message(MsgKind.text, 'hello', mine: true, reply: first.id);
    c.messages.addAll([first, second, reply]);
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(s.skin), home: ChatScreen(c)),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    final blur = find.byTooltip('Blur this message');
    final reveal = find.byTooltip('Unblur this message');
    final received = find.byKey(ValueKey(first.id));
    final button = find.descendant(of: received, matching: blur);
    expect(blur, findsNWidgets(2));
    expect(t.getSize(button).shortestSide, greaterThanOrEqualTo(44));
    final quote = find.descendant(
      of: find.byType(Quote),
      matching: find.byType(StickerView),
    );
    expect(quote, findsOneWidget);
    await t.tap(button);
    await t.pump(const Duration(milliseconds: 350));
    expect(first.blurred, isTrue);
    expect(second.blurred, isFalse);
    expect(reply.blurred, isFalse);
    expect(reveal, findsOneWidget);
    expect(blur, findsOneWidget);
    expect(quote, findsNothing);
    expect(
      find.descendant(
        of: received,
        matching: find.byWidgetPredicate(
          (w) => w is Opacity && w.opacity == 0 && w.child is StickerView,
        ),
      ),
      findsOneWidget,
    );
    // The blurred art deliberately ignores touches, even at its centre.
    await t.tapAt(
      t.getCenter(
        find.descendant(of: received, matching: find.byType(StickerView)),
      ),
    );
    await t.pump(const Duration(milliseconds: 550));
    expect(find.text('Save sticker'), findsNothing);
    await t.tap(reveal);
    await t.pump(const Duration(milliseconds: 350));
    expect(first.blurred, isFalse);
    expect(first.myReaction, isNull);
    expect(quote, findsOneWidget);
    expect(blur, findsNWidgets(2));
    final count = c.messages.length;
    await t.tap(button);
    await t.pump(const Duration(milliseconds: 80));
    await t.tap(button);
    await t.pump(const Duration(milliseconds: 350));
    expect(c.messages, hasLength(count), reason: 'no nudge');
    expect(first.myReaction, isNull);
    expect(first.blurred, isTrue);
    await t.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets(
    'a covered sticker follows every chat theme without revealing it',
    (t) async {
      final s = await makeStore(samples: false);
      final c = s.addFriend(inviteOf(friendId))!;
      final m = Message(MsgKind.sticker, 'orbs_laugh', mine: false);
      c.messages.add(m);
      s.toggleBlur(m);
      await t.pumpWidget(
        StoreScope(
          store: s,
          child: MaterialApp(theme: buildTheme(s.skin), home: ChatScreen(c)),
        ),
      );
      for (final (index, theme) in chatThemes.indexed) {
        s.setTheme(c, index);
        await t.pump();
        final cover = find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is MessageCover,
        );
        final painter = t.widget<CustomPaint>(cover).painter! as MessageCover;
        expect(painter.art, theme.art, reason: theme.name);
        expect(m.blurred, isTrue);
        expect(find.byTooltip('Unblur this message'), findsOneWidget);
        expect(t.takeException(), isNull, reason: theme.name);
      }
      await t.pumpWidget(const SizedBox());
      s.dispose();
    },
  );

  testWidgets('only visual messages offer individual blur', (t) async {
    final s = await makeStore(samples: false);
    final c = s.addFriend(inviteOf(friendId))!;
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(s.skin), home: ChatScreen(c)),
      ),
    );
    for (final (kind, body, visual) in [
      (MsgKind.text, 'Hello', false),
      (MsgKind.text, '😂', true),
      (MsgKind.text, 'https://giphy.com/gifs/hello-abc123', true),
      (MsgKind.text, 'https://youtu.be/dQw4w9WgXcQ', true),
      (MsgKind.words, 'party|hello', true),
      (MsgKind.nudge, '', false),
    ]) {
      final m = Message(kind, body, mine: true);
      c.messages
        ..clear()
        ..add(m);
      s.saveProfile((p) => p.name = 'Asha');
      await t.pump();
      expect(
        find.byTooltip('Blur this message'),
        visual ? findsOneWidget : findsNothing,
        reason: body,
      );
      if (visual) {
        await t.tap(find.byTooltip('Blur this message'));
        await t.pump(const Duration(milliseconds: 350));
        expect(m.blurred, isTrue);
      }
    }
    await t.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('chat sends a sticker, a nudge and text', (t) async {
    final s = await makeStore();
    final c = s.visibleChats.last;
    final before = c.messages.length;
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(Skin.light), home: ChatScreen(c)),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(
      find.byWidgetPredicate(
        (w) => w is StickerView && w.id == 'orbs_laugh' && w.play,
      ),
    );
    await t.pump();
    expect(c.last!.body, 'orbs_laugh');
    await t.tap(find.byKey(const ValueKey('pals_0')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(
      find.byWidgetPredicate(
        (w) => w is StickerView && w.id == 'pals_2' && !w.play,
      ),
    );
    await t.pump();
    expect(c.last!.body, 'pals_2');
    s.send(c, MsgKind.nudge, '');
    await t.pump();
    expect(c.last!.kind, MsgKind.nudge);
    await t.enterText(find.byType(TextField), 'hello');
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byType(WordArt), findsWidgets);
    await t.tap(find.byTooltip('Send'));
    await t.pump();
    expect(c.last!.body, 'hello');
    expect(c.messages.length, before + 4);
    await t.pump(const Duration(seconds: 2)); // sample replies arrive
    expect(c.last!.mine, isFalse);
    expect(t.takeException(), isNull);
  });

  test(
    'mixed Recents and pack ranking survive restart without hidden activity',
    () async {
      final s = await makeStore(samples: false);
      final c = s.addFriend(inviteOf(friendId))!;
      final local = AddedPack('Test', ['${newId()}|1'], localId: 'sample');
      s.myStickers.add(local);
      s.send(c, MsgKind.added, local.stickers.single);
      s.send(c, MsgKind.sticker, 'pals_1');
      s.send(c, MsgKind.sticker, 'tiny_1');
      s.send(c, MsgKind.sticker, 'tiny_1');
      s.send(c, MsgKind.text, 'hello 🥰');
      s.send(c, MsgKind.text, 'https://giphy.com/gifs/hello-abc123?tracking=1');
      s.trayHistory.placed.add('yaar_0');
      s.setHidden(c, true);
      s.send(c, MsgKind.sticker, 'mochi_2');
      s.rememberEmoji(c, '💕');
      final copy = await makeStore(fresh: false, samples: false);
      final history = copy.trayHistory;
      expect(history.items, [
        (RecentKind.emoji, '🥰'),
        (RecentKind.sticker, 'tiny_1'),
        (RecentKind.sticker, 'pals_1'),
        (RecentKind.sticker, local.stickers.single),
      ]);
      expect(history.scores(), {'local:sample': 1, 'pals_0': 1, 'tiny_0': 2});
      expect(
        history.ranked(
          ['pals_0', 'mochi_0', 'yaar_0', 'tiny_0', 'local:sample'],
          {'mochi_0'},
          history.scores(),
        ),
        ['mochi_0', 'tiny_0', 'yaar_0', 'pals_0', 'local:sample'],
      );
      await copy.removeStickers(copy.myStickers.single);
      expect(history.items.length, 3);
      expect(history.scores().containsKey('local:sample'), false);
      copy.clearRecents();
      expect(history.items, isEmpty);
      copy.dispose();
      s.dispose();
    },
  );

  testWidgets(
    'tap a received sticker, save it, send it again and open Recents',
    (t) async {
      t.view.physicalSize = const Size(1080, 2400);
      t.view.devicePixelRatio = 2.625;
      addTearDown(t.view.reset);
      final s = await makeStore(samples: false);
      final c = s.addFriend(inviteOf(friendId))!;
      final m = Message(MsgKind.sticker, 'tamil_1', mine: false);
      c.messages.add(m);
      await t.pumpWidget(
        StoreScope(
          store: s,
          child: MaterialApp(theme: buildTheme(s.skin), home: ChatScreen(c)),
        ),
      );
      await t.pumpAndSettle();
      final received = find.byWidgetPredicate(
        (w) => w is StickerView && w.id == 'tamil_1' && w.size == 150,
      );
      await t.tap(received);
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      await t.tap(find.text('Save sticker'));
      await t.pumpAndSettle();
      expect(s.hasSticker(m.body), isTrue);
      expect(m.myReaction, isNull);
      await t.pump(const Duration(seconds: 5));
      await t.pumpAndSettle();
      await t.tap(find.byIcon(Icons.add_reaction_rounded));
      await t.pumpAndSettle();
      await t.tap(find.byType(TraySticker).first);
      await t.pumpAndSettle();
      expect((c.last!.kind, c.last!.body), (MsgKind.sticker, m.body));
      await t.tap(find.byIcon(Icons.history_rounded));
      await t.pumpAndSettle();
      expect(find.text('Recents'), findsOneWidget);
      expect(find.byType(TraySticker), findsOneWidget);
      await t.tap(find.text('Clear'));
      await t.pumpAndSettle();
      expect(s.trayHistory.items, isEmpty);
      await t.pumpWidget(const SizedBox());
      s.dispose();
    },
  );

  testWidgets('custom sticker double tap reacts and single tap saves once', (
    t,
  ) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    final s = await makeStore(samples: false);
    s.files = StickerTestFiles();
    final c = s.addFriend(inviteOf(friendId))!;
    final m = Message(MsgKind.added, '${newId()}|1', mine: false);
    c.messages.add(m);
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(s.skin), home: ChatScreen(c)),
      ),
    );
    await t.pumpAndSettle();
    final received = find.byType(AddedSticker);
    await t.tap(received);
    await t.pump(const Duration(milliseconds: 80));
    await t.tap(received);
    await t.pump(const Duration(seconds: 2));
    expect(m.myReaction, NudgeEmoji.love.text);
    expect(find.text('Save sticker'), findsNothing);
    Future<void> preview() async {
      await t.tap(received);
      await t.pump(const Duration(milliseconds: 350));
      await t.pump(const Duration(milliseconds: 450));
    }

    await preview();
    await t.tap(find.text('Save sticker'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(s.myStickers.single.stickers, [m.body]);
    await preview();
    expect(find.text('Already in your stickers'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('emojis go into the message, erase whole, and send', (t) async {
    final s = await makeStore();
    final c = s.visibleChats.last;
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(Skin.light), home: ChatScreen(c)),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.bySemanticsLabel('Emojis'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    String typed() =>
        t.widget<TextField>(find.byType(TextField)).controller!.text;
    expect(
      find.bySemanticsLabel('Love').evaluate().length,
      lessThanOrEqualTo(1),
    );
    expect(find.text('🥰'), findsOneWidget, reason: 'the usual one');
    await t.tap(find.text('🥰'));
    await t.pump();
    await t.tap(find.text('❤️').first);
    await t.pump();
    expect(typed(), '🥰❤️');
    expect(s.trayHistory.items, [
      (RecentKind.emoji, '❤️'),
      (RecentKind.emoji, '🥰'),
    ]);
    await t.tap(find.byTooltip('Erase'));
    await t.pump();
    expect(typed(), '🥰');
    await t.tap(find.byTooltip('Send'));
    await t.pump();
    expect((c.last!.kind, c.last!.body), (MsgKind.text, '🥰'));
    expect(typed(), '');
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 2));
  });

  test('only a few lone emojis are shown big', () {
    expect(isBigEmoji('👩‍❤️‍👨 ❤️🥰'), isTrue);
    expect(isBigEmoji('🇮🇳'), isTrue);
    expect(isBigEmoji('❤️❤️❤️❤️'), isFalse);
    expect(isBigEmoji('hi ❤️'), isFalse);
    expect(isBigEmoji('123'), isFalse);
    expect(isBigEmoji(' '), isFalse);
    final all = [for (final e in NudgeEmoji.values) e.text];
    expect(
      all.where((e) => !isBigEmoji(e) || e.characters.length != 1),
      isEmpty,
    );
    expect(all.toSet().length, all.length);
    for (final e in NudgeEmoji.values) {
      expect(NudgeEmoji.of(e.text), e);
      expect(NudgeEmoji.of(e.usual), isNull, reason: 'stays the usual one');
    }
    for (final g in emojiGroups.values) {
      expect(g.split(' ').where((e) => !isBigEmoji(e)), isEmpty);
    }
  });

  test('Dusk is first for new profiles and saved looks keep their IDs', () {
    final profile = Profile();
    expect(looks[profile.look], dusk);
    expect(shownLooks.first, dusk);
    expect(profile.face, firstFace);
    expect(isFace(profile.face), isTrue);
    expect(Profile.fromJson(profile.toJson()..remove('l')).look, profile.look);
    for (final (i, name) in const [
      'Candy',
      'Mango',
      'Mojito',
      'Monsoon',
      'Lavender',
      'Jamun',
      'Valentine',
      'Sunrise',
      'Peacock',
      'Chai',
      'Galaxy',
      'Cricket',
      'Breeze',
    ].indexed) {
      final old = Profile.fromJson(
        profile.toJson()
          ..['l'] = i
          ..['f'] = 'heart-love',
      );
      expect(looks[old.look].name, name);
      expect(old.face, 'heart-love');
    }
    final skin = Skin.of(dusk);
    expect(chatThemes.first.painter(skin), isNull);
    expect(chatThemes[1].painter(skin), isNotNull);
    expect(chatThemes.first.painter(Skin.of(looks.first)), isNotNull);
    for (final c in [...skin.backdrop, ...skin.actionGradient!.colors]) {
      expect(1.05 / (c.computeLuminance() + .05), greaterThan(4.5));
    }
  });

  test('every theme is offered once, with its own mark', () {
    expect(shownLooks.toSet(), looks.toSet());
    expect(shownLooks.length, looks.length);
    expect(looks[6].name, 'Valentine');
    expect(looks.map((l) => l.symbol).toSet().length, looks.length);
    for (final l in looks) {
      final white = 1.05 / (l.strong.computeLuminance() + .05);
      expect(white, greaterThan(4.5), reason: l.name);
    }
  });

  test('chat themes keep their places, and text on them can be read', () {
    expect(chatThemes.take(4).map((t) => t.name), [
      'Plain',
      'Marigold',
      'Mint',
      'Midnight',
    ]);
    expect(chatThemes.where((t) => t.art?.isHearts ?? false).length, 12);
    // Phones save a theme by its place.
    expect(chatThemes[15].name, 'Golden');
    expect(chatThemes.map((t) => t.name).toSet().length, chatThemes.length);
    expect(
      chatThemes.map((t) => t.art).nonNulls.toSet(),
      ThemeArt.values.toSet(),
    );
    double contrast(Color a, Color b) {
      final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
      return x > y ? x / y : y / x;
    }

    for (final t in chatThemes.where((t) => t.art != null)) {
      final s = t.skin!;
      expect(
        contrast(Colors.white, s.strong),
        greaterThan(4.5),
        reason: t.name,
      );
      expect(contrast(s.ink, s.card), greaterThan(7), reason: t.name);
      for (final page in t.page!) {
        expect(contrast(s.muted, page), greaterThan(4.5), reason: t.name);
        for (final tint in t.tints) {
          final behind = Color.alphaBlend(tint, page);
          expect(contrast(s.muted, behind), greaterThan(3), reason: t.name);
        }
        expect(contrast(s.accent, page), greaterThan(3), reason: t.name);
      }
    }
  });

  test('a deleted hidden chat comes back as a normal one', () async {
    final s = await makeStore();
    final c = s.visibleChats.first;
    c.messages.add(Message(MsgKind.text, 'secret', mine: false));
    s.setHidden(c, true);
    s.deleteChat(c);
    expect(s.friends, isNot(contains(c)), reason: 'still nobody can tell');
    final kept = Chat.fromJson(c.toJson());
    expect(kept.unhide, isTrue);
    expect(kept.lastMine, isFalse);
    expect(kept.lastAt, isNotNull);
    expect('${c.toJson()}', isNot(contains('secret')));
    s.hiddenOpen = true;
    s.send(c, MsgKind.text, 'hi again');
    await s.lock();
    expect(s.visibleChats, contains(c));
    expect(c.hidden, isFalse);
    // Hidden again by hand, it stays hidden.
    s.setHidden(c, true);
    s.send(c, MsgKind.text, 'psst');
    expect(c.hidden, isTrue);
    s.dispose();
  });

  testWidgets('Profile fits a small phone with large text', (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final s = await makeStore(samples: false);
    s.saveProfile((p) => p.name = 'Meenakshi Sundareswaran');
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(
          theme: buildTheme(s.skin),
          home: const ProfileScreen(),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
    // All of it is above the settings, in the same place as the photo.
    final settings = t.getTopLeft(find.text('Notifications')).dy;
    for (final f in [
      find.textContaining('another ID'),
      find.text('Invite friends'),
      find.byTooltip('Show my code'),
      find.byTooltip('Copy invite link'),
    ]) {
      expect(t.getBottomLeft(f).dy, lessThan(settings));
    }
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    s.dispose();
  });

  test('legacy d flag does not override light mode', () {
    final old = Profile(name: 'Vk').toJson()
      ..['d'] = true
      ..['an'] = true;
    expect(Profile.fromJson(old).toJson().keys, isNot(contains('d')));
    for (final look in looks) {
      expect(Skin.of(look).isLight, isTrue, reason: look.name);
    }
  });

  test('last seen reads naturally and is kept', () {
    final now = DateTime(2026, 12, 26, 19);
    String ago(Duration d) => lastSeenText(now.subtract(d), now);
    expect(ago(const Duration(seconds: 20)), 'Last seen just now');
    expect(ago(const Duration(minutes: 1)), 'Last seen 1 min ago');
    expect(ago(const Duration(minutes: 20)), 'Last seen 20 mins ago');
    expect(ago(const Duration(minutes: 65)), 'Last seen 1 hr ago');
    expect(ago(const Duration(hours: 5)), 'Last seen 5 hrs ago');
    expect(ago(const Duration(days: 1)), 'Last seen 1 day ago');
    expect(ago(const Duration(days: 8)), 'Last seen 1 week ago');
    expect(ago(const Duration(days: 90)), 'Last seen a while ago');
    final c = Chat('a' * 64, 'x', 'hello', lastSeen: now, mergeNudges: false);
    final again = Chat.fromJson(c.toJson());
    expect(again.lastSeen, now);
    expect(again.mergeNudges, isFalse);
  });

  test('links are found and always safe to open', () {
    List<String?> open(String t) => [
      for (final (_, u) in splitLinks(t))
        if (u != null) '$u',
    ];
    expect(open('see https://a.in/x?y=1. ok'), ['https://a.in/x?y=1']);
    expect(open('(www.b.com)'), ['https://www.b.com']);
    expect(open('http://c.com/p'), ['https://c.com/p']);
    expect(open('javascript:alert(1) file:///etc intent://x'), isEmpty);
    const text = 'hi www.b.com, and https://a.in/ bye';
    expect(splitLinks(text).map((p) => p.$1).join(), text);
  });

  testWidgets('swiping a message answers it, for one message', (t) async {
    final s = await makeStore();
    final c = s.visibleChats.last;
    s.send(c, MsgKind.text, 'coffee at six');
    final asked = c.last!;
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(Skin.light), home: ChatScreen(c)),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    await t.drag(find.text('coffee at six'), const Offset(120, 0));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byTooltip('Do not reply'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'yes');
    await t.pump();
    await t.tap(find.byTooltip('Send'));
    await t.pump();
    final answer = c.messages.lastWhere((m) => m.body == 'yes');
    expect(answer.reply, asked.id);
    expect(Message.fromJson(answer.toJson()).reply, asked.id);
    expect(find.text('coffee at six'), findsNWidgets(2));
    expect(find.byTooltip('Do not reply'), findsNothing);
    s.deleteMessage(c, asked);
    await t.pump();
    expect(find.text('This message was deleted'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 2));
  });

  test('sounds and vibration are switched separately', () async {
    final s = await makeStore();
    final c = s.visibleChats.last;
    s.saveProfile((p) => p.sounds = false);
    Haptics.last = null;
    s.send(c, MsgKind.text, 'a');
    expect((s.sounds.last, Haptics.last), (null, Haptic.tick));
    s.send(c, MsgKind.nudge, '');
    expect(Haptics.last, Haptic.nudge);
    s.saveProfile((p) => p.vibration = false);
    Haptics.last = null;
    s.send(c, MsgKind.nudge, '');
    expect(Haptics.last, isNull);
    expect(Profile.fromJson(s.profile.toJson()).vibration, isFalse);
    s.saveProfile((p) => p.vibration = true);
  });

  test('emojis are suggested only for a clear feeling', () {
    String of(String t) => suggestEmojis(t).firstOrNull ?? '';
    const right = {
      'I am so sad': '😢',
      'im really happyyyy!!': '😊',
      "I'm not happy": '😢',
      'main khush nahi hoon': '😢',
      "don't cry": '🤗',
      'are you sad?': '🤗',
      'hahaha': '😂',
      'I miss you': '🥺',
      'happy birthday da': '🥳',
      'good night, love you': '❤️',
      'romba kovam': '😡',
      'I was sad. Now I am happy': '😊',
      // Nothing plain enough to answer.
      'ok': '',
      'reached home': '',
      'the crybaby scene': '',
      'I am not angry': '',
      "I don't love it": '',
      'happy but also sad': '',
      'I am sad 😢': '',
      'the film is sad. come at six': '',
      '': '',
    };
    expect({for (final t in right.keys) t: of(t)}, right);
    for (final t in [
      ...right.keys,
      'thanks',
      'gn',
      'gm',
      'congrats',
      'tired',
    ]) {
      expect(
        suggestEmojis(t).where((e) => NudgeEmoji.like(e) == null),
        isEmpty,
      );
    }
  });

  test('a chosen emoji replaces the feeling and keeps the rest', () {
    const right = {
      'I am so sad': 'X',
      'I miss you': 'X',
      'not happy': 'X',
      "don't cry": 'X',
      'good night, love you': 'good night, X',
      'thanks for the coffee': 'X for the coffee',
      'come soon, I am hungry!': 'come soon, I am X!',
      'I was sad. Now I am happy': 'I was sad. Now I am X',
      'main khush nahi hoon': 'X',
      'are you sad?': 'are you sad? X',
    };
    expect({for (final t in right.keys) t: withFeeling(t, 'X')}, right);
  });

  testWidgets('a suggested emoji takes the place of the words', (t) async {
    final s = await makeStore();
    final c = s.visibleChats.last;
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(Skin.light), home: ChatScreen(c)),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    await t.enterText(find.byType(TextField), 'I am so sad');
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.bySemanticsLabel('Add 🥺'));
    await t.pump();
    final field = t.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, '🥺');
    expect(
      find.bySemanticsLabel('Add 💔'),
      findsNothing,
      reason: 'one is enough',
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('only sent messages offer Delete for both', (t) async {
    final s = await makeStore(samples: false);
    final c = s.addFriend(inviteOf(friendId))!;
    s.send(c, MsgKind.text, 'sent text');
    final sent = c.last!;
    c.messages.add(Message(MsgKind.text, 'received text', mine: false));
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(Skin.light), home: ChatScreen(c)),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    Future<void> menu(String text) async {
      await t.longPress(find.text(text));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.text('Delete'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Delete for me'), findsOneWidget);
    }

    await menu('received text');
    expect(find.text('Delete for both'), findsNothing);
    await t.tap(find.text('Delete for me'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(c.pendingDeletes, isEmpty);
    await menu('sent text');
    await t.tap(find.text('Delete for both'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(c.pendingDeletes, {sent.id});
    expect(c.message(sent.id), isNull);
    await t.pumpWidget(const SizedBox());
    s.dispose();
  });

  testWidgets('a long press reacts, changes and takes back', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    final s = await makeStore();
    final c = s.visibleChats.last;
    s.send(c, MsgKind.text, 'coffee at six');
    final m = c.last!;
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(Skin.light), home: ChatScreen(c)),
      ),
    );
    await t.pump(const Duration(seconds: 2));
    Future<void> press(String emoji) async {
      await t.longPress(find.text('coffee at six'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      expect(find.text('Reply'), findsOneWidget);
      await t.tap(find.bySemanticsLabel('React $emoji'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
    }

    final laugh = NudgeEmoji.laugh.text, love = NudgeEmoji.love.text;
    await press(laugh);
    expect(m.myReaction, laugh);
    expect(find.byType(ReactionChip), findsOneWidget);
    expect(Message.fromJson(m.toJson()).myReaction, laugh);
    await press(love);
    expect(m.myReaction, love);
    await press(love);
    expect(m.myReaction, isNull);
    expect(find.byType(ReactionChip), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('the emojis stay on the pressed message', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    final s = await makeStore();
    final c = s.visibleChats.last;
    s.send(c, MsgKind.text, 'coffee at six');
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(Skin.light), home: ChatScreen(c)),
      ),
    );
    await t.showKeyboard(find.byType(TextField));
    t.view.viewInsets = const FakeViewPadding(bottom: 850);
    await t.pump(const Duration(seconds: 2));
    await t.longPress(find.text('coffee at six'));
    await t.pump(const Duration(seconds: 1));
    double gap() =>
        t.getTopLeft(find.text('coffee at six')).dy -
        t.getBottomLeft(find.bySemanticsLabel(RegExp('^React ')).first).dy;
    expect(gap(), inInclusiveRange(0, 40));
    expect(t.testTextInput.isVisible, isTrue, reason: 'keyboard stays');
    final before = t.getTopLeft(find.text('coffee at six')).dy;
    t.view.viewInsets = FakeViewPadding.zero; // the keyboard closes
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.getTopLeft(find.text('coffee at six')).dy, greaterThan(before));
    expect(gap(), inInclusiveRange(0, 40));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets(
    'the chat list picture opens its chat and the header picture zooms',
    (t) async {
      final s = await makeStore();
      final c = s.visibleChats.first;
      await t.pumpWidget(
        StoreScope(
          store: s,
          child: MaterialApp(
            theme: buildTheme(s.skin),
            home: Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))),
          ),
        ),
      );
      await t.pump(const Duration(seconds: 1));
      final picture = find.byWidgetPredicate(
        (w) => w is ProfilePicture && w.name == c.title,
      );
      expect(
        find.bySemanticsLabel('View profile picture of ${c.title}'),
        findsNothing,
      );
      await t.longPressAt(t.getCenter(picture));
      await t.pumpAndSettle();
      expect(find.text('Delete chat'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tapAt(t.getCenter(picture));
      await t.pumpAndSettle();
      expect(t.widget<ChatScreen>(find.byType(ChatScreen)).chat, same(c));
      expect(find.byType(InteractiveViewer), findsNothing);
      await t.tap(picture);
      await t.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 6));
    },
  );

  testWidgets('hidden chats stand out, and only while they show', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    final s = await makeStore();
    final c = s.visibleChats.first;
    await s.setPattern([0, 1, 2, 5]);
    s.setHidden(c, true);
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(
          theme: buildTheme(Skin.hidden),
          home: Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    final badge = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == 'Hidden chat',
    );
    expect(badge, findsOneWidget);
    expect(find.text(c.title), findsOneWidget);
    // The badge and picture belong to the same chat row.
    await t.tapAt(t.getCenter(badge));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(t.widget<ChatScreen>(find.byType(ChatScreen)).chat, same(c));
    expect(find.byType(InteractiveViewer), findsNothing);
    await t.pageBack();
    await t.pump();
    await t.pump(const Duration(seconds: 1));

    await s.lock();
    await t.pump(const Duration(seconds: 1));
    expect(badge, findsNothing);
    expect(find.text(c.title), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('two taps on a message are a heart, not a nudge', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    final s = await makeStore();
    final c = s.visibleChats.last;
    s.send(c, MsgKind.text, 'coffee at six');
    final m = c.last!;
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(Skin.light), home: ChatScreen(c)),
      ),
    );
    await t.pump(const Duration(seconds: 2));
    final before = c.messages.length;
    for (var i = 0; i < 2; i++) {
      await t.tap(find.text('coffee at six'));
      await t.pump(const Duration(milliseconds: 80));
      await t.tap(find.text('coffee at six'));
      await t.pump(const Duration(milliseconds: 400));
      expect(m.myReaction, NudgeEmoji.love.text, reason: 'again keeps it');
      expect(s.hearts.value!.$1, m.id);
      final icon = t.widget<EmojiView>(
        find.descendant(
          of: find.byType(ReactionChip),
          matching: find.byType(EmojiView),
        ),
      );
      expect(icon.emoji, NudgeEmoji.love.text);
      expect(icon.kylo, isTrue, reason: 'the character, not a plain heart');
      await t.pump(const Duration(seconds: 2));
    }
    expect(c.messages.length, before);
    expect(t.takeException(), isNull);
  });

  testWidgets('contact shortcuts keep the draft and nudge the right friend', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final store = await makeStore();
    final chat = store.visibleChats.first;
    await t.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: buildTheme(Skin.light),
          home: ChatScreen(chat),
        ),
      ),
    );
    Future<void> settle() async {
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
    }

    await settle();
    await t.enterText(find.byType(TextField), 'my draft');
    for (final action in ['Message', 'Nudge']) {
      await t.tap(find.text(chat.title).first);
      await settle();
      await t.tap(find.text(action));
      await settle();
      expect(find.byType(FriendPage), findsNothing);
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        'my draft',
      );
      if (action == 'Message') {
        expect(
          t.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
          isTrue,
        );
      }
    }
    expect(chat.last!.kind, MsgKind.nudge);
    expect(chat.last!.body, isEmpty);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Verify identity has a working back arrow in both themes', (
    t,
  ) async {
    final store = await makeStore(samples: false);
    final chat = store.addFriend(inviteOf(friendId))!;
    for (final skin in [Skin.light, Skin.night]) {
      await t.pumpWidget(
        StoreScope(
          store: store,
          child: MaterialApp(theme: buildTheme(skin), home: FriendPage(chat)),
        ),
      );
      await t.ensureVisible(find.text('Verify identity'));
      await t.pumpAndSettle();
      await t.tap(find.text('Verify identity'));
      await t.pumpAndSettle();
      expect(find.byIcon(Icons.qr_code_scanner), findsOneWidget);
      expect(find.byType(BackButtonIcon), findsOneWidget);
      await t.tap(find.byTooltip('Back'));
      await t.pumpAndSettle();
      expect(find.byType(FriendPage), findsOneWidget);
    }
    await t.pumpWidget(const SizedBox());
    store.dispose();
  });

  testWidgets('hidden news makes the mascot shake with heart eyes', (t) async {
    final s = await makeStore();
    Future<void> show(bool waiting) => t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(
          theme: buildTheme(Skin.light),
          home: Center(
            child: MascotButton(open: false, waiting: waiting, onTap: () {}),
          ),
        ),
      ),
    );
    NudgeOrb orb() => t.widget(find.byType(NudgeOrb));
    await show(false);
    expect((orb().orb, orb().mood), (Orb.aqua, OrbMood.calm));
    await show(true);
    final colors = <Orb>{}, spots = <double>{};
    for (var i = 0; i < 60; i++) {
      await t.pump(const Duration(milliseconds: 33));
      colors.add(orb().orb);
      spots.add(t.getTopLeft(find.byType(NudgeOrb)).dx.roundToDouble());
      expect(orb().mood, OrbMood.love);
    }
    expect(colors.length, greaterThan(4));
    expect(spots.length, greaterThan(4), reason: 'it moves');
    await show(false);
    await t.pump(const Duration(seconds: 5));
    expect((orb().orb, orb().mood), (Orb.aqua, OrbMood.calm));
    expect(t.hasRunningAnimations, isFalse);
  });

  testWidgets('a friend can be blocked, and unblocked in Profile', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    final s = await makeStore(samples: false);
    final c = s.addFriend(inviteOf(friendId))!..name = 'Eve';
    s.send(c, MsgKind.text, 'hi');
    Future<void> show(Store s, Widget page) async {
      await t.pumpWidget(
        StoreScope(
          key: UniqueKey(),
          store: s,
          child: MaterialApp(theme: buildTheme(Skin.light), home: page),
        ),
      );
      await t.pump(const Duration(milliseconds: 700));
    }

    Future<void> tap(Finder what) async {
      await t.ensureVisible(what);
      await t.pump();
      await t.tap(what);
      await t.pump();
      await t.pump(const Duration(milliseconds: 700));
    }

    await show(s, FriendPage(c));
    await tap(find.text('Block Eve'));
    await tap(find.text('Cancel'));
    expect(s.blockedPeople, isEmpty);
    await tap(find.text('Block Eve'));
    await tap(find.text('Block'));
    expect(s.visibleChats, isEmpty);
    expect(s.friends, isEmpty);

    // Still blocked after a restart, and still by name.
    final copy = await makeStore(fresh: false, samples: false);
    expect(copy.blockedPeople, [(friendId, 'Eve')]);
    await show(copy, const BlockedPeople());
    await tap(find.text('Unblock'));
    await tap(find.text('Unblock').last);
    expect(copy.blockedPeople, isEmpty);
    expect(find.text('Nobody is blocked'), findsOneWidget);

    // Somebody from a hidden chat is listed only while hidden chats are open.
    final secret = copy.addFriend(inviteOf(friendId))!..name = 'Eve';
    await copy.setPattern([0, 1, 2, 5]);
    secret.hidden = true;
    copy.block(secret);
    expect(copy.blockedPeople, hasLength(1));
    await copy.lock();
    expect(copy.blockedPeople, isEmpty);
    final again = await makeStore(fresh: false, samples: false);
    expect(again.blockedPeople, isEmpty);
    expect(await again.unlock([0, 1, 2, 5]), isTrue);
    expect(again.blockedPeople, [(friendId, 'Eve')]);
    expect(t.takeException(), isNull);
  });

  testWidgets('a nickname is picked on the friend page and used', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    final s = await makeStore();
    final c = s.visibleChats.last;
    final name = c.name;
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(Skin.light), home: ChatScreen(c)),
      ),
    );
    Future<void> settle() async {
      await t.pump();
      await t.pump(const Duration(milliseconds: 700));
    }

    await settle();
    await t.tap(find.text(name).first);
    await settle();
    expect(find.byType(FriendPage), findsOneWidget);
    await t.tap(find.byType(ProfilePicture).first);
    await settle();
    expect(
      t.widget<InteractiveViewer>(find.byType(InteractiveViewer)).maxScale,
      5,
    );
    await t.tap(find.byType(CloseButton));
    await settle();
    await t.tap(find.text('Nickname'));
    await settle();
    expect(find.text('Tamil'), findsNothing, reason: 'no lists to go through');
    await t.enterText(find.byType(TextField).last, 'kannam');
    await settle();
    expect(find.text('Kannamma'), findsNothing);
    await t.enterText(find.byType(TextField).last, 'Kannamma');
    await settle();
    await t.tap(find.text('Save'));
    await settle();
    expect((c.nick, c.title, c.name), ('Kannamma', 'Kannamma', name));
    expect(Chat.fromJson(c.toJson()).nick, 'Kannamma');
    await t.tap(find.byTooltip('Back'));
    await settle();
    expect(find.text('You call $name Kannamma'), findsOneWidget);
    s.send(c, MsgKind.text, 'kannamma!');
    expect(s.hearts.value!.$1, c.last!.id);
    s.send(c, MsgKind.text, 'come soon kannamma');
    expect(s.hearts.value!.$1, isNot(c.last!.id));
    await t.pump(const Duration(seconds: 2));
    s.setNick(c, ' ');
    expect((c.nick, c.title), (null, name));
    await t.pump(const Duration(seconds: 2));
    expect(t.takeException(), isNull);
  });

  test('cute names are complete, short and never repeated', () {
    expect(cuteNames.first.language, 'English');
    expect(cuteNames.first.her.length, 50);
    expect(cuteNames.first.him.length, 50);
    for (final l in cuteNames) {
      for (final list in [l.her, l.him]) {
        final names = [for (final (n, _) in list) n];
        expect(names.toSet().length, names.length, reason: l.language);
        for (final (n, means) in list) {
          expect(cleanName(n), n);
          expect(means.isEmpty, l == cuteNames.first, reason: n);
        }
      }
    }
  });

  test('a cute name counts only when it stands alone', () {
    expect(cuteName('kanna'), 'Kanna');
    expect(cuteName(' Chellam!! ❤️'), 'Chellam');
    expect(cuteName('கண்ணா'), 'கண்ணா');
    expect(cuteName('cutie pie'), 'Cutie pie');
    expect(cuteName('bubu'), isNull);
    expect(cuteName('Bubu', 'bubu'), 'Bubu');
    for (final no in [
      '', '!!', '❤️', 'come soon my Chellam', 'kanna wait', 'kannadasan', //
    ]) {
      expect(cuteName(no), isNull, reason: no);
    }
    for (final id in nameStickers) {
      expect(isSticker(id), isTrue, reason: id);
      expect(namedOf('$id|Kanna'), (id, 'Kanna'));
    }
    for (final no in ['', 'bb_hug', 'bb_hug|', 'nope|Kanna', 'bb_hug|a\nb']) {
      expect(namedOf(no), isNull, reason: no);
    }
  });

  testWidgets(
    'typing a name leaves the draft alone without nickname stickers',
    (t) async {
      final s = await makeStore();
      final c = s.visibleChats.last;
      await t.pumpWidget(
        StoreScope(
          store: s,
          child: MaterialApp(
            theme: buildTheme(Skin.light),
            home: ChatScreen(c),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 300));
      final named = find.byWidgetPredicate(
        (w) => w is StickerView && w.name == 'Chellam',
      );
      await t.enterText(find.byType(TextField), 'come soon chellam');
      await t.pump(const Duration(milliseconds: 300));
      expect(named, findsNothing);
      await t.enterText(find.byType(TextField), 'chellam');
      await t.pump(const Duration(milliseconds: 300));
      expect(named, findsNothing);
      expect(
        t.widget<TextField>(find.byType(TextField)).controller!.text,
        'chellam',
      );
      await t.pump(const Duration(seconds: 3));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('a finger opens hidden chats only when switched on', (t) async {
    const channel = MethodChannel('nudge/android');
    final asked = <Object?>[];
    var answer = 'ok';
    Phone.android = true;
    Future<Object?> android(MethodCall call) async {
      if (call.method == 'fingerprint') return 'ok';
      if (call.method != 'askFingerprint') return null;
      asked.add(call.arguments);
      // Stands in for Android's key store, which locks what it is given.
      final Uint8List? seal = call.arguments['seal'];
      final Uint8List? open = call.arguments['open'];
      final data = Uint8List.fromList([for (final b in seal ?? open!) b ^ 7]);
      return {'answer': answer, 'data': answer == 'ok' ? data : null};
    }

    // What comes from Android cannot be written to, so wiping it would fail.
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMessageHandler(channel.name, (message) async {
      final answer = await android(channel.codec.decodeMethodCall(message));
      return channel.codec.encodeSuccessEnvelope(answer).asUnmodifiableView();
    });
    addTearDown(() {
      Phone.android = false;
      messenger.setMockMessageHandler(channel.name, null);
    });
    final s = await makeStore();
    await s.setPattern([0, 1, 2, 5]);
    await s.lock();
    expect(await s.unlockByFinger(), '');
    expect(asked, isEmpty, reason: 'it is off');
    expect(s.hiddenOpen, isFalse);

    var closed = 0;
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(
          home: Material(
            color: Colors.black,
            child: PatternLock(onClose: () => closed++),
          ),
        ),
      ),
    );
    expect(find.byTooltip('Use fingerprint'), findsNothing);
    Future<String> learn() async =>
        s.learnFinger((await s.checkPattern([0, 1, 2, 5]))!);
    expect(await learn(), 'ok');
    await t.pump();
    answer = 'cancel';
    await t.tap(find.byTooltip('Use fingerprint'));
    await t.pump();
    expect((closed, s.hiddenOpen), (0, false));
    answer = 'ok';
    await t.tap(find.byTooltip('Use fingerprint'));
    await t.pump();
    expect((closed, s.hiddenOpen), (1, true));

    await s.lock();
    answer = 'changed';
    expect(await s.unlockByFinger(), contains('changed'));
    expect((s.hiddenOpen, s.profile.fingerprint), (false, false));
    answer = 'ok';
    await learn();
    expect(s.fingerReady, isTrue);
    await s.resetHidden();
    expect(s.profile.fingerprint, isFalse);
    await t.pump(const Duration(seconds: 1));
  });

  test('merging is opt-in and includes older nudges', () {
    final c = Chat('x', 'Lini', 'hello');
    void say(MsgKind k, String b, {bool mine = true}) =>
        c.messages.add(Message(k, b, mine: mine));
    for (var i = 0; i < 340; i++) {
      say(MsgKind.nudge, '');
    }
    say(MsgKind.nudge, Message.hand);
    say(MsgKind.nudge, Message.hand);
    say(MsgKind.nudge, Message.hand, mine: false);
    say(MsgKind.text, 'hi');
    say(MsgKind.text, 'hi');
    List<int> runs(bool merge) => [
      for (final r in messageRuns(c.messages, merge: merge)) r.length,
    ];
    expect(runs(true), [342, 1, 1, 1]);
    expect(runs(false).length, c.messages.length);
    c.messages[10].theirReaction = '🥰';
    expect(runs(true), [11, 331, 1, 1, 1]);
    expect(
      Chat.fromJson(Chat('a' * 64, 'x', 'hello').toJson()).mergeNudges,
      isFalse,
    );
    c.mergeNudges = true;
    expect(Chat.fromJson(c.toJson()).mergeNudges, isTrue);
  });

  testWidgets(
    'a quote opens the top of a long original and preserves the draft',
    (t) async {
      final s = await makeStore();
      final c = s.visibleChats.last;
      final original = Message(
        MsgKind.text,
        'line of text\n' * 85,
        mine: false,
      );
      c.messages
        ..clear()
        ..add(original);
      for (var i = 0; i < 60; i++) {
        c.messages.add(Message(MsgKind.text, 'intervening $i', mine: true));
      }
      c.messages.add(
        Message(MsgKind.text, 'answer', mine: true, reply: original.id),
      );
      await t.pumpWidget(
        StoreScope(
          store: s,
          child: MaterialApp(
            theme: buildTheme(Skin.light),
            home: ChatScreen(c),
          ),
        ),
      );
      await t.pump(const Duration(seconds: 1));
      await t.enterText(find.byType(TextField), 'unsent draft');
      final target = find.byKey(ValueKey(original.id));
      expect(target, findsNothing);
      await t.tap(find.byType(Quote));
      await t.pump(const Duration(milliseconds: 400));
      await t.pump();
      expect(t.getTopLeft(target).dy, inInclusiveRange(48, 400));
      expect(find.text('unsent draft'), findsOneWidget);
      await t.tap(find.byTooltip('Latest messages'));
      await t.pump();
      expect(find.text('answer'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 6));
    },
  );

  testWidgets(
    'edit history is visible and forwarding copies only current content',
    (t) async {
      final s = await makeStore();
      final c = s.visibleChats.last;
      final to = s.addFriend(inviteOf(friendId))!..name = 'Tara';
      final m = Message(MsgKind.text, 'meet at ten', mine: true, sent: true);
      c.messages
        ..clear()
        ..add(m);
      await t.pumpWidget(
        StoreScope(
          store: s,
          child: MaterialApp(
            theme: buildTheme(Skin.light),
            home: ChatScreen(c),
          ),
        ),
      );
      Future<void> wait() async {
        await t.pump();
        await t.pump(const Duration(milliseconds: 600));
      }

      await wait();
      await t.longPress(find.text(m.body));
      await wait();
      await t.tap(find.text('Edit'));
      await wait();
      await t.enterText(find.byType(TextFormField), 'meet at nine');
      await t.tap(find.text('Save'));
      await wait();
      expect(m.body, 'meet at nine');
      await t.tap(find.text('Edited'));
      await wait();
      expect(find.text('Edit history'), findsOneWidget);
      expect(find.text(m.original), findsOneWidget);
      Navigator.pop(t.element(find.text('Edit history')));
      await wait();
      await t.longPress(find.text(m.body));
      await wait();
      await t.tap(find.text('Forward'));
      await wait();
      await t.tap(find.text('Tara'));
      await wait();
      await t.tap(find.text('Forward'));
      await wait();
      expect(to.last!.body, m.body);
      expect(to.last!.id, isNot(m.id));
      expect(to.last!.edits, isEmpty);
      expect(to.last!.reply, isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 6));
    },
  );

  test(
    'edits are author-only, bounded and ordered without extending lifetime',
    () async {
      final line = FakeLine(true);
      final s = await makeStore(samples: false, line: line);
      final c = s.addFriend(inviteOf(friendId))!;
      final mine = Message(MsgKind.text, 'before', mine: true, sent: true)
        ..lives(100);
      final old = Message(
        MsgKind.text,
        'old',
        mine: true,
        sent: true,
        at: DateTime.now().subtract(Message.editWindow),
      );
      final theirs = Message(MsgKind.text, 'first', mine: false);
      c.messages.addAll([mine, old, theirs]);
      expect(s.canEdit(c, theirs), isFalse);
      expect(s.canEdit(c, old), isFalse);
      for (var i = 1; i <= 10; i++) {
        expect(await s.editText(c, mine, 'text $i'), isTrue);
      }
      expect(await s.editText(c, mine, 'eleventh'), isFalse);
      final copy = Message.fromJson(mine.toJson());
      expect(copy.edits.length, 10);
      expect(copy.original, 'before');
      expect(copy.body, 'text 10');
      Future<void> edit(Message m, String change) =>
          line.onNote(Note(NoteKind.edit, newId(), '${m.id}|$change', c.id));
      await edit(mine, '1|50|forged');
      await edit(theirs, '2|1000|third|new');
      await edit(theirs, '1|50|second');
      await edit(theirs, '2|1000|replay');
      await edit(theirs, '3|86400000|late');
      await edit(theirs, '11|50|extra');
      expect(theirs.edits.map((e) => e.text), ['second', 'third|new']);
      expect(theirs.body, 'third|new');
      expect(mine.body, 'text 10');
      s.deleteMessage(c, theirs);
      await edit(theirs, '3|2000|restore');
      expect(c.message(theirs.id), isNull);
      s.dispose();
    },
  );

  testWidgets('search opens the matching message and keeps the draft', (
    t,
  ) async {
    final s = await makeStore();
    final c = s.visibleChats.last;
    s.clearChat(c);
    final hit = Message(MsgKind.text, 'Meet at the lake', mine: false);
    c.messages.add(hit);
    for (var i = 0; i < 60; i++) {
      c.messages.add(Message(MsgKind.text, 'Message $i', mine: true));
    }
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(Skin.light), home: ChatScreen(c)),
      ),
    );
    Future<void> settle() async {
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
    }

    await settle();
    await t.enterText(find.byType(TextField), 'draft');
    await t.tap(find.byTooltip('Search messages'));
    await settle();
    await t.enterText(find.byType(TextField), 'missing');
    await t.pump();
    expect(find.text('No matching messages'), findsOneWidget);
    await t.enterText(find.byType(TextField), 'LAKE');
    await t.pump();
    await t.tap(find.text(hit.body));
    await settle();
    expect(find.byKey(ValueKey(hit.id)).hitTestable(), findsOneWidget);
    expect(find.text('draft'), findsOneWidget);
    await t.tap(find.byTooltip('Latest messages'));
    await settle();
    expect(find.byKey(ValueKey(c.last!.id)), findsOneWidget);
    expect(c.messages.length, 61);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  test('a theme that is gone becomes Bubble', () async {
    for (final id in ['swiss', 'varsity-flip', 'frontrow', 'frontrow-flip']) {
      expect(kitById(id).id, 'bubble');
    }
    expect(
      {for (final k in allLooks) k.group.label},
      {'Bubble', 'Hacker', 'Retro'},
    );
  });

  testWidgets('Bubble colours close on swipe up or the arrow', (t) async {
    final s = (await t.runAsync(() => makeStore(samples: false)))!;
    s.saveProfile((p) => p.style = 'bubble');
    final dropped = ValueNotifier(false), busy = ValueNotifier(false);
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(
          theme: buildTheme(Skin.light),
          home: Scaffold(
            body: ColourSpread(
              child: ChatsScreen(dropped: dropped, locking: busy),
            ),
          ),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(ColourDrop), findsNothing);
    expect(find.byTooltip('New group'), findsOneWidget);
    expect(find.text('Create new group'), findsNothing);
    await t.tap(find.byTooltip('Colours'));
    await t.pumpAndSettle();
    expect(find.byType(ColourDrop), findsOneWidget);
    expect(busy.value, isTrue);
    // The chats went down by the height of the colours.
    final card = find.byType(CustomScrollView);
    final lowered = t.getTopLeft(card).dy;

    // A swipe goes to the colour beside it, and the app changes at once.
    final all = s.kit.colours, at = all.indexOf(s.look);
    final next = at + 1 < all.length ? at + 1 : at - 1;
    await t.fling(
      find.byType(PageView),
      Offset(next > at ? -200 : 200, 0),
      900,
    );
    await t.pumpAndSettle();
    expect(s.look, all[next]);
    expect(find.text(all[next].name), findsOneWidget);
    // A slow upward drag on the carousel keeps the selected colour.
    await t.drag(find.byType(PageView), const Offset(0, -100));
    await t.pumpAndSettle();
    expect(find.byType(ColourDrop), findsNothing);
    expect(s.look, all[next]);
    expect(busy.value, isFalse);
    expect(dropped.value, isFalse);
    await t.tap(find.byTooltip('Colours'));
    await t.pumpAndSettle();
    expect(find.text(all[next].name), findsOneWidget);
    // So does a tap on a neighbour. The colour spreads for a moment.
    final spread = t.state<ColourSpreadState>(find.byType(ColourSpread));
    expect(spread.spreading, isFalse);
    await t.tap(find.bySemanticsLabel(all[at].name));
    await t.pump();
    await t.pump(const Duration(milliseconds: 250));
    expect(s.look, all[at]);
    expect(spread.spreading, isTrue);
    await t.pumpAndSettle();
    expect(spread.spreading, isFalse);

    // Taps outside and downward swipes leave the colours open.
    await t.tapAt(t.getCenter(card));
    await t.pumpAndSettle();
    await t.flingFrom(t.getCenter(card), const Offset(0, 120), 900);
    await t.pumpAndSettle();
    await t.tap(find.byType(Wordmark));
    await t.pumpAndSettle();
    expect(find.byType(ColourDrop), findsOneWidget);
    expect(t.getTopLeft(card).dy, lowered);
    expect(dropped.value, isFalse);
    expect(find.byTooltip('Colours'), findsNothing);
    // The same swipe as on the lowered pattern lock card.
    await t.flingFrom(t.getCenter(card), const Offset(0, -150), 900);
    await t.pumpAndSettle();
    expect(find.byType(ColourDrop), findsNothing);
    expect(t.getTopLeft(card).dy, lessThan(lowered));
    expect(busy.value, isFalse);
    expect(dropped.value, isFalse);
    await t.tap(find.byTooltip('Colours'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('Close colours'));
    await t.pumpAndSettle();
    expect(find.byType(ColourDrop), findsNothing);
    expect(t.getTopLeft(card).dy, lessThan(lowered));
    expect(busy.value, isFalse);

    // The logo still opens the lock, in place of the colours.
    await t.tap(find.byTooltip('Colours'));
    await t.pumpAndSettle();
    await t.tap(find.byType(MascotButton));
    await t.pumpAndSettle();
    expect(find.byType(ColourDrop), findsNothing);
    expect(find.byType(PatternLock), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('Chats shows news before what still waits', (t) async {
    final s = (await t.runAsync(() => makeStore(samples: false)))!;
    final c = s.addFriend(inviteOf(friendId))!;
    c
      ..put(Message(MsgKind.text, 'still waiting', mine: true))
      ..put(Message(MsgKind.text, 'something new', mine: false))
      ..unread = 1;
    expect(c.last!.body, 'still waiting');
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(
          theme: buildTheme(Skin.light),
          home: Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('something new'), findsOneWidget);
    expect(find.textContaining('still waiting'), findsNothing);
    c.unread = 0;
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('a late message is pointed at', (t) async {
    final s = await makeStore();
    final c = s.visibleChats.last;
    s.clearChat(c);
    final start = DateTime.now().subtract(const Duration(hours: 1));
    for (var i = 0; i < 60; i++) {
      c.messages.add(
        Message(
          MsgKind.text,
          'Message $i',
          mine: i.isEven,
          place: start.add(Duration(minutes: i)).millisecondsSinceEpoch,
        ),
      );
    }
    // Near the end it is in sight, so nobody has to point at it.
    final near = Message(
      MsgKind.text,
      'just before',
      mine: false,
      place: c.messages[57].place! + 1,
    );
    c.put(near);
    expect(c.messages.indexOf(near), 58);
    expect(c.cameLate(near), isFalse);
    final late = Message(
      MsgKind.text,
      'from long ago',
      mine: false,
      place: c.messages[3].place! + 1,
    );
    c.put(late);
    expect(c.messages.indexOf(late), 4);
    expect(c.cameLate(late), isTrue);
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(Skin.light), home: ChatScreen(c)),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    expect(find.text('A message came late'), findsNothing);
    late.late = Late.shown;
    s.noticed(near); // draws again
    await t.pump();
    expect(find.text('from long ago').hitTestable(), findsNothing);
    await t.tap(find.text('A message came late'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('from long ago').hitTestable(), findsOneWidget);
    expect(find.text('A message came late'), findsNothing);
    expect(late.late, Late.no);
    await t.tap(find.byTooltip('Latest messages'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Message 59').hitTestable(), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('two taps send a heart, merging requires opt-in', (t) async {
    final s = await makeStore();
    final c = s.visibleChats.last;
    s.clearChat(c);
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(Skin.light), home: ChatScreen(c)),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    expect(find.byTooltip('Nudge'), findsNothing);
    final blank = t.getCenter(find.text('No messages yet'));
    await t.tapAt(blank);
    await t.pump(const Duration(milliseconds: 80));
    await t.tapAt(blank);
    await t.pump();
    expect(c.last!.kind, MsgKind.nudge);
    expect(c.last!.body, isEmpty);
    s.send(c, MsgKind.nudge, Message.hand);
    await t.pump();
    expect(find.byType(NudgeMark), findsNWidgets(2));
    final hearts = find.descendant(
      of: find.byType(NudgeMark),
      matching: find.byType(HeartMark),
    );
    expect(hearts, findsNWidgets(2));
    s.setMerge(c, true);
    s.clearChat(c);
    for (var i = 0; i < 4; i++) {
      s.send(c, MsgKind.nudge, '');
    }
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('×4'), findsOneWidget);
    expect(hearts, findsOneWidget);
    // Two taps on the heart itself are one more, not a reaction.
    final at = t.getCenter(
      find.ancestor(of: find.text('×4'), matching: find.byType(NudgeMark)),
    );
    await t.tapAt(at);
    await t.pump(const Duration(milliseconds: 80));
    await t.tapAt(at);
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('×5'), findsOneWidget);
    expect(c.messages.every((m) => m.myReaction == null), isTrue);
    s.setMerge(c, false);
    await t.pump(const Duration(milliseconds: 600));
    expect(find.text('×5'), findsNothing);
    expect(find.byType(NudgeMark), findsAtLeast(2));
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    expect(t.takeException(), isNull);
  });

  testWidgets('how long messages stay is on the page of a friend', (t) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    t.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(t.view.reset);
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    final s = (await t.runAsync(() => makeStore(samples: false)))!;
    final chat = s.addFriend(inviteOf(friendId))!;
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(s.skin), home: FriendPage(chat)),
      ),
    );
    await t.pump(const Duration(milliseconds: 600));
    await t.ensureVisible(find.text('Disappearing messages'));
    expect(find.text('After 24 hours'), findsOneWidget);
    await t.tap(find.text('Disappearing messages'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('Screenshots and copies stay'), findsOneWidget);
    await t.ensureVisible(find.text('Never'));
    await t.tap(find.text('Never'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(chat.life, 0);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('a successful invite closes progress and copies one link', (
    t,
  ) async {
    final copied = <String>[];
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add(call.arguments['text'] as String);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    final s = (await t.runAsync(
      () => makeStore(samples: false, line: FakeLine(true)),
    ))!;
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(
          theme: buildTheme(s.skin),
          home: Scaffold(body: const ProfileScreen()),
        ),
      ),
    );
    await t.tap(find.byTooltip('Copy invite link'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.text('Copy link'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Creating link…'), findsNothing);
    expect(find.text('Invite a friend'), findsNothing);
    expect(Invite.parse(copied.single)?.id, friendId);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets(
    'link creation shows progress, supports retry and cancels safely',
    (t) async {
      final s = (await t.runAsync(
        () => makeStore(samples: false, line: FakeLine(false)),
      ))!;
      await t.pumpWidget(
        StoreScope(
          store: s,
          child: MaterialApp(
            theme: buildTheme(s.skin),
            home: const ProfileScreen(),
          ),
        ),
      );
      await t.tap(find.byTooltip('Copy invite link'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.text('Copy link'));
      await t.pump();
      expect(find.text('Creating link…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('Copy link'), findsNothing);
      await t.pump(const Duration(seconds: 13));
      await t.pump();
      expect(find.textContaining('Check your connection'), findsOneWidget);
      await t.tap(find.text('Copy link'));
      await t.pump();
      await t.tap(find.text('Cancel'));
      await t.pump();
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 13));
      expect(find.text('Invite a friend'), findsNothing);
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 6));
    },
  );

  testWidgets('empty chats keep manual invites without the speech bubble', (
    t,
  ) async {
    final s = (await t.runAsync(() => makeStore(samples: false)))!;
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(
          theme: buildTheme(s.skin),
          home: Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Bring your people!'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Kylo says')), findsNothing);
    final share = find.text('Share my link');
    await t.ensureVisible(share);
    await t.tap(share);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Invite a friend'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('a friend whose chat was deleted is next to the invite', (
    t,
  ) async {
    final s = (await t.runAsync(makeStore))!;
    final c = s.visibleChats.first;
    s.deleteChat(c);
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(
          theme: buildTheme(s.skin),
          home: Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))),
        ),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    expect(find.byTooltip('Search'), findsNothing);
    expect(find.text(c.title), findsNothing);
    // With other chats there it is the row at the end of the list.
    await t.ensureVisible(find.text('Invite your people'));
    await t.tap(find.text('Invite your people'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.ensureVisible(find.text(c.title));
    await t.tap(find.text(c.title));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(ChatScreen), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  test('deleting a chat keeps the friend', () async {
    final s = await makeStore();
    final c = s.visibleChats.first, total = s.visibleChats.length;
    s.deleteChat(c);
    expect(s.visibleChats.length, total - 1);
    expect(s.friends, contains(c));
    expect(Chat.fromJson(c.toJson()).gone, isTrue);
    s.send(c, MsgKind.text, 'hello again');
    expect(s.visibleChats, contains(c));

    // A hidden friend is never found from outside hidden mode.
    s.setHidden(c, true);
    await s.setPattern([0, 1, 2, 5]);
    s.deleteChat(c);
    expect(s.friends, contains(c));
    await s.lock();
    expect(s.friends, isNot(contains(c)));
    await s.resetHidden();
    expect(s.friends, isNot(contains(c)));
    await s.setPattern([0, 3, 6, 7]);
    expect(s.friends, contains(c));
    expect(c.messages, isEmpty);
  });

  test('three nudges each end a nudge fight, then it starts again', () {
    final now = DateTime(2026, 12, 26, 18);
    // m is mine, t is theirs, w is words, a dot is a long pause.
    bool ends(String said) {
      var at = now;
      final c = Chat('x', 'Lini', 'hello');
      for (final s in said.split('')) {
        at = at.add(Duration(seconds: s == '.' ? 200 : 5));
        if (s == '.') continue;
        final kind = s == 'w' ? MsgKind.text : MsgKind.nudge;
        c.messages.add(Message(kind, '', mine: s == 'm', at: at));
      }
      return endsNudgeFight(c);
    }

    for (final yes in ['mtmtmt', 'mmmttt', 'mtwmtmwt', 'mtmtmtmtmtmt']) {
      expect(ends(yes), isTrue, reason: yes);
    }
    for (final no in ['', 'mmmmmm', 'mtmtm', 'mtmtmtm', 'mtm.tmt', 'mtmtmtw']) {
      expect(ends(no), isFalse, reason: no);
    }
  });

  test('pictures from friends must be ones that can be drawn', () {
    final photo = 'photo|${'a' * 32}|';
    for (final ok in [
      'hello',
      'cp_kiss~0',
      'heart-love',
      ...orbFaces.keys,
      'orb-mint~4',
      'heart-sad~11',
      '${photo}1',
    ]) {
      expect(isFace(ok), isTrue, reason: ok);
    }
    for (final no in [
      '',
      'nope',
      'hello~99',
      'hello~-1',
      'hello~',
      'heart-x',
      'orb-red',
      'orb~12',
      '${photo}0',
      '${photo}9',
      'photo|../x|1',
    ]) {
      expect(isFace(no), isFalse, reason: no);
    }
  });

  testWidgets('nobody looks like the logo', (t) async {
    // The old first picture, with and without a background, and the new ones.
    final faces = [
      'orb',
      for (var i = 0; i < 12; i++) ...[
        'orb~$i',
        friendFace('0000${i.toRadixString(16).padLeft(2, '0')}aa'),
      ],
      ...orbFaces.keys,
      Profile().face,
    ];
    for (final face in faces) {
      expect(isFace(face), isTrue, reason: face);
      await t.pumpWidget(MaterialApp(home: Center(child: Face(face))));
      final orb = t.widget<NudgeOrb>(find.byType(NudgeOrb)).orb;
      expect([Orb.aqua, Orb.blue], isNot(contains(orb)), reason: face);
    }
  });

  test('a voice describes itself and refuses nonsense', () {
    final v = Voice.parse(
      '${Voice(const Duration(seconds: 65), Voice.waveOf([.1, .5, 1]), 4)}',
    )!;
    expect(
      (minutes(v.length), v.wave.length, v.wave.last, v.parts),
      ('1:05', 34, 15, 4),
    );
    for (final no in [
      '',
      '5|zz|1',
      '5|11|0',
      '5|11|99',
      '-5|11|1',
      '5|11|1|1',
    ]) {
      expect(Voice.parse(no), isNull, reason: no);
    }
  });

  testWidgets('a picture is chosen with its own background', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    String? got;
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Skin.light),
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () async => got = await pickFace(c, 'hello'),
            child: const Text('go'),
          ),
        ),
      ),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Picture orb-mint'));
    await t.pump();
    expect(t.widget<NudgeOrb>(find.byType(NudgeOrb).first).orb, Orb.mint);
    final heart = find.bySemanticsLabel('Picture heart-cool');
    await t.scrollUntilVisible(
      heart,
      200,
      scrollable: find.descendant(
        of: find.byType(GridView),
        matching: find.byType(Scrollable),
      ),
    );
    await t.tap(heart);
    await t.tap(find.bySemanticsLabel('Background 3'));
    await t.pumpAndSettle();
    await t.tap(find.text('Use this picture'));
    await t.pumpAndSettle();
    expect(got, 'heart-cool~2');
    expect(find.bySemanticsLabel(RegExp('^Picture (?!heart-)')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('a photo is moved into the circle and cut out', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    final photo = (await t.runAsync(() async {
      final r = ui.PictureRecorder();
      Canvas(r).drawColor(const Color(0xFF336699), BlendMode.src);
      final big = await r.endRecording().toImage(2400, 1200);
      final png = await big.toByteData(format: ui.ImageByteFormat.png);
      expect(await readPhoto(Uint8List.fromList([1, 2, 3])), isNull);
      return readPhoto(png!.buffer.asUint8List());
    }))!;
    expect((photo.width, photo.height), (1600, 800));
    await t.pumpWidget(MaterialApp(home: CropPage(photo)));
    await t.pump();
    final hole = t.getSize(find.byType(InteractiveViewer));
    expect(hole.width, hole.height);
    // Starts in the middle, filling the circle.
    final all = t.getRect(find.byType(RawImage));
    final cut = t.getRect(find.byType(InteractiveViewer));
    expect(all.height, closeTo(cut.height, .1));
    expect(all.center.dx, closeTo(cut.center.dx, .1));
    await t.drag(find.byType(InteractiveViewer), const Offset(900, 0));
    await t.pumpAndSettle();
    expect(t.getRect(find.byType(RawImage)).left, closeTo(cut.left, .5));
    expect(t.takeException(), isNull);
  });

  testWidgets('hearts burst over the chat, which stays usable', (t) async {
    final s = await makeStore();
    final c = s.visibleChats.last;
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(Skin.light), home: ChatScreen(c)),
      ),
    );
    await t.pump(const Duration(seconds: 1));
    s.nudgeFights.value++;
    await t.pump();
    await t.pump(const Duration(milliseconds: 800));
    expect(find.byType(NudgeFightHearts), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'still here');
    s.send(c, MsgKind.text, 'hello Kanna');
    s.heart(c.last!);
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(seconds: 4));
    expect(find.text('still here'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('clearing a chat asks first and keeps the friend', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.625;
    addTearDown(t.view.reset);
    final s = await makeStore();
    final c = s.visibleChats.last;
    s.setNick(c, 'Kanna');
    await t.pumpWidget(
      StoreScope(
        store: s,
        child: MaterialApp(theme: buildTheme(Skin.light), home: FriendPage(c)),
      ),
    );
    await t.pump(const Duration(milliseconds: 300));
    for (final answer in ['Cancel', 'Clear chat']) {
      await t.tap(find.text('Clear chat').first);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.text(answer).last);
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      expect(c.messages.isEmpty, answer != 'Cancel');
    }
    expect((c.nick, s.visibleChats.contains(c)), ('Kanna', true));
    expect(t.takeException(), isNull);
    await t.pump(const Duration(seconds: 5));
  });
}
