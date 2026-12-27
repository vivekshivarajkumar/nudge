import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/core/updates.dart';
import 'package:nudge/stickers/added.dart';
import 'package:nudge/stickers/catalog.dart';
import 'package:nudge/stickers/pack_editor.dart';
import 'package:nudge/stickers/pack_tab.dart';
import 'package:nudge/stickers/packs_screen.dart';
import 'package:nudge/stickers/sticker_data.dart';
import 'package:nudge/stickers/sticker_shop.dart';
import 'package:nudge/stickers/sticker_tray.dart';
import 'package:nudge/stickers/sticker_view.dart';
import 'package:nudge/stickers/tray_history.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium_sumo.dart';

final account = Account.fromSeed(
  SodiumSumoInit.init() as SodiumSumo,
  Uint8List(32)..fillRange(0, 32, 7),
);

class _Files extends Files {
  _Files() : super(Directory.systemTemp, account);
  @override
  Future<Uint8List?> read(String id, int parts) async =>
      File('../sticker-packs/tamil/tamil_1.webp').readAsBytesSync();
  @override
  Future<void> remove(String id) async {}
}

Future<Store> open({bool fresh = true}) async {
  if (fresh) SharedPreferences.setMockInitialValues({});
  return Store(await SharedPreferences.getInstance(), account)
    ..profile.sounds = false
    ..sounds.enabled = false
    ..files = _Files();
}

Future<void> show(WidgetTester t, Store s, Widget page) async {
  t.view.physicalSize = const Size(1080, 2400);
  t.view.devicePixelRatio = 2.625;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    StoreScope(
      store: s,
      child: MaterialApp(theme: buildTheme(s.skin), home: page),
    ),
  );
  await t.pump(const Duration(milliseconds: 400));
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 120));
  }
}

