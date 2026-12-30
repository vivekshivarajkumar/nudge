// What people see of a group. No server: a line that says yes.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/chats/chat_screen.dart';
import 'package:nudge/chats/chats_screen.dart';
import 'package:nudge/chats/group_code.dart';
import 'package:nudge/chats/group_page.dart';
import 'package:nudge/core/battery.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/profile/battery_page.dart';
import 'package:nudge/text/fun_names.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/groups.dart';
import 'package:nudge/core/identity.dart';

import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/looks/all_looks.dart';
import 'package:nudge/profile/profile_screen.dart';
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
  void send(String to, Message m, String name, String face, {String? before}) =>
      sent.add(m);
  @override
  void sendPart(String to, Part part) {}
  @override
  void sendNote(String to, Note note) {}
  @override
  Future<GroupSelf?> enterGroup(
    String chat, {
    Uint8List? key,
    SeenAs? as,
  }) async {
    if (as != null) aliases[chat] = as;
    return entered = made(_n++).card;
  }

  late IdCard entered;
  @override
  Account? groupIdentity(String chat) => made(60);
  final aliases = <String, SeenAs>{};
  @override
  final List<SeenAs> pendingIdentities = [];
  @override
  SeenAs? seenAs(String chat) => aliases[chat];
  @override
  Future<bool> renameAlias(SeenAs current, String name) async {
    aliases.updateAll(
      (_, value) => value.localId == current.localId
          ? (localId: current.localId, name: name, face: current.face)
          : value,
    );
    return true;
  }

  String? dropped;
  @override
  Future<void> dropLinks(String chat, {String? only}) async => dropped = only;
  Duration? linkDelay;
  @override
  Future<Invite?> groupLink(String chat, {required bool once}) async {
    if (linkDelay case final delay?) await Future<void>.delayed(delay);
    return inviteOf(made(_n++).id, group: true);
  }

  @override
  void onlyGroups(Set<String> chats) {}
  @override
  Future<void> setMembers(String chat, Set<String> now) async => members
    ..clear()
    ..addAll(now);
  @override
  bool paired(String chat, String slot) => true;
  @override
  Future<bool> attachPair(
    String chat,
    String slot,
    Map<String, dynamic> offer, {
    String? link,
    String? applicant,
  }) async => true;
  @override
  Future<Map<String, dynamic>?> offerPair(
    String chat,
    String slot, {
    String? link,
  }) async => {'code': 'test', 'epoch': 1};
  @override
  void sendRaw(
    String as,
    String peer,
    String tag,
    Uint8List Function() plain, {
    Message? message,
  }) => raw.add((peer, tag));
}

