// What people see of a group. No server: a line that says yes.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/chats/chat_screen.dart';
import 'package:nudge/chats/chats_screen.dart';
import 'package:nudge/chats/group_page.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/groups.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/mailbox.dart' show Contact;
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/looks/all_looks.dart';
import 'package:sodium/sodium_sumo.dart';

import 'store_kit.dart';

final na = SodiumSumoInit.init() as SodiumSumo;
Account made(int n) => Account.fromSeed(na, Uint8List(32)..fillRange(0, 32, n));

/// Keeps what is sent, and makes IDs without asking anybody.
class Yes extends ChatTransport {
  var _n = 60;
  final raw = <(String, String)>[];
  final members = <String>{};
  @override
  void start() => Future(() => online.value = true);
  @override
  void wake() {}
  @override
  void dispose() {}
  final sent = <Message>[];
  @override
  void send(String to, Message m, String name, String face) => sent.add(m);
  @override
  void sendPart(String to, Part part) {}
  @override
  void sendNote(String to, Note note) {}
  @override
  Future<GroupSelf?> enterGroup(
    String chat, {
    Uint8List? key,
    SeenAs? as,
  }) async => (id: made(_n++).id, print: Uint8List(32));
  @override
  Future<Invite?> groupLink(String chat, {required bool once}) async =>
      inviteOf(made(_n++).id, group: true);
  @override
  void onlyGroups(Set<String> chats) {}
  @override
  Future<void> setMembers(
    String chat,
    Map<String, Contact> now, {
    Uint8List? key,
  }) async => members
    ..clear()
    ..addAll(now.keys);
  @override
  void sendRaw(
    String as,
    String peer,
    String tag,
    Uint8List Function() plain,
  ) => raw.add((peer, tag));
}