void main() {
  final tile = find.descendant(
    of: find.byType(PackEditor),
    matching: find.byType(TraySticker),
  );

  testWidgets('rename, drag to the front and delete from the Stickers tab', (
    t,
  ) async {
    final s = await open();
    final all = [for (var i = 0; i < 5; i++) '${newId()}|1'];
    s.myStickers.add(AddedPack('Pets', [...all], localId: 'pets'));
    s.trayHistory.remember(RecentKind.sticker, all[1]);
    await show(t, s, const Scaffold(body: PacksScreen()));
    await t.tap(find.text('Pets'));
    await settle(t);
    expect(tile, findsNWidgets(5));
    expect(t.getSize(find.byType(PackEditor)).height, greaterThan(700));

    await t.tap(find.byTooltip('Rename pack'));
    await settle(t);
    await t.enterText(find.byType(TextFormField), 'My cats');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await settle(t);
    expect(s.myStickers.single.name, 'My cats');

    // Hold the third one and drop it on the first: it is the new cover.
    final g = await t.startGesture(t.getCenter(tile.at(2)));
    await t.pump(const Duration(milliseconds: 700));
    await g.moveTo(t.getCenter(tile.at(1)));
    await t.pump();
    await g.moveTo(t.getCenter(tile.at(0)));
    await t.pump();
    await g.up();
    await settle(t);
    expect(s.myStickers.single.stickers, [
      all[2],
      all[0],
      all[1],
      all[3],
      all[4],
    ]);

    await t.tap(tile.at(1));
    await t.tap(tile.at(2));
    await t.pump();
    expect(find.text('2 selected'), findsOneWidget);
    await t.tap(find.text('Delete 2'));
    await settle(t);
    await t.tap(find.text('Delete'));
    await settle(t);
    expect(tile, findsNWidgets(3));
    expect(s.trayHistory.items, isEmpty);
    await t.tapAt(const Offset(200, 10));
    await settle(t);
    expect(find.text('3 stickers'), findsOneWidget);

    final copy = await open(fresh: false);
    expect(copy.myStickers.single.stickers, [all[2], all[3], all[4]]);
    expect(copy.myStickers.single.name, 'My cats');
    expect(t.takeException(), isNull);
  });

  testWidgets('built-in stickers can be deleted, and brought back', (t) async {
    final s = await open();
    final pack = friendsPack, first = pack.stickers.first.id;
    s.trayHistory.remember(RecentKind.sticker, first);
    s.removeClassics(pack, [first]);
    s.renameClassic(pack, 'Blobs');
    final copy = await open(fresh: false);
    for (final x in [s, copy]) {
      final tab = PackTab.find(x, first)!;
      expect(tab.bodies, isNot(contains(first)));
      expect((tab.count, tab.name), (pack.stickers.length - 1, 'Blobs'));
      expect(x.trayHistory.items, isEmpty);
    }

    await show(
      t,
      copy,
      Scaffold(
        body: StickerTray(
          onPick: (_) {},
          onAdded: (_) {},
          onLink: (_) {},
          onEmoji: (_) {},
          onErase: () {},
        ),
      ),
    );
    final gone = find.byWidgetPredicate(
      (w) => w is StickerView && w.id == first,
    );
    expect(gone, findsNothing);
    await t.tap(find.byTooltip('Edit Blobs'));
    await settle(t);
    await t.tap(find.text('Bring back 1 deleted'));
    await settle(t);
    expect(gone, findsWidgets);

    copy.removeClassics(pack, [for (final p in pack.stickers) p.id]);
    await settle(t);
    expect(PackTab.find(copy, first), isNull);
    expect(PackTab.ordered(copy).any((p) => p.id == first), isFalse);
    expect(t.takeException(), isNull);
  });

  Widget tray() => Scaffold(
    body: StickerTray(
      onPick: (_) {},
      onAdded: (_) {},
      onLink: (_) {},
      onEmoji: (_) {},
      onErase: () {},
    ),
  );
  // One tap on the bin and one to confirm, wherever a pack is shown.
  for (final (where, page) in [
    ('the Stickers tab', () => const PacksScreen() as Widget),
    ('the tray', tray),
    ('its own page', () => const PacksScreen() as Widget),
  ]) {
    testWidgets('a whole pack can be deleted from $where', (t) async {
      final s = await open();
      s.myStickers.add(
        AddedPack('Pets', ['${newId()}|1', '${newId()}|1'], localId: 'pets'),
      );
      s.packOrder = [s.myStickers.single.key];
      s.favorites.add(s.myStickers.single.key);
      final id = friendsPack.stickers.first.id;
      s.renameClassic(friendsPack, 'Blobs');
      await show(t, s, page());
      for (final name in ['Pets', 'Blobs']) {
        if (where == 'its own page') {
          await t.tap(find.text(name));
          await settle(t);
        }
        final bin = find.byTooltip('Delete $name').last;
        await t.tap(bin);
        await settle(t);
        expect(find.text('Delete $name?'), findsOneWidget);
        await t.tap(find.text('Cancel'));
        await settle(t);
        expect(find.byTooltip('Delete $name'), findsWidgets);
        await t.tap(bin);
        await settle(t);
        await t.tap(find.text('Delete'));
        await settle(t);
        expect(find.byTooltip('Delete $name'), findsNothing);
        expect(find.byType(PackEditor), findsNothing);
      }
      final copy = await open(fresh: false);
      for (final x in [s, copy]) {
        expect(x.myStickers, isEmpty);
        expect(x.favorites, isEmpty);
        expect(PackTab.find(x, id), isNull);
      }
      expect(t.takeException(), isNull);
    });
  }

  final inTray = find.byWidgetPredicate(
    (w) => w is Semantics && w.properties.label == 'Pets',
  );
  Future<Store> withPets() async {
    final s = await open();
    s.myStickers.add(
      AddedPack('Pets', ['${newId()}|1', '${newId()}|1'], localId: 'pets'),
    );
    return s..arrangePacks(['local:pets'], {});
  }

  testWidgets('only pinned packs are in the chat tray', (t) async {
    final s = await withPets();
    await show(t, s, tray());
    expect(inTray, findsOneWidget);

    await show(t, s, const Scaffold(body: PacksScreen()));
    await t.tap(find.byTooltip('Unpin Pets'));
    await settle(t);
    expect(s.unpinned, {'local:pets'});
    await show(t, s, tray());
    expect(inTray, findsNothing);
    // It stays that way, and the order of the others is kept.
    final copy = await open(fresh: false);
    expect(copy.unpinned, {'local:pets'});
    copy.pinPack('local:pets', true);
    await show(t, copy, tray());
    expect(inTray, findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('dragging across the line pins and unpins', (t) async {
    final s = await withPets();
    final all = PackTab.ordered(s).map((p) => p.id).toList();
    for (final id in all.skip(2)) {
      s.unpinned.add(id);
    }
    await show(t, s, const Scaffold(body: PacksScreen()));
    Future<void> drag(String name, String to, double by) async {
      final handle = find.descendant(
        of: find.ancestor(of: find.text(name), matching: find.byType(ListTile)),
        matching: find.byIcon(Icons.drag_handle_rounded),
      );
      final g = await t.startGesture(t.getCenter(handle));
      await t.pump(const Duration(milliseconds: 100));
      final end = Offset(
        t.getCenter(handle).dx,
        t.getCenter(find.text(to)).dy + by,
      );
      for (var i = 1; i <= 10; i++) {
        await g.moveTo(Offset.lerp(t.getCenter(handle), end, i / 10)!);
        await t.pump(const Duration(milliseconds: 60));
      }
      await t.pump(const Duration(milliseconds: 300));
      await g.up();
      await settle(t);
    }

    await drag('Pets', 'Not pinned', 60);
    expect(s.unpinned, contains('local:pets'));
    await drag('Pets', 'Pinned', 60);
    expect(s.unpinned, isNot(contains('local:pets')));
    expect(PackTab.ordered(s).first.id, 'local:pets');
    expect(PackTab.ordered(s).map((p) => p.id).toSet(), all.toSet());
    expect(t.takeException(), isNull);
  });

  testWidgets('a hidden pack needs the pattern, but not in the tray', (
    t,
  ) async {
    const dots = [0, 3, 6, 7]; // straight down first
    final s = await withPets();
    s.trayHistory.remember(
      RecentKind.sticker,
      s.myStickers.single.stickers.first,
    );
    Future<void> draw(List<int> dots) async {
      final pad = t.getRect(find.bySemanticsLabel('Pattern lock, nine dots'));
      Offset at(int i) =>
          pad.topLeft + Offset((i % 3 + .5) * 92, (i ~/ 3 + .5) * 92);
      final g = await t.startGesture(at(dots.first));
      for (final d in dots.skip(1)) {
        await g.moveTo(at(d));
        await t.pump();
      }
      await g.up();
      await settle(t);
    }

    Future<void> tapHidden(String label) async {
      await t.scrollUntilVisible(
        find.text(label),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await t.pump();
      await t.ensureVisible(find.text(label));
      await t.pump();
      await t.tap(find.text(label));
      await settle(t);
    }

    // The first time it asks for a pattern, and hides nothing without one.
    await show(t, s, const Scaffold(body: PacksScreen()));
    await t.tap(find.text('Pets'));
    await settle(t);
    await t.tap(find.text('Hide pack'));
    await settle(t);
    expect(s.hiddenPacks, isEmpty);
    await draw(dots);
    await draw(dots);
    expect(s.hiddenPacks, {'local:pets'});
    expect(s.hiddenOpen, isFalse, reason: 'hidden chats stay closed');
    expect(find.text('Pets'), findsNothing);
    await t.pump(const Duration(seconds: 5));

    // Still pinned, so it is in the tray like any other.
    await show(t, s, tray());
    expect(inTray, findsOneWidget);

    await show(t, s, const Scaffold(body: PacksScreen()));
    await tapHidden('Hidden packs');
    expect(find.text('Pets'), findsNothing);
    await draw([6, 7, 8, 5]);
    expect(find.text('Wrong pattern, try again'), findsOneWidget);
    expect(s.packsOpen, isFalse);
    await draw(dots);
    expect(s.packsOpen, isTrue);
    expect(s.hiddenOpen, isFalse);
    await t.scrollUntilVisible(
      find.text('Pets'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byTooltip('Stop hiding Pets'), findsOneWidget);

    // Unpinned as well, it is nowhere in a chat, not even in Recents.
    expect(s.tuckedAway, isEmpty);
    s.pinPack('local:pets', false);
    expect(s.tuckedAway, s.myStickers.single.stickers.toSet());
    await tapHidden('Close hidden packs');
    expect(find.text('Pets'), findsNothing);
    expect(t.takeException(), isNull);

    // Closed again after a restart. Resetting the pattern is no way in.
    final copy = await open(fresh: false);
    expect(copy.packsOpen, isFalse);
    expect(copy.hiddenPacks, {'local:pets'});
    copy.resetHidden();
    expect(copy.myStickers, isEmpty);
    expect(copy.hiddenPacks, isEmpty);
  });

  testWidgets('the shop does not tell that a hidden pack is yours', (t) async {
    final s = await open();
    final hash = 'a' * 64;
    s.classics =
        ClassicCache(
            Directory.systemTemp,
            StickerCatalog(Updates(account, Uri.parse('https://x.test/'), '')),
            () {},
          )
          ..entries = [
            CatalogPack.of({
              'id': 'spicy',
              'name': 'Spicy',
              'hash': hash,
              'size': 1000,
              'count': 1,
              'cover': 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
              'tags': <String>[],
            }),
          ];
    s.myStickers.add(
      AddedPack('Spicy', ['${newId()}|1'], catalogId: 'spicy', hash: hash),
    );
    await show(t, s, const StickerShop());
    s.updates = Updates(account, Uri.parse('https://x.test/'), '');
    s.openPacks(true);
    s.openPacks(false);
    await t.pump();
    expect(find.text('Added'), findsOneWidget);
    s.hidePack('server:spicy', true);
    await t.pump();
    expect(find.text('Added'), findsNothing);
    s.openPacks(true);
    await t.pump();
    expect(find.text('Added'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
