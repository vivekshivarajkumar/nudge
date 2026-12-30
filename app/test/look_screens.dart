// The screens every look is tried on, with made-up friends. Used by
// looks_test.dart and by the picture tool, tool/look_sheet_test.dart.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/chats/add_friend.dart';
import 'package:nudge/chats/chat_screen.dart';
import 'package:nudge/chats/chats_screen.dart';
import 'package:nudge/chats/friend_page.dart';
import 'package:nudge/chats/group_page.dart';
import 'package:nudge/chats/scan_friend.dart';
import 'package:nudge/chats/typing_hearts.dart';
import 'package:nudge/core/battery.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/groups.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/road.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/core/transport.dart';
import 'package:nudge/home.dart';
import 'package:nudge/looks/all_looks.dart';
import 'package:nudge/looks/colours.dart';
import 'package:nudge/looks/look_chooser.dart';
import 'package:nudge/looks/look_kit.dart';
import 'package:nudge/profile/battery_page.dart';
import 'package:nudge/profile/profile_screen.dart';
import 'package:nudge/splash/open_chats.dart';
import 'package:nudge/splash/fresh_start_screen.dart';
import 'package:nudge/splash/splash_screen.dart';
import 'package:nudge/splash/welcome_screen.dart';
import 'package:nudge/splash/your_profile_screen.dart';
import 'package:nudge/voice/voice.dart';
import 'package:sodium/sodium_sumo.dart';

import 'store_kit.dart';

/// A screen, and how to get to it from Home.
typedef Steps = Future<void> Function(WidgetTester t, Store s);

/// Text outside a page gets Flutter's warning style: yellow lines under it.
void expectNoStrayText(WidgetTester t, String where) {
  for (final text in t.renderObjectList<RenderParagraph>(
    find.byType(RichText, skipOffstage: false),
  )) {
    expect(
      '${text.text.style?.debugLabel}',
      isNot(contains('fallback style')),
      reason: '$where: "${text.text.toPlainText()}" needs a Material',
    );
  }
}

Future<void> settle(WidgetTester t, [int ms = 900]) async {
  for (var i = 0; i < ms ~/ 60; i++) {
    await t.pump(const Duration(milliseconds: 60));
  }
}

NavigatorState _nav(WidgetTester t) => t.state(find.byType(Navigator).first);

Steps _push(Widget Function(Store s) page) => (t, s) async {
  _nav(t).push(MaterialPageRoute(builder: (_) => page(s)));
  await settle(t);
};

