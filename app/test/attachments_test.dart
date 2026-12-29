import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/chats/attachments.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/phone.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/links/link_text.dart';

import 'group_screens_test.dart' show made, Yes;
import 'store_kit.dart';

void main() {
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
  );
  const channel = MethodChannel('nudge/android');
  final protection = <bool>[];
  late Store store;
  late Chat chat;
  bool secure = true;

  Future<void> start(WidgetTester t, {bool video = false}) async {
    final me = made(7);
    store = await startStore(me, line: (_) => Yes());
    store.files = Files(Directory('/memory/preview'), me);
    chat = store.addFriend(inviteOf(made(21).id))!..name = 'Minty Bubble';
    protection.clear();
    secure = true;
    Phone.android = true;
    final messenger = t.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'protectMedia') {
        protection.add(call.arguments as bool);
        return secure;
      }
      if (video && call.method == 'videoInfo') return [320, 240, 3000, png];
      if (video && call.method == 'startVideo') {
        expect(protection.last, isTrue);
        expect((call.arguments as Map)['limited'], isTrue);
        return 7;
      }
      if (video && call.method == 'videoControl') {
        return [300, true, true, false];
      }
      return null;
    });
    addTearDown(() {
      Phone.android = false;
      messenger.setMockMethodCallHandler(channel, null);
    });
  }

  Future<void> show(WidgetTester t, Widget page) async {
    await t.pumpWidget(
      StoreScope(
        store: store,
        child: MaterialApp(
          theme: buildTheme(store.skin),
          home: Scaffold(body: page),
        ),
      ),
    );
  }

  Future<void> load(WidgetTester t) async {
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 50));
      if (i > 3 && find.byType(CircularProgressIndicator).evaluate().isEmpty) {
        break;
      }
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
    }
    expect(
      find.byType(CircularProgressIndicator),
      findsNothing,
      reason: 'Protection requests $protection',
    );
    await t.pumpAndSettle();
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 20));
  }

  testWidgets('media URLs keep the full link and label the filename locally', (
    t,
  ) async {
    const url = 'https://example.org/photos/pic%20one.JPG?key=123';
    await t.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LinkText(url, style: TextStyle())),
      ),
    );
    expect(find.text('pic one.JPG'), findsOneWidget);
    expect(find.text(url, findRichText: true), findsOneWidget);
  });

  test('ordinary files have no view field and invalid limits fail closed', () {
    final fields =
        jsonDecode(DocumentRef.of('img.png', png).toString()) as List;
    expect(fields, hasLength(3));
    for (final invalid in [
      [0],
      [-1],
      [4],
      [1.0],
      ['1'],
      [null],
      [1, 2],
    ]) {
      expect(DocumentRef.parse(jsonEncode([...fields, ...invalid])), isNull);
    }
  });

  testWidgets('photo preview shows dimensions and an explicit replay choice', (
    t,
  ) async {
    await start(t);
    await show(t, AttachmentViewer(chat, picked: png, name: 'cake.png'));
    await load(t);
    expect(find.text('cake.png'), findsOneWidget);
    expect(find.textContaining('1 × 1'), findsOneWidget);
    expect(find.byType(RawImage), findsOneWidget);
    expect(
      t.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Regular')).selected,
      isTrue,
    );
    await t.tap(find.text('View twice'));
    await t.pump();
    expect(find.textContaining('photo twice'), findsOneWidget);
    await close(t);
  });

  for (final video in [false, true]) {
    testWidgets(
      '${video ? "Video" : "File"} preview offers limits only for media',
      (t) async {
        await start(t, video: video);
        await show(
          t,
          AttachmentViewer(
            chat,
            picked: Uint8List(35),
            name: video ? 'clip.mp4' : 'notes.pdf',
          ),
        );
        await load(t);
        expect(find.textContaining('35 B'), findsOneWidget);
        expect(
          find.byType(ChoiceChip),
          video ? findsNWidgets(4) : findsNothing,
        );
        if (video) {
          expect(find.textContaining('320 × 240 · 0:03'), findsOneWidget);
          expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
        }
        await close(t);
      },
    );
  }

  testWidgets(
    'three-view video protects every opening with no seek or export',
    (t) async {
      await start(t, video: true);
      final bytes = Uint8List(35);
      final m = Message(
        MsgKind.document,
        DocumentRef.of('clip.mp4', bytes, views: 3).toString(),
        mine: false,
        id: '0123456789abcdef0123456789abcdee',
      );
      chat.messages.add(m);
      await store.files!.save(m.id, bytes);
      await show(
        t,
        ListenableBuilder(
          listenable: store,
          builder: (_, _) => AttachmentTile(chat, m),
        ),
      );
      for (final label in ['3 views', '2 views left', '1 view left']) {
        await t.tap(find.text(label));
        await load(t);
        expect(find.byType(Texture), findsOneWidget);
        expect(find.byType(Slider), findsNothing);
        expect(find.text('Save file'), findsNothing);
        await t.pageBack();
        await t.pumpAndSettle();
      }
      expect(find.text('Opened'), findsOneWidget);
      expect(protection, [true, false, true, false, true, false]);
      await close(t);
    },
  );

  testWidgets(
    'no limited thumbnail, export or view until protection succeeds',
    (t) async {
      await start(t);
      final m = Message(
        MsgKind.document,
        DocumentRef.of('private.png', png, views: 1).toString(),
        mine: false,
        id: '0123456789abcdef0123456789abcdef',
      );
      chat.messages.add(m);
      await store.files!.save(m.id, png);
      await show(
        t,
        ListenableBuilder(
          listenable: store,
          builder: (_, _) => AttachmentTile(chat, m),
        ),
      );
      expect(find.text('private.png'), findsNothing);
      expect(find.byType(RawImage), findsNothing);
      secure = false;
      await t.tap(find.text('View once'));
      await load(t);
      expect(find.text('File incomplete or unavailable'), findsOneWidget);
      expect(m.opened, 0);
      await t.pageBack();
      await t.pumpAndSettle();
      secure = true;
      await t.tap(find.text('View once'));
      await load(t);
      expect(m.opened, 1);
      expect(find.byType(RawImage), findsOneWidget);
      expect(find.text('Save file'), findsNothing);
      expect(find.text('private.png'), findsNothing);
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await t.pumpAndSettle();
      t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(find.byType(RawImage), findsNothing);
      expect(find.text('Opened'), findsOneWidget);
      expect(protection, [true, true, false]);
      await close(t);
      final restored = await startStore(
        made(7),
        fresh: false,
        line: (_) => Yes(),
      );
      expect(restored.chatById(chat.id)!.message(m.id)!.exhausted, isTrue);
      await close(t);
    },
  );
}