Map<String, dynamic> offer(Account a, String slot, [String peer = '']) => {
  'code': 'test',
  'epoch': 1,
  'proof': a.groupDecision(0, jsonEncode(['pair', slot, peer, 'test', 1])),
};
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
    final card = made(n).card, id = card.id;
    final answer = await line.onKnock(c.id, 'request', {
      'pair': offer(made(n), 'link', 'request'),
      'once': true,
      'link': 'link',
      'o': 'knock',
      'n': name,
      'c': '$card',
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
    await t.pump();
    await t.tap(find.text(text).last);
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 120));
    }
  }

  Future<void> chooseIdentity(WidgetTester t) async {
    final pencil = find.byTooltip('Choose identity');
    await t.ensureVisible(pencil);
    await t.tap(pencil);
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  }

  testWidgets(
    'an invitation in a chat always previews the identity before joining',
    (t) async {
      await start(t);
      final friend = store.addFriend(inviteOf(made(21).id))!
        ..name = 'Minty Bubble';
      const known = (
        localId: 'bagel',
        name: 'Groovy Bagel',
        face: 'heart-love~4',
      );
      line.aliases[friend.id] = known;
      final link = inviteOf(made(22).id, group: true);
      friend.messages.add(
        Message(MsgKind.invited, '${link.link}|Film Guys', mine: false),
      );
      await show(t, ChatScreen(friend));
      await tap(t, 'View invitation');
      expect(find.text('Join Film Guys?'), findsOneWidget);
      expect(find.text('Asha'), findsOneWidget);
      expect(find.text('New random identity'), findsNothing);
      await chooseIdentity(t);
      await tap(t, 'New random identity');
      expect(find.text('Asha'), findsNothing);
      await chooseIdentity(t);
      await tap(t, 'Asha');
      expect(find.text('Asha'), findsOneWidget);
      await tap(t, 'Not now');
      expect(store.inBy(link), isFalse);
      expect(store.friends.where((c) => c.group != null), isEmpty);

      // Tapping the title and tapping the button open the same chooser.
      await tap(t, 'Film Guys');
      await chooseIdentity(t);
      await tap(t, 'Groovy Bagel');
      expect(store.inBy(link), isFalse);
      await tap(t, 'Join');
      final group = store.friends.singleWhere((c) => c.group != null);
      expect(store.seenAs(group), known);
      expect(store.inBy(link), isTrue);
      await t.pageBack();
      await t.pumpAndSettle();
      await tap(t, 'Open group');
      expect(find.text('Join Film Guys?'), findsNothing);
      expect(store.friends.where((c) => c.group != null), hasLength(1));
      await close(t);
    },
  );

  testWidgets(
    'one identity at a time filters the chats, in place, without revealing hidden chats',
    (t) async {
      await start(t);
      final a = store.addFriend(inviteOf(made(21).id))!..name = 'Minty Bubble';
      final b = store.addFriend(inviteOf(made(22).id))!..name = 'Rahul';
      final hidden = store.addFriend(inviteOf(made(23).id))!..name = 'Secret';
      const known = (
        localId: 'bagel',
        name: 'Groovy Bagel',
        face: 'heart-love~4',
      );
      line.aliases[a.id] = known;
      line.aliases[hidden.id] = (
        localId: 'hidden',
        name: 'Star Wolf',
        face: 'orb-mint~7',
      );
      store.setHidden(hidden, true);
      final group = (await store.createGroup('Film Guys', as: known))!;
      await show(t, Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))));
      final order = [for (final c in store.visibleChats) c.title];
      List<String> shown() =>
          [
            for (final title in order)
              if (find.text(title).evaluate().isNotEmpty) title,
          ]..sort(
            (x, y) => t
                .getCenter(find.text(x))
                .dy
                .compareTo(t.getCenter(find.text(y)).dy),
          );
      expect(find.byTooltip('Group by identity'), findsNothing);
      expect(find.text('Secret'), findsNothing);
      // No small picture of ourselves on a friend's picture.
      expect(find.byType(ChatIdentityPicture), findsNothing);
      expect(shown(), order);

      // Under the Tor row when there is one, and always over the invite.
      final invite = find.text('Invite your people');
      final tor = find.text('Hide my IP through Tor');
      double y(Finder f) => t.getCenter(f).dy;
      Future<void> press(Finder f) async {
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        await t.tap(f);
        await t.pumpAndSettle();
      }

      // A choice, and the bar over the chats once it is chosen.
      Finder named(String name) =>
          find.textContaining(RegExp('^$name  \\d chats?\$'));
      final cross = find.byTooltip('Show all chats');
      final all = find.text('All identities');
      await t.ensureVisible(all);
      await t.pumpAndSettle();
      expect(cross, findsNothing);
      expect(y(all), lessThan(y(invite)));
      if (tor.evaluate().isNotEmpty) expect(y(all), greaterThan(y(tor)));
      final closed = y(invite) - y(all);

      // The choices open right under the row, between it and the invite.
      await press(all);
      expect(all, findsNWidgets(2));
      expect(find.text('Star Wolf'), findsNothing);
      expect(find.byType(MenuAnchor), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.text('Show chats'), findsNothing);
      for (final name in ['Asha', 'Groovy Bagel']) {
        expect(named(name), findsOneWidget);
        expect(y(named(name)), greaterThan(y(all.first)));
        expect(y(named(name)), lessThan(y(invite)));
      }
      expect(t.getRect(named('Groovy Bagel')).bottom, lessThan(860));

      // One tap chooses and closes. The row stays where and as it was.
      await t.tap(named('Groovy Bagel'));
      await t.pumpAndSettle();
      expect(shown(), [
        for (final title in order)
          if (title != 'Rahul') title,
      ]);
      expect(all, findsNothing);
      final chosen = find.text('Groovy Bagel');
      expect(chosen, findsOneWidget);
      expect(y(invite) - y(chosen), closeTo(closed, .5));
      expect(y(chosen), lessThan(y(invite)));
      if (tor.evaluate().isNotEmpty) expect(y(chosen), greaterThan(y(tor)));

      // Who is chosen is over the chats, with a cross.
      expect(named('Groovy Bagel'), findsOneWidget);
      expect(cross, findsOneWidget);
      expect(y(named('Groovy Bagel')), lessThan(y(find.text(shown().first))));
      expect(y(cross), closeTo(y(named('Groovy Bagel')), 2));

      // Another choice replaces the first one.
      await press(chosen);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      await t.tap(named('Asha'));
      await t.pumpAndSettle();
      expect(shown(), ['Rahul']);
      expect(find.text('Groovy Bagel'), findsNothing);
      expect(named('Groovy Bagel'), findsNothing);
      expect(named('Asha'), findsOneWidget);

      // The cross shows them all again, and so does the first choice.
      await press(cross);
      expect(shown(), order);
      expect(all, findsOneWidget);
      expect(cross, findsNothing);
      await press(all);
      await t.tap(named('Asha'));
      await t.pumpAndSettle();
      expect(shown(), ['Rahul']);
      await press(find.text('Asha'));
      await t.tap(all);
      await t.pumpAndSettle();
      expect(shown(), order);
      expect(all, findsOneWidget);
      expect(cross, findsNothing);

      expect(store.seenAs(b), isNull);
      expect(store.seenAs(group)!.localId, known.localId);
      expect(store.seenAs(a)!.localId, known.localId);
      expect(await store.renameIdentity(known, 'Bagel'), isTrue);
      await t.pump();
      await press(all);
      expect(named('Bagel'), findsOneWidget);
      await t.tap(named('Bagel'));
      await t.pumpAndSettle();
      expect(cross, findsOneWidget);

      // Hidden chats have no filter, and never appear in it afterwards.
      store.hiddenOpen = true;
      store.saveProfile((_) {});
      await t.pumpAndSettle();
      expect(find.text('Secret'), findsOneWidget);
      expect(find.text('Bagel'), findsNothing);
      expect(named('Bagel'), findsNothing);
      expect(cross, findsNothing);
      expect(all, findsNothing);
      store.hiddenOpen = false;
      store.saveProfile((_) {});
      await t.pumpAndSettle();
      expect(find.text('Secret'), findsNothing);
      expect(shown(), order);
      await press(all);
      expect(find.text('Star Wolf'), findsNothing);
      await close(t);
    },
  );

  testWidgets('a chat picture has no identity on it and opens its chat', (
    t,
  ) async {
    await start(t);
    final friend = store.addFriend(inviteOf(made(21).id))!..name = 'Rahul';
    final group = (await store.createGroup('Film Guys'))!;
    await arrive(group, 'Ravi', 11);
    await show(t, Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))));
    // With just one other member the group shows that member.
    expect(find.byType(MemberPicture), findsOneWidget);
    for (final c in [friend, group]) {
      expect(find.byType(ChatIdentityPicture), findsNothing);
      final main = c.group == null
          ? find.byType(ChatPicture)
          : find.byType(MemberPicture);
      final corner = t.getBottomRight(main) - const Offset(4, 4);
      await t.longPressAt(corner);
      await t.pumpAndSettle();
      expect(find.text('Pin to top'), findsOneWidget);
      await t.tapAt(const Offset(10, 20));
      await t.pumpAndSettle();
      await t.tapAt(corner);
      await t.pumpAndSettle();
      expect(t.widget<ChatScreen>(find.byType(ChatScreen)).chat, same(c));
      expect(find.byType(InteractiveViewer), findsNothing);
      await t.pageBack();
      await t.pumpAndSettle();
    }
    await close(t);
  });

  testWidgets('same-name identities are separate choices in every look', (
    t,
  ) async {
    await start(t);
    final a = store.addFriend(inviteOf(made(21).id))!..name = 'Rahul';
    final b = store.addFriend(inviteOf(made(22).id))!..name = 'Radha';
    line.aliases[a.id] = (localId: 'one', name: 'VK', face: 'orb-mint~7');
    line.aliases[b.id] = (localId: 'two', name: 'VK', face: 'heart-love~4');
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    for (final kit in allLooks) {
      store.saveProfile((p) => p.wear(kit));
      await show(t, Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))));
      await t.binding.setSurfaceSize(const Size(320, 640));
      await t.pump();
      expect(find.byType(ChatIdentityPicture), findsNothing);
      expect(find.text(kit.rowName('Rahul')), findsOneWidget);
      expect(find.text(kit.rowName('Radha')), findsOneWidget);
      expect(find.text('VK'), findsNothing);
      final all = find.text('All identities');
      await t.scrollUntilVisible(
        all,
        120,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pumpAndSettle();
      await t.tap(all);
      await t.pumpAndSettle();
      final vk = find.textContaining(RegExp(r'^VK  1 chat$'));
      expect(find.text('VK'), findsNothing);
      expect(vk, findsNWidgets(2));
      expect(
        t
            .widgetList<ChatIdentityPicture>(find.byType(ChatIdentityPicture))
            .map((w) => w.me),
        unorderedEquals([store.seenAs(a), store.seenAs(b)]),
      );
      // The last choice was brought into view.
      expect(t.getRect(vk.last).bottom, lessThan(640));
      await t.tap(vk.last);
      await t.pumpAndSettle();
      // The row, and the bar over the chats.
      expect(find.text('VK', skipOffstage: false), findsOneWidget);
      expect(
        find.textContaining(RegExp(r'^VK  1 chat$'), skipOffstage: false),
        findsOneWidget,
      );
      expect(
        // One of them may have scrolled out of view on this small screen.
        [
          for (final name in ['Rahul', 'Radha'])
            ...find.text(kit.rowName(name), skipOffstage: false).evaluate(),
        ].length,
        1,
      );
      expect(t.takeException(), isNull);
      await close(t);
    }
  });

  testWidgets('the owner edits the title beside the name', (t) async {
    await start(t);
    final group = (await store.createGroup('Film Guys'))!;
    await show(t, GroupPage(group));
    final pencil = find.byTooltip('Edit group name');
    expect(find.text('Name'), findsNothing);
    expect(
      t.getCenter(pencil).dy,
      closeTo(t.getCenter(find.text('Film Guys')).dy, 1),
    );
    await t.tap(pencil);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField), 'Cinema Club');
    await tap(t, 'Save');
    expect(group.title, 'Cinema Club');
    expect(find.text('Cinema Club'), findsOneWidget);
    await close(t);
  });

  testWidgets('link options fit all looks with large type', (t) async {
    await start(t);
    final group = (await store.createGroup('Film Guys'))!;
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    for (final kit in allLooks) {
      store.saveProfile((p) => p.wear(kit));
      await show(t, GroupPage(group));
      await t.binding.setSurfaceSize(const Size(320, 640));
      await t.pump();
      await tap(t, 'Invite members');
      expect(find.text('One-use link'), findsOneWidget);
      expect(t.takeException(), isNull, reason: kit.id);
      await close(t);
    }
  });

  testWidgets(
    'rolls reserve the profile, hidden and pending names, and previous rolls',
    (t) async {
      await start(t);
      final hidden = store.addFriend(inviteOf(made(21).id))!;
      store.setHidden(hidden, true);
      store.saveProfile((p) => p.name = funName(Random(2)).toUpperCase());
      line.aliases[hidden.id] = (
        localId: 'secret',
        name: funName(Random(3)),
        face: 'heart-love~4',
      );
      final pending = (
        localId: 'unused',
        name: funName(Random(4)),
        face: 'heart-love~4',
      );
      line.pendingIdentities.add(pending);
      for (final seed in [2, 3, 4]) {
        final a = store.randomIdentity(Random(seed));
        final b = store.randomIdentity(Random(seed));
        expect(a.name, isNot(funName(Random(seed))));
        expect(b.name, isNot(a.name));
        expect(b.localId, isNot(a.localId));
      }
      await show(t, Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))));
      await t.tap(find.byTooltip('New group'));
      await t.pumpAndSettle();
      await chooseIdentity(t);
      expect(find.text(line.aliases[hidden.id]!.name), findsNothing);
      await tap(t, 'Pending invitation');
      expect(find.text(pending.name), findsOneWidget);
      await close(t);
    },
  );

  testWidgets('battery report refreshes and clears only after confirmation', (
    t,
  ) async {
    await start(t);
    var loads = 0, clears = 0;
    await show(
      t,
      BatteryPage(
        load: () async {
          loads++;
          return BatterySummary.of([]);
        },
        clear: () async {
          clears++;
        },
        share: () async {},
      ),
    );
    await t.tap(find.byTooltip('Refresh battery report'));
    await t.pumpAndSettle();
    expect(loads, 2);
    await t.tap(find.byTooltip('Clear battery report'));
    await t.pumpAndSettle();
    await tap(t, 'Cancel');
    expect(clears, 0);
    await t.tap(find.byTooltip('Clear battery report'));
    await t.pumpAndSettle();
    await tap(t, 'Clear');
    expect(clears, 1);
    expect(loads, 3);
    await close(t);
  });

  testWidgets(
    'two saved VK identities stay separate in the picker and rename screen',
    (t) async {
      await start(t);
      final a = store.addFriend(inviteOf(made(21).id))!..name = 'Rahul';
      final b = store.addFriend(inviteOf(made(22).id))!..name = 'Radha';
      line.aliases[a.id] = (localId: 'one', name: 'VK', face: 'orb-mint~7');
      line.aliases[b.id] = (localId: 'two', name: 'VK', face: 'orb-mint~7');
      await show(t, Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))));
      await t.tap(find.byTooltip('New group'));
      await t.pumpAndSettle();
      await chooseIdentity(t);
      expect(find.text('VK'), findsNWidgets(2));
      await tap(t, 'Rahul');
      expect(find.byType(CheckboxListTile), findsNothing);
      await t.enterText(find.byType(TextField).last, 'Team');
      await tap(t, 'Make group');
      await t.pumpAndSettle();
      final group = store.friends.singleWhere((c) => c.group != null);
      expect(store.seenAs(group)!.localId, 'one');
      await close(t);
      await show(t, ChatScreen(a));
      await tap(t, 'Rahul');
      expect(find.text('They see you as VK'), findsOneWidget);
      await t.tap(find.byTooltip('Rename identity'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField), 'Vivek');
      await tap(t, 'Rename');
      expect(store.seenAs(a)!.name, 'Vivek');
      expect(find.text('They see you as Vivek'), findsOneWidget);
      expect(a.name, 'Rahul');
      expect(a.nick, isNull);
      expect(group.group!.myself!.name, 'Vivek');
      expect(store.seenAs(b)!.name, 'VK');
      await close(t);
    },
  );

  testWidgets(
    'old name updates cannot undo new ones or rename another member',
    (t) async {
      await start(t);
      final friend = store.addFriend(inviteOf(made(21).id))!..name = 'Rahul';
      final group = (await store.createGroup('Trip'))!;
      final member = await arrive(group, 'Rahul', 11);
      final other = await arrive(group, 'Radha', 12);
      for (final version in [2, 1, 2]) {
        final name = version == 2 ? 'New name' : 'Old name';
        await line.onNote(
          Note(NoteKind.rename, 'f' * 32, '$version|$name', friend.id),
        );
        await line.onGroup(group.group!.me, member, {
          'o': 'name',
          'name': name,
          'version': version,
          'who': other,
        });
      }
      expect(friend.name, 'New name');
      expect(Chat.fromJson(friend.toJson()).theirNameVersion, 2);
      final g = Group.fromJson(group.group!.toJson());
      expect(g.members[member]!.name, 'New name');
      expect(g.members[member]!.nameVersion, 2);
      expect(g.members[other]!.name, 'Radha');
      await close(t);
    },
  );

  testWidgets('saved identities stay out of Profile and hide locked chats', (
    t,
  ) async {
    await start(t);
    final friend = store.addFriend(inviteOf(made(21).id))!
      ..name = 'Totally Lemon';
    final hidden = store.addFriend(inviteOf(made(22).id))!
      ..name = 'Hidden friend';
    line.aliases[friend.id] = line.aliases[hidden.id] = (
      localId: 'saved-1',
      name: 'Spinny Badger',
      face: 'heart-love~4',
    );
    store.setHidden(hidden, true);
    // Namesakes need a local hint. It must only list visible chats.
    final group = (await store.createGroup(
      'Trip',
      as: (localId: 'saved-2', name: 'Spinny Badger', face: 'heart-love~4'),
    ))!;
    await arrive(group, 'Ravi', 11);
    await show(t, const ProfileScreen());
    expect(find.text('Spinny Badger'), findsNothing);
    expect(find.text('My identities'), findsNothing);
    expect(find.text('Notifications'), findsOneWidget);
    await close(t);
    await show(t, Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))));
    await t.tap(find.byTooltip('New group'));
    await t.pumpAndSettle();
    await chooseIdentity(t);
    expect(find.text('Spinny Badger'), findsNWidgets(2));
    Finder inPicker(Finder label) =>
        find.descendant(of: find.byType(BottomSheet).last, matching: label);
    expect(inPicker(find.text('Totally Lemon')), findsOneWidget);
    expect(inPicker(find.textContaining('Hidden friend')), findsNothing);
    store.hiddenOpen = true;
    store.saveProfile((_) {});
    await t.pump();
    expect(inPicker(find.textContaining('Hidden friend')), findsOneWidget);
    store.hiddenOpen = false;
    store.saveProfile((_) {});
    await t.pump();
    expect(inPicker(find.textContaining('Hidden friend')), findsNothing);
    await close(t);
  });

  testWidgets(
    'group identity follows the name and edits from the member list',
    (t) async {
      await start(t);
      final chat = (await store.createGroup(
        'Film Guys',
        as: (localId: 'star', name: 'Star Wolf', face: 'mix-92047~9'),
      ))!;
      await show(t, ChatScreen(chat));
      final text = find.text(
        'In Film Guys you’re Star Wolf',
        findRichText: true,
      );
      expect(
        t.getTopLeft(find.byType(ChatIdentityPicture)).dx,
        greaterThan(t.getTopRight(text).dx),
      );
      expect(find.byIcon(Icons.edit_outlined), findsNothing);
      await tap(t, 'Film Guys');
      await t.tap(find.byTooltip('Rename identity'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField), 'Star Fox');
      await tap(t, 'Rename');
      expect(chat.group!.myself!.name, 'Star Fox');
      expect(chat.title, 'Film Guys');
      await close(t);
    },
  );

  testWidgets('identity stays under the header while typing', (t) async {
    await start(t);
    final friend = store.addFriend(inviteOf(made(21).id))!
      ..name = 'Totally Lemon';
    line.aliases[friend.id] = (
      localId: 'saved-heart-love~4',
      name: 'Spinny Badger',
      face: 'heart-love~4',
    );
    await show(t, ChatScreen(friend));
    final label = find.text(
      'Totally Lemon knows you as Spinny Badger',
      findRichText: true,
    );
    expect(label, findsOneWidget);
    expect(find.text('Alias'), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    final picture = find.byType(ChatIdentityPicture);
    expect(t.getTopLeft(picture).dx, greaterThan(t.getTopRight(label).dx));
    final center = (t.getTopLeft(label).dx + t.getTopRight(picture).dx) / 2;
    expect(center, closeTo(t.getCenter(find.byType(ChatScreen)).dx, 1));
    await t.tap(label);
    await t.pumpAndSettle();
    expect(find.text('Rename'), findsNothing);
    final top = t.getTopLeft(label).dy;
    final header = t.getBottomLeft(find.byTooltip('Chat theme')).dy;
    expect(top - header, inInclusiveRange(0, 50));
    final field = find.byType(EditableText).last;
    await t.enterText(field, 'Hello!');
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    addTearDown(t.view.resetViewInsets);
    await t.pump();
    expect(t.getTopLeft(label).dy, top);
    await t.pump();
    expect(t.getBottomLeft(label).dy, lessThan(t.getTopLeft(field).dy));
    line.aliases.remove(friend.id);
    store.saveProfile((_) {});
    await t.pump();
    expect(
      find.text('Totally Lemon knows you as Asha', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Profile'), findsNothing);
    expect(find.byIcon(Icons.edit_outlined), findsNothing);
    await close(t);
  });

  testWidgets(
    'creation and copy never send, sharing is explicit and uses the same reviewed link',
    (t) async {
      await start(t);
      store.saveProfile((p) => p.name = 'VK');
      final friends = [
        for (final (i, name) in [(21, 'A'), (22, 'B'), (23, 'C')])
          store.addFriend(inviteOf(made(i).id))!..name = name,
      ];
      line.aliases[friends.first.id] = (
        localId: '1',
        name: 'Raja',
        face: 'orb-mint~7',
      );
      final copies = <String>[];
      final messenger = t.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copies.add(call.arguments['text'] as String);
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
      await show(t, Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))));
      await t.tap(find.byTooltip('New group'));
      await t.pumpAndSettle();
      expect(find.byType(CheckboxListTile), findsNothing);
      await t.enterText(find.byType(TextField).last, 'Team');
      await tap(t, 'Make group and copy link');
      await t.pumpAndSettle();
      final group = store.friends.singleWhere((c) => c.group != null);
      final g = group.group!;
      expect(copies, [g.link]);
      expect(g.review, isTrue);
      expect(g.myself!.name, 'VK');
      await close(t);
      await show(t, GroupPage(group));
      expect(find.text('Add people'), findsNothing);
      await tap(t, 'Invite members');
      expect(find.text('Members see you as'), findsOneWidget);
      final label = find.text('Members see you as');
      final picture = find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(MemberPicture),
      );
      final name = find.text('VK');
      expect(t.getCenter(picture).dy, closeTo(t.getCenter(label).dy, 1));
      expect(t.getCenter(name).dy, closeTo(t.getCenter(label).dy, 1));
      expect(t.getTopRight(label).dx, lessThan(t.getTopLeft(picture).dx));
      expect(t.getTopRight(picture).dx, lessThan(t.getTopLeft(name).dx));
      expect(
        (t.getTopLeft(label).dx + t.getTopRight(name).dx) / 2,
        closeTo(t.getCenter(find.byType(BottomSheet)).dx, 1),
      );
      expect(find.text('Reusable link'), findsOneWidget);
      expect(find.text('One-use link'), findsOneWidget);
      expect(find.textContaining('You approve each request'), findsOneWidget);
      expect(find.textContaining('joins without approval'), findsOneWidget);
      await tap(t, 'Copy group link');
      expect(find.text('Group link copied'), findsOneWidget);
      expect(copies, [g.link, g.link]);
      await tap(t, 'Copy a one-use link');
      await tap(t, 'Copy a one-use link');
      expect(find.text('One-use link copied'), findsOneWidget);
      expect(copies.toSet(), hasLength(3));
      expect(g.link, copies.first);
      await tap(t, 'Send link to chats');
      await tap(t, 'They know you as Raja');
      await tap(t, 'B');
      for (final f in friends) {
        expect(f.messages.where((m) => m.kind == MsgKind.invited), isEmpty);
      }
      await tap(t, 'Send link');
      for (final f in friends.take(2)) {
        expect(
          f.messages.singleWhere((m) => m.kind == MsgKind.invited).body,
          '${g.link}|Team',
        );
      }
      expect(
        friends.last.messages.where((m) => m.kind == MsgKind.invited),
        isEmpty,
      );
      expect(g.people, hasLength(1));
      await tap(t, 'Invite members');
      await tap(t, 'Turn off reusable link');
      await tap(t, 'Turn off');
      expect(g.link, isNull);
      expect(line.dropped, Invite.parse(copies.first)!.id);
      expect(find.text('Turn off reusable link'), findsNothing);
      expect(find.text('Copy a one-use link'), findsOneWidget);
      await close(t);
    },
  );

  testWidgets(
    'link sharing ignores stale selections and never changes membership',
    (t) async {
      await start(t);
      final f = store.addFriend(inviteOf(made(21).id))!..name = 'Rahul';
      final group = (await store.createGroup('Team'))!;
      final target = store.groupLinkTarget(group, f)!;
      line.linkDelay = const Duration(seconds: 2);
      final pending = store.sendGroupLink(group, [
        target,
      ], stillOpen: () => true);
      line.aliases[f.id] = (localId: '1', name: 'Raja', face: 'orb-mint~7');
      await t.pump(const Duration(seconds: 3));
      expect(await pending, isFalse);
      expect(f.messages.where((m) => m.kind == MsgKind.invited), isEmpty);
      expect(group.group!.people, hasLength(1));
      store.saveProfile((p) => p.name = 'VK');
      expect(group.group!.myself!.name, 'VK');
      await close(t);
    },
  );

  testWidgets(
    'links are created on demand with progress and ownership rechecked',
    (t) async {
      await start(t);
      final c = (await store.createGroup('Trip'))!;
      line.linkDelay = const Duration(seconds: 2);
      await show(t, GroupPage(c));
      await tap(t, 'Invite members');
      expect(c.group!.link, isNull);
      await tap(t, 'Copy group link');
      expect(find.text('Creating link…'), findsOneWidget);
      c.group!.conflict = true;
      await t.pump(const Duration(seconds: 3));
      await t.pump();
      expect(line.dropped, isNotNull);
      expect(c.group!.link, isNull);
      expect(find.text('Creating link…'), findsNothing);
      await close(t);
    },
  );

  testWidgets('either picture in the chat list opens the group', (t) async {
    await start(t);
    final c = (await store.createGroup('Trip'))!;
    await arrive(c, 'Ravi', 11);
    await arrive(c, 'Meena', 12);
    await show(t, Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))));
    final pictures = find.byType(MemberPicture);
    expect(pictures, findsNWidgets(2));
    for (var i = 0; i < 2; i++) {
      await t.tapAt(t.getCenter(pictures.at(i)));
      await t.pumpAndSettle();
      expect(t.widget<ChatScreen>(find.byType(ChatScreen)).chat, same(c));
      expect(find.byType(InteractiveViewer), findsNothing);
      await t.pageBack();
      await t.pumpAndSettle();
    }
    await close(t);
  });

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

  testWidgets('a signed gap waits for both predecessors and then resumes', (
    t,
  ) async {
    await start(t);
    final c = (await store.createGroup('Trip'))!, g = c.group!;
    final ravi = await arrive(c, 'Ravi', 11),
        asha = await arrive(c, 'Asha', 12);
    final chain = Group.fromJson(jsonDecode(jsonEncode(g.toJson())));
    Map<String, dynamic> handoff(Account author, String next) {
      final prev = chain.term;
      chain
        ..change(chain.members[author.id]!, Role.member)
        ..change(chain.members[next]!, Role.owner);
      chain.term = ++chain.revision;
      final state = chain.list();
      final binding = jsonEncode([
        'handoff',
        prev,
        next,
        '${sha256.convert(utf8.encode(jsonEncode(state)))}',
      ]);
      return <String, dynamic>{
        'from': author.id,
        'next': next,
        'prev': prev,
        'rev': chain.term,
        'state': state,
        'proof': author.groupDecision(chain.term, binding),
      };
    }

    final first = handoff(made(60), ravi);
    final second = handoff(made(11), g.me);
    final last = handoff(made(60), asha);
    Future<void> relay(Map<String, dynamic> record) async {
      await line.onGroup(g.me, ravi, {'o': 'transfer', 'transfer': record});
    }

    await relay(last);
    expect(c.open, isFalse);
    expect(Group.fromJson(jsonDecode(jsonEncode(g.toJson()))).gap, last);
    expect(g.isOwner, isFalse);
    await relay(first);
    expect(g.owner?.id, ravi);
    expect(c.open, isFalse);
    await relay(second);
    expect(g.transfers, [first, second, last]);
    expect(g.owner?.id, asha);
    expect(c.open, isTrue);
    expect(g.stamp, chain.stamp);
    await close(t);
  });

  testWidgets(
    'only conflicting authenticated transfers freeze a group across restarts',
    (t) async {
      await start(t);
      final c = (await store.createGroup('Trip'))!, g = c.group!;
      final ravi = await arrive(c, 'Ravi', 11),
          asha = await arrive(c, 'Asha', 12);
      final other = Group.fromJson(jsonDecode(jsonEncode(g.toJson())));
      await store.transferOwnership(c, g.members[ravi]!);
      final first = g.transfers.single;
      await line.onGroup(g.me, ravi, {'o': 'transfer', 'transfer': first});
      expect(g.paused, isFalse);
      other
        ..change(other.myself!, Role.member)
        ..change(other.members[asha]!, Role.owner);
      other.term = ++other.revision;
      final state = other.list();
      final record = {...first, 'next': asha, 'state': state};
      await line.onGroup(g.me, asha, {'o': 'transfer', 'transfer': record});
      expect(
        g.paused,
        isFalse,
        reason: 'an unauthenticated claim cannot stop a chat',
      );
      final binding = jsonEncode([
        'handoff',
        0,
        asha,
        '${sha256.convert(utf8.encode(jsonEncode(state)))}',
      ]);
      record['proof'] = made(60).groupDecision(other.term, binding);
      await line.onGroup(g.me, asha, {'o': 'transfer', 'transfer': record});
      expect(c.open, isFalse);
      expect(Group.fromJson(g.toJson()).conflict, isTrue);
      store.send(c, MsgKind.text, 'held');
      expect(c.messages.any((m) => m.body == 'held'), isFalse);
      await close(t);
    },
  );

  testWidgets('no successor can appoint themselves before or after a goodbye', (
    t,
  ) async {
    await start(t);
    final asked = inviteOf(made(20).id, group: true);
    final c = (await store.joinGroup(asked))!, me = c.group!.me;
    final cards = [made(11).card, made(12).card, line.entered];
    final [asha, ravi, _] = [for (final c in cards) c.id];
    expect(line.entered.id, me);
    Group seenBy(String who) => Group(
      me: who,
      name: 'Trip',
      members: {
        for (final (i, card) in cards.indexed)
          card.id: Member(
            card.id,
            card: card,
            name: 'P$i',
            role: i == 0 ? Role.owner : Role.member,
            at: i,
          ),
      },
    );
    Future<void> hears(String from, Map<String, dynamic> words) =>
        line.onGroup(me, from, words);
    await hears(asked.id, {
      ...seenBy(asha).list(),
      'pair': offer(made(11), me),
    });
    expect((c.group!.isIn, c.group!.owner!.id), (true, asha));
    final after = seenBy(ravi)
      ..leave(asha)
      ..revision = 2;
    after.members[ravi]!.role = Role.owner;
    await hears(ravi, after.list());
    expect(c.group!.owner!.id, asha);
    await hears(asha, {'o': 'bye', 'proof': made(11).groupDecision(0, '')});
    await hears(ravi, after.list());
    expect(c.group!.owner, isNull);
    expect(c.group!.isIn, isTrue);
    await close(t);
  });

  testWidgets('names over messages, once for several in a row', (t) async {
    await start(t);
    final c = (await store.createGroup('Trip'))!;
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

  testWidgets(
    'privacy settings inherit, override and follow the device again',
    (t) async {
      await start(t);
      final c = (await store.createGroup('Trip'))!;
      await show(t, GroupPage(c));
      await tap(t, 'Chat privacy');
      expect(find.text('Inherit (off)'), findsNWidgets(5));
      await tap(t, 'Typing indicators');
      await tap(t, 'Enabled');
      expect(c.shares(Activity.typing, store.profile), isTrue);
      await tap(t, 'Read receipts');
      await tap(t, 'Disabled');
      store.saveProfile((p) => p.setDefault(Activity.read, true));
      await t.pump();
      expect(c.shares(Activity.read, store.profile), isFalse);
      await tap(t, 'Read receipts');
      await tap(t, 'Inherit (on)');
      expect(c.shares(Activity.read, store.profile), isTrue);
      await close(t);
    },
  );

  testWidgets('ownership transfer requires explicit confirmation', (t) async {
    await start(t);
    final c = (await store.createGroup('Trip'))!, g = c.group!;
    final ravi = await arrive(c, 'Ravi', 20);
    await show(t, GroupPage(c));
    await tap(t, 'Ravi');
    await tap(t, 'Transfer ownership');
    expect(g.isOwner, isTrue);
    await tap(t, 'Transfer');
    expect(g.owner!.id, ravi);
    expect(find.text('Owner'), findsOneWidget);
    expect(find.text('Add people'), findsNothing);
    expect(find.text('Invite members'), findsNothing);
    expect(find.byTooltip('Edit group name'), findsNothing);
    await close(t);
  });

  testWidgets('two members compare the group', (t) async {
    await start(t);
    final c = (await store.createGroup('Trip'))!, g = c.group!;
    await show(t, GroupPage(c));
    expect(find.text('Compare the group'), findsNothing, reason: 'alone');
    final ravi = await arrive(c, 'Ravi', 20);
    await arrive(c, 'Meena', 22);
    // What the others have, made from the list as it is sent.
    Group other(void Function(List<dynamic> members) change) {
      final list = jsonDecode(jsonEncode(g.list())) as Map<String, dynamic>;
      change(list['m'] as List);
      final o = Group(me: ravi, joining: 'link');
      expect(o.take('link', list), isTrue);
      return o..joining = null;
    }

    final good = other((_) {});
    expect(good.code, g.code);
    // An admin who sits between: Meena is somebody else on Ravi's phone.
    final bad = other((m) {
      final meena = m.firstWhere((m) => m['n'] == 'Meena');
      meena['c'] = '${made(23).card}';
    });
    // The comparison includes the admission record.
    final key = other((m) {
      final meena = m.firstWhere((m) => m['n'] == 'Meena');
      meena['at'] += 1;
    });
    for (final o in [bad, key]) {
      expect(o.code, isNot(g.code));
    }

    await show(t, GroupPage(c));
    await tap(t, 'Compare the group');
    final page = t.state<GroupCodeState>(find.byType(GroupCode));
    page.check(bad.scanCode);
    await t.pump();
    expect(find.text('Not the same'), findsOneWidget);
    expect(find.textContaining('Only on your phone: Meena.'), findsOneWidget);
    expect(g.compared, isNull);
    page.check(key.scanCode);
    await t.pump();
    expect(find.text('Not the same'), findsOneWidget);
    page.check('https://example.com');
    await t.pump();
    expect(find.textContaining('not the code of a group'), findsOneWidget);
    page.check(good.scanCode);
    await t.pump();
    expect(find.text('It is the same group'), findsOneWidget);
    expect(Group.fromJson(g.toJson()).compared, g.everybody);
    expect(t.takeException(), isNull);
    // Somebody new is not part of it yet.
    await arrive(c, 'Kabir', 24);
    await t.pumpWidget(const SizedBox());
    await show(t, GroupPage(c));
    await t.scrollUntilVisible(find.text('Compare the group'), 200);
    expect(find.text('People changed since you compared'), findsOneWidget);
    // It fits on a small phone with large letters.
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(const SizedBox());
    await show(t, GroupCode(c));
    await t.binding.setSurfaceSize(const Size(320, 640));
    await t.pump(const Duration(milliseconds: 300));
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('a message says so until it is certain who wrote it', (t) async {
    await start(t);
    final c = (await store.createGroup('Trip'))!;
    final ravi = await arrive(c, 'Ravi', 20), other = made(21).id;
    final me = c.group!.me;
    Future<Message> says(String text, {String? doubt}) async {
      final m = Message(
        MsgKind.text,
        text,
        mine: false,
        id: groupMessageId(ravi),
      )..doubt = doubt;
      await line.onMessage(Envelope(ravi, 'Fake', m, 'pals_1', null, me));
      return m;
    }

    final first = await says('one', doubt: 'x'), two = await says('two');
    await says('three', doubt: 'y');
    await show(t, ChatScreen(c));
    expect(find.text('Not confirmed yet · '), findsNWidgets(2));
    expect(c.group!.members[ravi]!.name, 'Ravi');
    expect(Message.fromJson(first.toJson()).doubt, 'x');
    expect(two.toJson().containsKey('du'), isFalse);
    await line.onCertain(me, other, 'x');
    await line.onCertain(me, ravi, 'z');
    await t.pump();
    expect(find.text('Not confirmed yet · '), findsNWidgets(2));
    await line.onCertain(me, ravi, 'x');
    await t.pump();
    expect(find.text('Not confirmed yet · '), findsOneWidget);
    expect(first.doubt, isNull);
    // On a small phone with large letters it still fits.
    t.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.binding.setSurfaceSize(const Size(320, 640));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Not confirmed yet · '), findsOneWidget);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('disappearing messages are chosen on the page', (t) async {
    await start(t);
    final c = (await store.createGroup('Trip'))!;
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

  testWidgets('owners can remove members, others cannot', (t) async {
    await start(t);
    final c = (await store.createGroup('Trip'))!;
    final ravi = await arrive(c, 'Ravi', 11);
    await show(t, GroupPage(c));
    for (final text in ['Invite members', 'Ravi', 'Leave group']) {
      await t.scrollUntilVisible(find.text(text), 200);
      expect(find.text(text), findsOneWidget, reason: text);
    }
    await t.drag(find.byType(ListView), const Offset(0, 2000));
    await t.pump(const Duration(milliseconds: 600));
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
    expect(find.text('Invite members'), findsNothing);
    expect(find.byTooltip('Edit group name'), findsNothing);
    await tap(t, 'Meena');
    expect(find.text('Transfer ownership'), findsNothing);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('waiting to be let in, then out again', (t) async {
    await start(t);
    final c = (await store.createGroup('Trip'))!;
    await arrive(c, 'Ravi', 11);
    store.leaveGroup(c);
    await show(t, ChatScreen(c));
    expect(find.text('You are not in this group.'), findsOneWidget);
    expect(find.text('Message'), findsNothing);
    expect(t.takeException(), isNull);
    await close(t);
  });

  /// A group that this phone came into with [link], as [me].
  Chat joinedWith(Invite link, SeenAs me, {bool owner = false}) {
    final self = made(40).card, other = made(41).card;
    final c = Chat(
      'g${newId()}',
      'Film Guys',
      'orb-mint~7',
      group: Group(
        me: self.id,
        cameBy: link.id,
        members: {
          self.id: Member(
            self.id,
            card: self,
            name: me.name,
            role: owner ? Role.owner : Role.member,
            at: 2,
          ),
          other.id: Member(
            other.id,
            card: other,
            name: 'Raja',
            role: owner ? Role.member : Role.owner,
            at: 1,
          ),
        },
      ),
    );
    line.aliases[c.id] = me;
    store.addSample(c);
    return c;
  }

  const fox = (localId: 'fox', name: 'Sunny Fox', face: 'orb-mint~7'),
      owl = (localId: 'owl', name: 'Calm Owl', face: 'heart-love~4');

  testWidgets(
    'the same link in the chat of another identity says who joined already',
    (t) async {
      await start(t);
      final friend = store.addFriend(inviteOf(made(21).id))!..name = 'Raja';
      line.aliases[friend.id] = owl;
      final link = inviteOf(made(22).id, group: true);
      friend.messages.add(
        Message(MsgKind.invited, '${link.link}|Film Guys', mine: false),
      );
      await show(t, ChatScreen(friend));
      expect(find.text('Group invitation'), findsOneWidget);

      final group = joinedWith(link, fox);
      await t.pumpAndSettle();
      expect(find.text('Already joined as Sunny Fox'), findsOneWidget);
      expect(find.text('Group invitation'), findsNothing);
      await tap(t, 'Open group');
      await t.pumpAndSettle();
      expect(find.text('Join Film Guys?'), findsNothing);
      expect(t.widget<ChatScreen>(find.byType(ChatScreen).last).chat, group);
      await t.pageBack();
      await t.pumpAndSettle();

      // Hidden, nothing says that it is there.
      store.setHidden(group, true);
      await t.pumpAndSettle();
      expect(find.text('Group invitation'), findsOneWidget);
      await tap(t, 'View invitation');
      expect(
        find.text('That invite link is not valid. Ask for a new one.'),
        findsOneWidget,
      );
      expect(find.text('Join Film Guys?'), findsNothing);
      await close(t);
    },
  );

  testWidgets('every identity but the default can be deleted', (t) async {
    await start(t);
    final a = store.addFriend(inviteOf(made(21).id))!..name = 'Raja';
    final b = store.addFriend(inviteOf(made(22).id))!..name = 'Rahul';
    final plain = store.addFriend(inviteOf(made(23).id))!..name = 'Meena';
    line.aliases[a.id] = fox;
    line.aliases[b.id] = owl;
    final group = joinedWith(
      inviteOf(made(24).id, group: true),
      fox,
      owner: true,
    );
    await show(t, const ProfileScreen());
    await tap(t, 'Advanced settings');
    await t.pumpAndSettle();
    final row = find.text('Identities');
    expect(row, findsOneWidget);
    // Over everything else on the page.
    for (final other in ['Hide my IP address', 'Licenses']) {
      if (find.text(other).evaluate().isEmpty) continue;
      expect(
        t.getCenter(row).dy,
        lessThan(t.getCenter(find.text(other)).dy),
        reason: other,
      );
    }
    await tap(t, 'Identities');
    await t.pumpAndSettle();
    expect(find.text('Asha'), findsOneWidget);
    expect(find.text('Default'), findsOneWidget);
    expect(find.text('1 friend, 1 group'), findsOneWidget);
    expect(find.text('Delete'), findsNWidgets(2));

    final delete = find.bySemanticsLabel('Delete Sunny Fox');
    await t.tap(delete);
    await t.pumpAndSettle();
    expect(find.text('Delete Sunny Fox?'), findsOneWidget);
    expect(
      find.textContaining('Nobody can manage “Film Guys”'),
      findsOneWidget,
    );
    await tap(t, 'Cancel');
    await t.pumpAndSettle();
    expect(store.friends, containsAll([a, b, plain, group]));

    await t.tap(delete);
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Delete'));
    await t.pumpAndSettle();
    expect(find.text('Sunny Fox is deleted'), findsOneWidget);
    expect(find.text('Sunny Fox'), findsNothing);
    expect(find.text('Delete'), findsOneWidget);
    expect(store.visibleChats, unorderedEquals([b, plain]));
    expect(group.group!.isIn, isFalse);
    await close(t);
  });

  testWidgets('it holds in every look, and with large letters', (t) async {
    await start(t);
    final c = (await store.createGroup('A rather long name for a group'))!;
    final ravi = await arrive(c, 'Ravi with a long name', 11);
    final m = Message(MsgKind.text, 'hi', mine: false, id: groupMessageId(ravi))
      ..myReaction = '❤️';
    await line.onMessage(Envelope(ravi, 'x', m, null, null, c.group!.me));
    await line.onGroup(c.group!.me, ravi, {'o': 'react', 'i': m.id, 'e': '👍'});
    t.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    for (final kit in allLooks) {
      final style = kit.id;
      store.saveProfile((p) => p.wear(kit));
      for (final page in [ChatScreen(c), GroupPage(c)]) {
        await show(t, page);
        expect(t.takeException(), isNull, reason: '$style $page');
      }
    }
    await close(t);
  });
}