/// Every screen a look must work on. A new screen of the app goes in here, or
/// in [oneLook] with the reason. looks_test.dart fails until it does.
final lookScreens = <String, (List<String> classes, Steps go)>{
  'chats': (['ChatsScreen'], (t, s) async {}),
  // The colours of the look, above the lowered chats. Looks without colours
  // have no button, and show Chats as it is.
  'colours': (
    [],
    (t, s) async {
      final open = find.byTooltip('Colours');
      if (open.evaluate().isEmpty) return;
      await t.tap(open);
      await settle(t);
      expect(find.byType(ColourDrop), findsOneWidget);
    },
  ),
  'lock': (
    [],
    (t, s) async {
      await t.tap(find.byTooltip(Brand.name));
      await settle(t);
    },
  ),
  'hidden': (
    [],
    (t, s) async {
      s.chatById('demo-divya')!.hidden = true;
      s.hiddenOpen = true;
      s.saveProfile((_) {});
      await settle(t);
      expect(find.text('Lock now'), findsOneWidget);
      final kit = t.element(find.text('Lock now')).skin.kit;
      expect(kit.id, s.kit.id, reason: 'hidden mode keeps the look');
    },
  ),
  'stickers': (
    ['PacksScreen'],
    (t, s) async {
      await t.tap(find.text('Stickers').last);
      await settle(t);
    },
  ),
  'profile': (
    ['ProfileScreen'],
    (t, s) async {
      await t.tap(find.text('Profile').last);
      await settle(t);
    },
  ),
  'chat': (
    ['ChatScreen'],
    (t, s) async {
      await _push((s) => ChatScreen(s.chatById('demo-meera')!))(t, s);
      await t.tap(find.byTooltip('Keyboard'));
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(t);
    },
  ),
  // "Hide my IP address" is on, since the last few messages.
  'tor': (
    [],
    (t, s) async {
      final chat = s.chatById('demo-meera')!;
      final mine = chat.messages.where((m) => m.mine && !m.isLine).toList();
      for (final m in mine.skip(mine.length ~/ 2)) {
        m.tor = true;
      }
      s.saveProfile((p) => p.hideAddress = true);
      Road.up = true;
      addTearDown(() => Road.up = false);
      s.transport = QuietLine()..online.value = true;
      await _push((s) => ChatScreen(chat))(t, s);
      await t.tap(find.byTooltip('Keyboard'));
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(t);
      expect(find.text('You are messaging through Tor'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Tor is on')), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('Sent through Tor')),
        findsNWidgets(2),
      );
    },
  ),
  // Something came above what was read already.
  'late': (
    [],
    (t, s) async {
      final chat = s.chatById('demo-meera')!;
      chat.messages.firstWhere((m) => !m.mine && !m.isLine).late = Late.shown;
      await _push((s) => ChatScreen(chat))(t, s);
      await t.tap(find.byTooltip('Keyboard'));
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(t);
      expect(find.text('A message came late'), findsOneWidget);
    },
  ),
  // A friend is typing, and hearts jump out of a message.
  'love': (
    [],
    (t, s) async {
      final chat = s.chatById('demo-meera')!;
      s.profile.shareSeen = true;
      await _push((s) => ChatScreen(chat))(t, s);
      await t.tap(find.byTooltip('Keyboard'));
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(t);
      s.typed(chat);
      s.saveProfile((_) {});
      await settle(t);
      expect(find.byType(TypingHearts), findsOneWidget);
      s.heart(chat.messages[3]);
      await settle(t, 240);
    },
  ),
  // The end of a nudge fight.
  'fight': (
    [],
    (t, s) async {
      final chat = s.chatById('demo-meera')!;
      await _push((s) => ChatScreen(chat))(t, s);
      await t.tap(find.byTooltip('Keyboard'));
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(t);
      s.nudgeFights.value++;
      await settle(t, 780);
    },
  ),
  // A chat with a wallpaper: the friend's page behind it keeps the look.
  'friend from a wallpaper': (
    [],
    (t, s) async {
      final chat = s.chatById('demo-meera')!..theme = 1;
      await _push((s) => ChatScreen(chat))(t, s);
      await t.tap(find.text('Asha').first);
      await settle(t);
      expect(t.element(find.text('Nickname')).skin.kit.id, s.kit.id);
    },
  ),
  // The switches turned on, and the last settings.
  'profile below': (
    [],
    (t, s) async {
      s.hiddenOpen = true;
      await t.tap(find.text('Profile').last);
      await settle(t);
      expect(
        t.element(find.text('Vibration')).skin.kit.id,
        s.kit.id,
        reason: 'hidden mode keeps the look here too',
      );
      await t.drag(find.text('Vibration'), const Offset(0, -900));
      await settle(t);
    },
  ),
  'tray': ([], _push((s) => ChatScreen(s.chatById('demo-meera')!))),
  'friend': (
    ['FriendPage'],
    _push((s) => FriendPage(s.chatById('demo-meera')!)),
  ),
  'group': (
    ['GroupPage'],
    (t, s) async {
      final c = _group(s);
      await _push((s) => GroupPage(c))(t, s);
    },
  ),
  'group chat': (
    [],
    (t, s) async {
      final c = _group(s);
      await _push((s) => ChatScreen(c))(t, s);
      await t.tap(find.byTooltip('Keyboard'));
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(t);
    },
  ),
  'group invitation': (
    [],
    (t, s) async {
      final asha = s.chatById('demo-meera')!, c = _group(s);
      final link = inviteOf(
        c.group!.owner!.id,
        host: 'chat.example.com',
        group: true,
      ).link;
      asha.messages.add(
        Message(MsgKind.invited, '$link|Trip to Goa', mine: false),
      );
      await _push((s) => ChatScreen(asha))(t, s);
      await t.tap(find.byTooltip('Keyboard'));
      FocusManager.instance.primaryFocus?.unfocus();
      await settle(t);
    },
  ),
  'new group': (
    [],
    (t, s) async {
      _group(s);
      await t.tap(find.byTooltip('New group'));
      await settle(t);
    },
  ),
  // Another name and picture for one friend or one group.
  'name for a link': (
    [],
    (t, s) async {
      await t.tap(find.text('Profile').last);
      await settle(t);
      await t.tap(find.text('Invite friends'));
      await settle(t);
      expect(find.text('Share link'), findsOneWidget);
    },
  ),
  'another name': (
    [],
    (t, s) async {
      await t.tap(find.text('Profile').last);
      await settle(t);
      await t.tap(find.text('Invite friends'));
      await settle(t);
      await t.tap(find.byTooltip('Choose identity'));
      await settle(t);
      final dice = find.text('New random identity');
      await t.ensureVisible(dice);
      await t.tap(dice);
      await settle(t);
      expect(find.byTooltip('Roll again'), findsOneWidget);
    },
  ),
  'name for a code': (
    [],
    (t, s) async {
      s.transport = QuietLine();
      await _push((s) => const ScanFriend())(t, s);
      // Below the code on a small phone.
      await t.scrollUntilVisible(
        find.text('Disco Otter'),
        80,
        scrollable: find.byType(Scrollable).last,
      );
      expect(find.text('Disco Otter'), findsOneWidget);
    },
  ),
  'opened a link': (
    [],
    (t, s) async {
      openInvite(
        t.element(find.byType(ChatsScreen)),
        'nudge://add#${QuietLine.invite.link.split('#').last}',
      );
      await settle(t);
      expect(find.text('Add friend'), findsOneWidget);
    },
  ),
  'opened a group': (
    [],
    (t, s) async {
      joinGroup(
        t.element(find.byType(ChatsScreen)),
        QuietLine.invite,
        'Trip to Goa',
      );
      await settle(t);
      expect(find.text('Join Trip to Goa?'), findsOneWidget);
    },
  ),
  'friend with another name': (
    [],
    (t, s) async {
      s.transport = QuietLine();
      final friend = s.addFriend(QuietLine.invite)!..name = 'Asha';
      await _push((s) => FriendPage(friend))(t, s);
      expect(find.text('They see you as Disco Otter'), findsOneWidget);
    },
  ),
  'blocked': (['BlockedPeople'], _push((s) => const BlockedPeople())),
  'identities': (['IdentitiesPage'], _push((s) => const IdentitiesPage())),
  // On a phone it opens from Advanced settings, with what that phone used.
  'battery': (
    ['BatteryPage'],
    _push(
      (s) => BatteryPage(
        share: () async {},
        load: () async => const BatterySummary(
          length: Duration(days: 6, hours: 3),
          open: Duration(hours: 2, minutes: 14),
          down: 4810000,
          up: 1270000,
          cpuMs: 412000,
          radioMs: 96000,
          uah: 38400,
          breaks: 17,
          sent: 2310,
          got: 2654,
          connections: 9,
          mailboxes: 9,
          days: [4100, 6900, 5200, 7400, 3900, 6100, 4800],
        ),
      ),
    ),
  ),
  'dialog': (
    [],
    (t, s) async {
      await t.longPress(find.textContaining('Asha').first);
      await settle(t);
    },
  ),
  'opening': (
    ['SplashScreen'],
    (t, s) async {
      _nav(t).push(MaterialPageRoute(builder: (_) => const SplashScreen()));
      // Until the name is there, before it goes on by itself.
      await settle(t, s.kit.id == 'bubble' ? 4000 : 1800);
    },
  ),
  'welcome': (
    ['WelcomeScreen'],
    (t, s) async {
      WelcomeScreen.pick = (_) => looksFor(dark: s.dark).indexOf(s.kit);
      await _push((s) => const WelcomeScreen())(t, s);
      await settle(t, 4600);
    },
  ),
  'name': (['YourProfileScreen'], _push((s) => const YourProfileScreen())),
  'hello': (
    [],
    (t, s) async {
      const middle = Offset(195, 300);
      _nav(t).push(openChats(name: 'Lini', face: 'orb-sunset', from: middle));
      await settle(t, 1320);
    },
  ),
  'chooser': ([], _push((s) => const LookChooser())),
  'fresh': (['FreshStartScreen'], _push((s) => const FreshStartScreen())),
};

/// Everybody knows this phone as Disco Otter.
class QuietLine extends ChatTransport {
  static final invite = inviteOf(
    Account.fromSeed(
      SodiumSumoInit.init() as SodiumSumo,
      Uint8List(32)..fillRange(0, 32, 99),
    ).id,
  );
  @override
  void start() {}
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
  Future<Invite?> freshInvite({bool toShow = false, SeenAs? as}) async =>
      invite;
  @override
  SeenAs? seenAs(String chat) =>
      (localId: 'saved-mix-10014~9', name: 'Disco Otter', face: 'mix-10014~9');
}

/// Five people, and one of everything they can write.
Chat _group(Store s) {
  final na = SodiumSumoInit.init() as SodiumSumo;
  final ids = [
    for (var i = 1; i < 6; i++)
      Account.fromSeed(na, Uint8List(32)..fillRange(0, 32, i * 11)).id,
  ];
  final names = ['Lini', 'Asha', 'Ravishankar Balasubramanian', 'Meera', 'Dev'];
  final faces = ['orb-sunset', 'orb-mint', 'orb-blue', null, null];
  final c = Chat(
    'demo-group',
    'Trip to Goa',
    'orb-blue',
    group: Group(
      me: ids[0],
      name: 'Trip to Goa',
      members: {
        for (final (i, id) in ids.indexed)
          id: Member(
            id,
            name: names[i],
            face: faces[i],
            at: i,
            role: i == 0 ? Role.owner : Role.member,
          ),
      },
    ),
  );
  Message say(int who, String text, {MsgKind kind = MsgKind.text}) =>
      Message(kind, text, mine: who == 0, sent: true)
        ..from = who == 0 ? null : ids[who];
  final asked = say(1, 'Who is in for Goa? I found a lovely place by the sea')
    ..reactions = {ids[2]: '❤️', ids[3]: '👍'}
    ..myReaction = '❤️';
  c.messages.addAll([
    say(0, 'Dev joined', kind: MsgKind.event),
    asked,
    say(2, 'Me!'),
    say(2, 'When do we leave?'),
    Message(MsgKind.text, 'Friday', mine: true, reply: asked.id, sent: true),
    say(3, '', kind: MsgKind.nudge),
    say(4, 'mochi_4', kind: MsgKind.sticker),
    say(0, 'You own this group now', kind: MsgKind.event),
  ]);
  s.addSample(c);
  return c;
}

/// Screens that look the same in every look, and why.
const oneLook = {
  'SplashPage': 'part of the splash',
  'BubblePage': 'a painter, not a screen',
  'CropPage': 'a photo on black',
  'VideoPage': 'a video on black',
  'BrowserPage': 'a website; only its bar follows the look, by its colours',
  'AddedPage': 'a page inside the sticker tray',
  'EmojiPage': 'a page inside the sticker tray',
};

/// Four friends, with everything a chat can hold.
Future<Store> lookStore(LookKit kit, {Look? colour}) async {
  final s = await startStore(
    Account.fromSeed(SodiumSumoInit.init() as SodiumSumo, Uint8List(32)),
    samples: true,
  );
  DateTime at(int h, int m) {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day, h, m);
  }

  Message m(MsgKind kind, String body, int min, {bool mine = false}) =>
      Message(kind, body, mine: mine, at: at(0, min));
  final wave = [for (var i = 0; i < 26; i++) 3 + (i * 7) % 12];
  final asha = s.chatById('demo-meera')!
    ..name = 'Asha'
    ..face = 'orb-mint'
    ..unread = 1
    ..pinned = true;
  final heart = m(MsgKind.text, 'Same. Call you at 9?', 4)
    ..theirReaction = '❤️';
  asha.messages
    ..clear()
    ..addAll([
      m(MsgKind.text, 'Reached home?', 1),
      m(MsgKind.text, 'Just now. Missed you already', 2, mine: true),
      m(MsgKind.nudge, '', 3, mine: true),
      heart,
      m(
        MsgKind.voice,
        Voice(const Duration(seconds: 18), wave, 1).toString(),
        5,
        mine: true,
      ),
      m(MsgKind.text, 'Yes please', 6, mine: true),
      m(MsgKind.text, 'Reached home?', 7),
    ]);
  s.chatById('demo-arjun')!
    ..name = 'Meera'
    ..face = 'orb-sunset~4'
    ..unread = 12
    ..messages.clear()
    ..messages.add(m(MsgKind.text, 'Big hug', 5));
  s.chatById('demo-divya')!
    ..name = 'Kabir'
    ..face = 'pals_1'
    ..unread = 1
    ..messages.clear()
    ..messages.add(m(MsgKind.text, 'Six off the last ball!!', 6));
  s.addSample(
    Chat(
      'demo-ravi',
      'Ravishankar Balasubramanian',
      'orb-blue',
      messages: [m(MsgKind.text, 'See you', 1, mine: true)],
    ),
  );
  s.saveProfile(
    (p) => p
      ..name = 'Lini'
      ..face = 'orb-sunset'
      ..sounds = false
      ..wear(kit)
      ..look = looks.indexOf(colour ?? dusk),
  );
  return s;
}