void main() {
  late Store store;
  late Yes line;

  Future<void> start(WidgetTester t) async {
    line = Yes();
    store = await startStore(made(7), line: (_) => line, samples: false);
    store.saveProfile(
      (p) => p
        ..name = 'Asha'
        ..sounds = false,
    );
    await t.pump(const Duration(milliseconds: 10));
  }

  /// Ravi asks to come in, and says his name.
  Future<String> arrive(Chat c, String name, int n) async {
    final id = made(n).id;
    final answer = await line.onKnock(c.id, id, {
      'o': 'knock',
      'n': name,
      'p': base64Encode(Uint8List(32)),
    });
    expect(answer['o'], 'list');
    return id;
  }

  Future<void> show(WidgetTester t, Widget page) async {
    await t.binding.setSurfaceSize(const Size(400, 860));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      StoreScope(
        store: store,
        child: ListenableBuilder(
          listenable: store,
          builder: (_, _) =>
              MaterialApp(theme: buildTheme(store.skin), home: page),
        ),
      ),
    );
    await t.pump(const Duration(milliseconds: 600));
  }

  Future<void> tap(WidgetTester t, String text) async {
    await t.ensureVisible(find.text(text).last);
    await t.tap(find.text(text).last);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  }

  testWidgets('make one from the + button', (t) async {
    await start(t);
    await show(t, Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))));
    await t.tap(find.byTooltip('New group'));
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
    expect(find.text('Name of the group'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'Trip');
    await t.pump();
    await tap(t, 'Make group');
    expect(find.byType(ChatScreen), findsOneWidget);
    expect(find.text('You made this group'), findsOneWidget);
    expect(find.text('1 person'), findsOneWidget);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('the next admin may be faster than the goodbye before', (
    t,
  ) async {
    await start(t);
    final asked = inviteOf(made(20).id, group: true);
    final c = (await store.joinGroup(asked))!, me = c.group!.me;
    final asha = made(11).id, ravi = made(12).id;
    Group seenBy(String who) => Group(
      me: who,
      name: 'Trip',
      key: Uint8List(16),
      members: {
        for (final (i, id) in [asha, ravi, me].indexed)
          id: Member(
            id,
            name: 'P$i',
            role: i == 0 ? Role.admin : Role.member,
            at: i,
            print: Uint8List(32),
          ),
      },
    );
    Future<void> hears(String from, Map<String, dynamic> words) =>
        line.onGroup(me, from, words);
    await hears(asked.id, seenBy(asha).list());
    expect((c.group!.isIn, c.group!.keeper!.id), (true, asha));
    // Asha left. Ravi's phone made itself admin and changed the secret.
    final after = seenBy(ravi)
      ..leave(asha)
      ..rekey(Uint8List(16)..fillRange(0, 16, 5));
    await hears(ravi, after.list());
    expect(c.group!.keyRev, 1, reason: 'no admin, as far as this phone knows');
    await hears(asha, {'o': 'bye'});
    expect(c.group!.keeper!.id, ravi);
    expect((c.group!.keyRev, c.group!.key!.first), (2, 5));
    expect(c.group!.stamp, after.stamp);
    await close(t);
  });

  testWidgets('names over messages, once for several in a row', (t) async {
    await start(t);
    final c = (await store.createGroup('Trip', []))!;
    final ravi = await arrive(c, 'Ravi', 11);
    final meena = await arrive(c, 'Meena', 12);
    Future<void> says(String who, String text) => line.onMessage(
      Envelope(
        who,
        'x',
        Message(MsgKind.text, text, mine: false, id: groupMessageId(who)),
        null,
        null,
        c.group!.me,
      ),
    );
    await says(ravi, 'one');
    await says(ravi, 'two');
    await says(meena, 'three');
    await show(t, ChatScreen(c));
    expect(find.text('Ravi'), findsOneWidget);
    expect(find.text('Meena'), findsOneWidget);
    expect(find.text('Ravi joined'), findsOneWidget);
    expect(find.text('3 people'), findsOneWidget);
    // Somebody cannot write as somebody else.
    final forged = Message(
      MsgKind.text,
      'forged',
      mine: false,
      id: groupMessageId(ravi),
    );
    await line.onMessage(Envelope(meena, 'x', forged, null, null, c.group!.me));
    await t.pump();
    expect(find.text('forged'), findsNothing);
    // The list says who wrote last.
    await show(t, Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))));
    expect(find.textContaining('Meena: three', findRichText: true), findsOne);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('disappearing messages are chosen on the page', (t) async {
    await start(t);
    final c = (await store.createGroup('Trip', []))!;
    await arrive(c, 'Ravi', 11);
    await show(t, ChatScreen(c));
    expect(find.text('Messages disappear after 24 hours'), findsOneWidget);
    await show(t, GroupPage(c));
    await tap(t, 'Disappearing messages');
    await tap(t, 'After 7 days');
    expect(c.life, 168);
    await show(t, ChatScreen(c));
    expect(find.text('Messages disappear after 7 days'), findsOneWidget);
    expect(
      find.text('You set messages to disappear after 7 days'),
      findsOneWidget,
    );
    store.setLife(c, 0);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Messages disappear'), findsNothing);
    // Without being an admin it can only be read.
    c.group!.change(c.group!.myself!, Role.member);
    await show(t, GroupPage(c));
    expect(find.text('Never'), findsOneWidget);
    await tap(t, 'Disappearing messages');
    expect(find.text('After 7 days'), findsNothing);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('admins see what they can do, others do not', (t) async {
    await start(t);
    final c = (await store.createGroup('Trip', []))!;
    final ravi = await arrive(c, 'Ravi', 11);
    await show(t, GroupPage(c));
    for (final text in ['Add people', 'Group link', 'Leave group', 'Ravi']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    await tap(t, 'Ravi');
    await tap(t, 'Make admin');
    expect(find.text('Admin'), findsNWidgets(2));
    await tap(t, 'Ravi');
    await tap(t, 'Remove as admin');
    expect(find.text('Admin'), findsOneWidget);
    await tap(t, 'Ravi');
    await tap(t, 'Remove from group');
    await tap(t, 'Remove');
    expect(find.text('1 person'), findsOneWidget);
    expect(c.group!.members[ravi]!.isIn, isFalse);
    expect(line.members, contains(ravi), reason: 'still has to be told');
    for (final (peer, tag) in [...line.raw]) {
      if (peer == ravi) line.onStored(tag);
    }
    expect(line.members, isNot(contains(ravi)));

    // As a member.
    await arrive(c, 'Meena', 12);
    c.group!.change(c.group!.myself!, Role.member);
    await show(t, GroupPage(c));
    expect(find.text('Add people'), findsNothing);
    expect(find.text('Group link'), findsNothing);
    await tap(t, 'Meena');
    expect(find.text('Make admin'), findsNothing);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('waiting to be let in, then out again', (t) async {
    await start(t);
    final c = (await store.createGroup('Trip', []))!;
    await arrive(c, 'Ravi', 11);
    store.leaveGroup(c);
    await show(t, ChatScreen(c));
    expect(find.text('You are not in this group.'), findsOneWidget);
    expect(find.text('Message'), findsNothing);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('it holds in every look, and with large letters', (t) async {
    await start(t);
    final c = (await store.createGroup('A rather long name for a group', []))!;
    final ravi = await arrive(c, 'Ravi with a long name', 11);
    final m = Message(MsgKind.text, 'hi', mine: false, id: groupMessageId(ravi))
      ..myReaction = '❤️';
    await line.onMessage(Envelope(ravi, 'x', m, null, null, c.group!.me));
    await line.onGroup(c.group!.me, ravi, {'o': 'react', 'i': m.id, 'e': '👍'});
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    for (final style in allLooks.map((k) => k.id)) {
      store.saveProfile((p) => p.style = style);
      for (final page in [ChatScreen(c), GroupPage(c)]) {
        await show(t, page);
        expect(t.takeException(), isNull, reason: '$style $page');
      }
    }
    await close(t);
  });
}
