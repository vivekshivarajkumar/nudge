import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/stickers/added.dart';
import 'package:nudge/stickers/pack_editor.dart';
import 'package:nudge/stickers/pack_tab.dart';
import 'package:nudge/stickers/packs_screen.dart';
import 'package:nudge/stickers/sticker_data.dart';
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
    await show(t, s, const PacksScreen());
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
}
