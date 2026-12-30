// Choosing another name and picture for a link. No server: a line that writes
// down what it is asked for. The rest is in names_test.dart.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/chats/add_friend.dart';
import 'package:nudge/chats/friend_page.dart';
import 'package:nudge/chats/group_page.dart';
import 'package:nudge/chats/scan_friend.dart';
import 'package:nudge/chats/seen_as.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/core/xmpp.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium_sumo.dart';

import 'store_kit.dart';

final na = SodiumSumoInit.init() as SodiumSumo;
final account = Account.fromSeed(na, Uint8List(32)..fillRange(0, 32, 7));
final friendId = Account.fromSeed(na, Uint8List(32)..fillRange(0, 32, 9)).id;
const otter = (
  localId: 'saved-mix-10014~9',
  name: 'Disco Otter',
  face: 'mix-10014~9',
);

void main() {
  test(
    'a saved photo and name persist across chats, groups and invites',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      XmppTransport local() => XmppTransport(
        account,
        Uri.parse('ws://localhost/ws'),
        'localhost',
        prefs,
      );
      final line = local();
      await line.boxes.make(peer: friendId, as: otter);
      await line.boxes.make(group: account.id, as: otter);
      final invite = await line.boxes.make(as: otter);
      final updated = (
        localId: otter.localId,
        name: 'Baby Raindrop',
        face: 'photo|${"a" * 32}|1',
      );
      expect(await line.updateAlias(otter, updated), isTrue);
      expect(await line.updateAlias(otter, otter), isFalse);
      final restored = local();
      expect(restored.seenAs(friendId), updated);
      expect(restored.seenAs(account.id), updated);
      expect(restored.seenAs(invite.id), updated);
      expect(restored.savedFaces, contains(updated.face));
    },
  );

  group('on the screen', () {
    late Store store;
    late Books line;

    Future<void> show(
      WidgetTester t,
      Widget Function(BuildContext) page,
    ) async {
      line = Books();
      store = await startStore(account, line: (_) => line, samples: false);
      store.saveProfile(
        (p) => p
          ..name = 'Asha'
          ..sounds = false,
      );
      await t.binding.setSurfaceSize(const Size(400, 860));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        StoreScope(
          store: store,
          child: ListenableBuilder(
            listenable: store,
            builder: (_, _) => MaterialApp(
              theme: buildTheme(store.skin),
              home: Scaffold(body: Builder(builder: page)),
            ),
          ),
        ),
      );
      await t.pump(const Duration(milliseconds: 400));
    }

    Future<void> tap(WidgetTester t, Finder f) async {
      await t.ensureVisible(f);
      await t.tap(f);
      for (var i = 0; i < 6; i++) {
        await t.pump(const Duration(milliseconds: 120));
      }
    }

    Future<void> close(WidgetTester t) async {
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 20));
    }

    final pencil = find.byTooltip('Choose identity');
    final dice = find.text('New random identity');
    final again = find.byTooltip('Roll again');

    Future<void> roll(WidgetTester t) async {
      await tap(t, pencil);
      await tap(t, dice);
    }

    testWidgets('your own name is there first, one tap more', (t) async {
      final copied = <String>[];
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied.add((call.arguments as Map)['text']);
          }
          return null;
        },
      );
      await show(
        t,
        (context) => TextButton(
          onPressed: () => copyInvite(context),
          child: const Text('go'),
        ),
      );
      await tap(t, find.text('go'));
      expect(find.text('They’ll see you as'), findsOneWidget);
      expect(find.text('Asha'), findsOneWidget);
      expect(dice, findsNothing);
      expect(again, findsNothing);
      expect(find.text('Default'), findsNothing);
      final before = t.getCenter(find.text('Copy link'));
      await tap(t, pencil);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(dice, findsOneWidget);
      expect(t.getCenter(find.text('Copy link')), before);
      await tap(t, find.text('Asha'));
      expect(dice, findsNothing);
      await tap(t, find.text('Copy link'));
      expect(line.made, [null]);
      expect(copied, hasLength(1));

      await tap(t, find.text('go'));
      await roll(t);
      expect(find.text('Asha'), findsNothing);
      expect(dice, findsNothing);
      final first = t.widget<SeenAsCard>(find.byType(SeenAsCard)).value!;
      await tap(t, again);
      final second = t.widget<SeenAsCard>(find.byType(SeenAsCard)).value!;
      expect(second.name, isNot(first.name));
      expect(second.localId, isNot(first.localId));
      expect(line.made, [null]);
      await tap(t, pencil);
      await tap(t, find.text('Asha'));
      expect(again, findsNothing);
      expect(find.text('Asha'), findsOneWidget);
      await roll(t);
      await tap(t, find.text('Copy link'));
      expect(line.made, hasLength(2));
      expect(line.made.last!.name.split(' '), hasLength(2));

      // Closing it makes no link.
      await tap(t, find.text('go'));
      await tap(t, find.text('Not now'));
      expect(line.made, hasLength(2));
      await close(t);
    });

    testWidgets(
      'sharing from Add a friend uses a single sheet and a roll can be edited',
      (t) async {
        await show(
          t,
          (context) => TextButton(
            onPressed: () => showAddFriend(context),
            child: const Text('go'),
          ),
        );
        await tap(t, find.text('go'));
        await tap(t, find.text('Share my invite link'));
        await roll(t);
        expect(find.byType(BottomSheet), findsOneWidget);
        final first = t.widget<SeenAsCard>(find.byType(SeenAsCard)).value!;
        await tap(t, find.text(first.name));
        await t.enterText(find.byType(TextFormField), 'Rocket Raja');
        await tap(t, find.text('Save'));
        final edited = t.widget<SeenAsCard>(find.byType(SeenAsCard)).value!;
        expect(edited.name, 'Rocket Raja');
        expect(edited.face, first.face);
        expect(again, findsNothing);
        await tap(t, find.text('Not now'));
        expect(find.byType(BottomSheet), findsNothing);
        expect(line.made, isEmpty);
        await close(t);
      },
    );

    testWidgets(
      'accepting a friend link uses the chosen name only after confirmation',
      (t) async {
        final link = inviteOf(friendId);
        await show(
          t,
          (context) => TextButton(
            onPressed: () => openInvite(context, link.link),
            child: const Text('go'),
          ),
        );
        await tap(t, find.text('go'));
        await roll(t);
        await tap(t, again);
        final chosen = t.widget<SeenAsCard>(find.byType(SeenAsCard)).value!;
        expect(line.now, isNull);
        await tap(t, find.text('Add friend'));
        expect(line.now, chosen);
        await close(t);
      },
    );

    testWidgets('type a name, keep your picture from Profile', (t) async {
      await show(
        t,
        (context) => TextButton(
          onPressed: () => copyInvite(context),
          child: const Text('go'),
        ),
      );
      await tap(t, find.text('go'));
      await tap(t, find.text('Asha'));
      await t.enterText(find.byType(TextFormField), '  Lady   Lychee ');
      await tap(t, find.text('Save'));
      expect(find.text('Lady Lychee'), findsOneWidget);
      // Only pictures that come with the app, never a photo of yours.
      await tap(t, find.bySemanticsLabel('Change the picture for this link'));
      expect(find.text('Upload a photo'), findsNothing);
      expect(find.text('Choose a picture'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      await tap(t, find.text('Use this picture'));
      await tap(t, find.text('Copy link'));
      expect(line.made.single!.name, 'Lady Lychee');
      await close(t);
    });

    testWidgets(
      'opening a group URL waits for confirmation and honours Default',
      (t) async {
        final link = inviteOf(friendId, group: true);
        await show(
          t,
          (context) => TextButton(
            onPressed: () => openInvite(context, link.link),
            child: const Text('open invitation'),
          ),
        );
        await tap(t, find.text('open invitation'));
        expect(find.text('Join this group?'), findsOneWidget);
        await roll(t);
        await tap(t, pencil);
        await tap(t, find.text('Asha'));
        expect(find.text('Asha'), findsOneWidget);
        expect(line.entered, isEmpty);
        await tap(t, find.text('Join'));
        expect(line.entered, [null]);
        await close(t);
      },
    );

    testWidgets('joining asks the same, and going back does not', (t) async {
      final link = inviteOf(friendId, group: true);
      await show(
        t,
        (context) => TextButton(
          onPressed: () => joinGroup(context, link, 'Trip'),
          child: const Text('go'),
        ),
      );
      await tap(t, find.text('go'));
      expect(find.text('Join Trip?'), findsOneWidget);
      expect(find.text('The group will see you as'), findsOneWidget);
      await roll(t);
      await tap(t, find.text('Join'));
      expect(line.entered.single, isNotNull);
      await t.pageBack();
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 120));
      }
      expect(find.text('go').hitTestable(), findsOneWidget);
      await tap(t, find.text('go'));
      expect(find.text('Join Trip?'), findsNothing);
      expect(line.entered, hasLength(1));
      await close(t);
    });

    testWidgets('the code has it, and the friend page tells you', (t) async {
      await show(t, (_) => const ScanFriend());
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('They’ll see you as'), findsOneWidget);
      await roll(t);
      expect(line.now, isNotNull);
      expect(find.text(line.now!.name), findsOneWidget);
      final old = line.now!;
      await tap(t, again);
      expect(line.now!.localId, isNot(old.localId));
      await tap(t, pencil);
      await tap(t, find.text('Asha'));
      expect(line.now, isNull);
      await close(t);

      await show(t, (_) => const SizedBox());
      final c = store.addFriend(inviteOf(friendId), as: otter)!;
      await t.pumpWidget(
        StoreScope(
          store: store,
          child: MaterialApp(
            theme: buildTheme(store.skin),
            home: FriendPage(c),
          ),
        ),
      );
      expect(find.text('They see you as Disco Otter'), findsOneWidget);
      line.now = null;
      store.saveProfile((_) {});
      await t.pump();
      expect(find.text('They see you as Asha'), findsOneWidget);
      expect(find.byTooltip('Edit identity'), findsOneWidget);
      await close(t);
    });
  });
}

/// Writes down which names were asked for.
class Books extends ChatTransport {
  final made = <SeenAs?>[], entered = <SeenAs?>[];
  SeenAs? now;
  @override
  void start() => Future(() => online.value = true);
  @override
  void wake() {}
  @override
  void dispose() {}
  @override
  void send(String to, Message m, String name, String face, {String? before}) {}
  @override
  void sendPart(String to, Part part) {}
  @override
  void sendNote(String to, Note note) {}
  @override
  bool isUnused(String id) => true;
  @override
  Future<Invite?> freshInvite({bool toShow = false, SeenAs? as}) async {
    if (!toShow) made.add(as);
    return inviteOf(friendId);
  }

  @override
  void meet(Invite invite, {SeenAs? as}) => now = as;
  @override
  SeenAs? seenAs(String chat) => now;
  @override
  Future<void> inviteAs(String invite, SeenAs? as) async => now = as;
  @override
  Future<GroupSelf?> enterGroup(
    String chat, {
    Uint8List? key,
    SeenAs? as,
  }) async {
    entered.add(as);
    return account.card;
  }
}