/// The lettering of the app. Tests draw boxes for text without it.
Future<void> loadLettering() async {
  final all = jsonDecode(await rootBundle.loadString('FontManifest.json'));
  for (final f in all as List) {
    final loader = FontLoader(f['family']);
    for (final a in f['fonts']) {
      loader.addFont(rootBundle.load(a['asset']));
    }
    await loader.load();
  }
}

Widget lookApp(Store s, {GlobalKey? key, double text = 1}) => StoreScope(
  store: s,
  child: RepaintBoundary(
    key: key,
    child: Builder(
      builder: (context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        themeAnimationDuration: Duration.zero,
        theme: buildTheme(StoreScope.of(context).skin),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: const Home(),
      ),
    ),
  ),
);

/// A phone of 390 by 844 with a status bar and a gesture bar.
void phone(
  WidgetTester t, {
  Size size = const Size(390, 844),
  double ratio = 2,
}) {
  // Links that open the app come from the phone.
  t.binding.defaultBinaryMessenger.setMockStreamHandler(
    const EventChannel('com.llfbandit.app_links/events'),
    MockStreamHandler.inline(onListen: (_, _) {}),
  );
  t.view.physicalSize = size * ratio;
  t.view.devicePixelRatio = ratio;
  t.view.padding = FakeViewPadding(top: 44 * ratio, bottom: 20 * ratio);
  t.view.viewPadding = FakeViewPadding(top: 44 * ratio, bottom: 20 * ratio);
  addTearDown(t.view.reset);
}
