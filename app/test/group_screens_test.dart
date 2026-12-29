// What people see of a group. No server: a line that says yes.
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/chats/chat_screen.dart';
import 'package:nudge/chats/chats_screen.dart';
import 'package:nudge/chats/group_code.dart';
import 'package:nudge/chats/group_page.dart';
import 'package:nudge/core/crypto.dart';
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

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  }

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
      await tap(t, 'Use a saved identity');
      expect(find.text('VK'), findsNWidgets(2));
      await tap(t, 'Rahul');
      expect(find.text('They know you as VK'), findsNWidgets(2));
      await t.enterText(find.byType(TextField).last, 'Team');
      await tap(t, 'Make group');
      await t.pumpAndSettle();
      final group = store.friends.singleWhere((c) => c.group != null);
      expect(store.seenAs(group)!.localId, 'one');
      await close(t);
      await show(t, const ProfileScreen());
      await tap(t, 'My identities');
      await tap(t, 'Alias · 2 chats');
      expect(find.text('Rahul'), findsOneWidget);
      expect(find.text('Radha'), findsNothing);
      await tap(t, 'Rename identity');
      await t.enterText(find.byType(TextFormField), 'Vivek');
      await tap(t, 'Rename');
      expect(store.seenAs(a)!.name, 'Vivek');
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
      final group = (await store.createGroup('Trip', []))!;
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

  testWidgets('My identities shows visible people and collapses on lock', (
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
    final group = (await store.createGroup('Trip', []))!;
    await arrive(group, 'Ravi', 11);
    await show(t, const ProfileScreen());
    expect(find.text('Spinny Badger'), findsNothing);
    await tap(t, 'My identities');
    expect(find.text('Alias · 1 chat'), findsOneWidget);
    await tap(t, 'Spinny Badger');
    expect(find.text('Totally Lemon'), findsOneWidget);
    expect(find.text('Hidden friend'), findsNothing);
    await tap(t, 'Asha');
    expect(find.text('Ravi'), findsOneWidget);
    expect(find.text('Trip'), findsOneWidget);
    expect(find.text('Totally Lemon'), findsNothing);
    store.hiddenOpen = true;
    store.saveProfile((_) {});
    await t.pump();
    await tap(t, 'My identities');
    await tap(t, 'Spinny Badger');
    expect(find.text('Hidden friend'), findsOneWidget);
    store.hiddenOpen = false;
    store.saveProfile((_) {});
    await t.pump();
    expect(find.text('Spinny Badger'), findsNothing);
    expect(find.text('Hidden friend'), findsNothing);
    await close(t);
  });

  testWidgets('composer keeps the outgoing identity visible while typing', (
    t,
  ) async {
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
    expect(find.text('Alias'), findsOneWidget);
    final field = find.byType(EditableText).last;
    await t.enterText(field, 'Hello!');
    await t.pump();
    expect(t.getBottomLeft(label).dy, lessThan(t.getTopLeft(field).dy));
    line.aliases.remove(friend.id);
    store.saveProfile((_) {});
    await t.pump();
    expect(
      find.text('Totally Lemon knows you as Asha', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('Profile'), findsOneWidget);
    await close(t);
  });

  testWidgets(
    'one action sends a private link to Rahul alone through the Raja chat',
    (t) async {
      await start(t);
      store.saveProfile((p) => p.name = 'VK');
      final a = store.addFriend(inviteOf(made(21).id))!..name = 'Rahul';
      final b = store.addFriend(inviteOf(made(22).id))!..name = 'Radha';
      line.aliases[a.id] = (localId: 'one', name: 'Raja', face: 'orb-mint~7');
      line.aliases[b.id] = (
        localId: 'two',
        name: 'Maharaja',
        face: 'orb-mint~7',
      );
      final group = (await store.createGroup('Team', []))!;
      await show(t, GroupPage(group));
      await tap(t, 'Add people');
      await tap(t, 'They know you as Raja');
      expect(a.messages.where((m) => m.kind == MsgKind.invited), isEmpty);
      await tap(t, 'Send private link');
      expect(a.messages.where((m) => m.kind == MsgKind.invited), hasLength(1));
      expect(b.messages.where((m) => m.kind == MsgKind.invited), isEmpty);
      expect(a.last!.body, isNot(contains('Raja')));
      await close(t);
    },
  );

  testWidgets('mixed selection sends one private link per selected chat', (
    t,
  ) async {
    await start(t);
    final friend = store.addFriend(inviteOf(made(21).id))!..name = 'Rahul';
    final alternate = store.addFriend(inviteOf(made(22).id))!..name = 'Raj';
    line.aliases[alternate.id] = (
      localId: 'saved-heart-love~4',
      name: 'ABC',
      face: 'heart-love~4',
    );
    final group = (await store.createGroup('Trip', []))!;
    await show(t, GroupPage(group));
    await tap(t, 'Add people');
    await tap(t, 'They know you as Asha');
    await tap(t, 'They know you as ABC');
    await tap(t, 'Send private links');
    expect(
      friend.messages.where((m) => m.kind == MsgKind.invited),
      hasLength(1),
    );
    expect(
      alternate.messages.where((m) => m.kind == MsgKind.invited),
      hasLength(1),
    );
    await close(t);
  });

  testWidgets('a profile rename keeps the original group relationships', (
    t,
  ) async {
    await start(t);
    final friend = store.addFriend(inviteOf(made(21).id))!..name = 'Rahul';
    final group = (await store.createGroup('Trip', []))!;
    final g = group.group!;
    expect(
      store.groupInviteChoice(friend, group: group)!.differentIdentities,
      isFalse,
    );
    store.saveProfile(
      (p) => p
        ..name = 'VK'
        ..face = 'heart-love~4',
    );
    final choice = store.groupInviteChoice(friend, group: group)!;
    expect(choice.differentIdentities, isFalse);
    expect(choice.member.name, 'VK');
    expect(choice.sender.name, 'VK');
    expect(g.myself!.name, 'VK');
    expect(store.displayedIdentity(group)!.person.name, 'VK');
    expect(await store.inviteToGroup(group, friend), isTrue);
    await close(t);
  });

  testWidgets(
    'switching the group identity clears direct recipients and offers a separate link',
    (t) async {
      await start(t);
      final friend = store.addFriend(inviteOf(made(21).id))!..name = 'Ravi';
      await show(t, Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))));
      await t.tap(find.byTooltip('New group'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, 'Trip');
      await t.tap(find.byType(CheckboxListTile));
      await t.pump();
      expect(
        t.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
        isTrue,
      );
      await t.tap(find.byTooltip('Surprise name and picture'));
      await t.pumpAndSettle();
      final row = t.widget<CheckboxListTile>(find.byType(CheckboxListTile));
      expect(row.value, isFalse);
      expect(row.onChanged, isNotNull);
      expect(find.textContaining('They know you as'), findsOneWidget);
      await tap(t, 'Make group and show link');
      expect(find.text('Copy link'), findsOneWidget);
      expect(friend.messages.where((m) => m.kind == MsgKind.invited), isEmpty);
      await close(t);
    },
  );

  testWidgets(
    'a different private alias or a change while creating the invitation blocks delivery',
    (t) async {
      await start(t);
      final friend = store.addFriend(inviteOf(made(21).id))!..name = 'Ravi';
      final group = (await store.createGroup('Trip', []))!;
      line.linkDelay = const Duration(seconds: 2);
      final pending = store.inviteToGroup(group, friend);
      line.aliases[friend.id] = (
        localId: 'saved-orb-mint~7',
        name: store.profile.name,
        face: 'orb-mint~7',
      );
      await t.pump(const Duration(seconds: 3));
      expect(await pending, isFalse);
      expect(line.dropped, isNotNull);
      expect(await store.inviteToGroup(group, friend), isFalse);
      final choice = store.groupInviteChoice(friend, group: group)!;
      final approved = store.privateGroupLink(group, expected: choice);
      line.aliases[friend.id] = (
        localId: 'saved-orb-mint~7',
        name: 'Changed',
        face: 'orb-mint~7',
      );
      await t.pump(const Duration(seconds: 3));
      expect(await approved, isNull);
      line.aliases[friend.id] = choice.sender;
      final confirmed = store.inviteToGroup(group, friend, expected: choice);
      line.aliases[group.id] = (
        localId: 'new-group',
        name: 'Asha',
        face: store.profile.face,
      );
      await t.pump(const Duration(seconds: 3));
      expect(await confirmed, isFalse);
      line.aliases.remove(group.id);
      expect(friend.messages.where((m) => m.kind == MsgKind.invited), isEmpty);
      await show(t, GroupPage(group));
      await tap(t, 'Add people');
      expect(find.text('They know you as Asha'), findsOneWidget);
      expect(find.text('Show group link'), findsOneWidget);
      await close(t);
    },
  );

  for (final fresh in [true, false]) {
    testWidgets(
      'make separate links for two aliases in ${fresh ? "New group" : "Add people"}',
      (t) async {
        await start(t);
        final a = store.addFriend(inviteOf(made(21).id))!
          ..name = 'Quiet Pancake';
        final b = store.addFriend(inviteOf(made(22).id))!
          ..name = 'Doodly Lemon';
        line.aliases[a.id] = (
          localId: 'saved-heart-love~4',
          name: 'Disco Otter',
          face: 'heart-love~4',
        );
        line.aliases[b.id] = (
          localId: 'saved-orb-mint~7',
          name: 'Snowy Sky',
          face: 'orb-mint~7',
        );
        if (fresh) {
          await show(
            t,
            Scaffold(body: ChatsScreen(dropped: ValueNotifier(false))),
          );
          await t.tap(find.byTooltip('New group'));
          await t.pumpAndSettle();
          await t.enterText(find.byType(TextField).last, 'Trip');
          await t.pump();
        } else {
          final group = (await store.createGroup('Trip', []))!;
          await show(t, GroupPage(group));
          await tap(t, 'Add people');
        }
        await tap(t, 'They know you as Disco Otter');
        await tap(t, 'They know you as Snowy Sky');
        await tap(t, 'Send private links');
        await t.pumpAndSettle();
        final links = <String>{};
        for (final c in [a, b]) {
          final card = c.messages.singleWhere((m) => m.kind == MsgKind.invited);
          final (link, title) = groupInviteOf(card.body)!;
          expect(title, 'Trip');
          expect(links.add(link.id), isTrue);
        }
        expect(t.takeException(), isNull);
        await close(t);
      },
    );
  }

  testWidgets('group link shows progress until the link can be shared', (
    t,
  ) async {
    await start(t);
    final c = (await store.createGroup('Trip', []))!;
    line.linkDelay = const Duration(seconds: 2);
    await show(t, GroupPage(c));
    await tap(t, 'Group link');
    expect(find.text('Creating link…'), findsOneWidget);
    expect(find.text('Share link'), findsNothing);
    await t.pump(const Duration(seconds: 3));
    await t.pump();
    expect(find.text('Creating link…'), findsNothing);
    expect(find.text('Share link'), findsOneWidget);
    await close(t);
  });

  testWidgets('either picture in the chat list opens the group', (t) async {
    await start(t);
    final c = (await store.createGroup('Trip', []))!;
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
    final c = (await store.createGroup('Trip', []))!, g = c.group!;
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
      final c = (await store.createGroup('Trip', []))!, g = c.group!;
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

  testWidgets(
    'privacy settings inherit, override and follow the device again',
    (t) async {
      await start(t);
      final c = (await store.createGroup('Trip', []))!;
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
    final c = (await store.createGroup('Trip', []))!, g = c.group!;
    final ravi = await arrive(c, 'Ravi', 20);
    await show(t, GroupPage(c));
    await tap(t, 'Ravi');
    await tap(t, 'Transfer ownership');
    expect(g.isOwner, isTrue);
    await tap(t, 'Transfer');
    expect(g.owner!.id, ravi);
    expect(find.text('Owner'), findsOneWidget);
    expect(find.text('Add people'), findsNothing);
    expect(find.text('Group link'), findsNothing);
    await close(t);
  });

  testWidgets('two members compare the group', (t) async {
    await start(t);
    final c = (await store.createGroup('Trip', []))!, g = c.group!;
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
    final c = (await store.createGroup('Trip', []))!;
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

  testWidgets('owners can remove members, others cannot', (t) async {
    await start(t);
    final c = (await store.createGroup('Trip', []))!;
    final ravi = await arrive(c, 'Ravi', 11);
    await show(t, GroupPage(c));
    for (final text in ['Add people', 'Group link', 'Ravi', 'Leave group']) {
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
    expect(find.text('Group link'), findsNothing);
    await tap(t, 'Meena');
    expect(find.text('Transfer ownership'), findsNothing);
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
