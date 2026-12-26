import 'package:flutter/widgets.dart';

import '../core/store.dart';
import 'added.dart';
import 'sticker_data.dart';
import 'sticker_view.dart';

/// The same pack library and ordering drive both the tab and the chat tray.
class PackTab {
  final String id, name;
  final AddedPack? added;
  final StickerPack? classic;
  PackTab.added(AddedPack p)
    : added = p,
      classic = null,
      id = p.key,
      name = p.name;
  PackTab.classic(StickerPack p)
    : classic = p,
      added = null,
      id = p.stickers.first.id,
      name = p.name;
  Widget get icon => added != null
      ? AddedSticker(added!.stickers.first, size: 36)
      : StickerView(id, size: 36, caption: false);

  int get count => added?.stickers.length ?? classic!.stickers.length;
  static List<PackTab> ordered(Store store, {Map<String, int>? scores}) {
    final tabs = [
      for (final pack in store.myStickers)
        if (!pack.loose && pack.stickers.isNotEmpty) PackTab.added(pack),
      for (final pack in store.availablePacks) PackTab.classic(pack),
    ];
    final byId = {for (final p in tabs) p.id: p};
    final ids = {
      ...store.packOrder.where(byId.containsKey),
      ...byId.keys,
    }.toList();
    return [
      for (final id in store.trayHistory.ranked(
        ids,
        store.favorites,
        scores ?? store.trayHistory.scores(),
      ))
        byId[id]!,
    ];
  }

  static void move(Store store, List<PackTab> tabs, int from, int to) {
    if (from == to) return;
    final list = [...tabs];
    final moved = list.removeAt(from);
    store.trayHistory.placed.add(moved.id);
    final stars = {...store.favorites};
    final boundary = list.where((p) => stars.contains(p.id)).length;
    if (to < boundary) stars.add(moved.id);
    if (to > boundary) stars.remove(moved.id);
    list.insert(to, moved);
    store.arrangePacks([for (final p in list) p.id], stars);
  }
}
