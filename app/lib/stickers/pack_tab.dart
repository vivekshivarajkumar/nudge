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

  /// What can be sent, in order. The first one is the pack's picture.
  final List<String> bodies;
  PackTab.added(AddedPack p)
    : added = p,
      classic = null,
      id = p.key,
      bodies = p.stickers,
      name = p.name;
  PackTab.classic(Store store, StickerPack p)
    : classic = p,
      added = null,
      id = p.stickers.first.id,
      bodies = [for (final s in store.stickersIn(p)) s.id],
      name = store.classicEdits[p.stickers.first.id]?.name ?? p.name;
  Widget cover(double size) => isSticker(bodies.first)
      ? StickerView(bodies.first, size: size, caption: false)
      : AddedSticker(bodies.first, size: size);

  int get count => bodies.length;
  String get size => count == 1 ? '1 sticker' : '$count stickers';

  /// As it is now, or null once nothing is left of it.
  static PackTab? find(Store store, String id) => [
    for (final p in store.myStickers)
      if (p.key == id && p.stickers.isNotEmpty) PackTab.added(p),
    for (final p in store.availablePacks)
      if (p.stickers.first.id == id) PackTab.classic(store, p),
  ].where((p) => p.bodies.isNotEmpty).firstOrNull;

  Future<void> remove(Store store, Set<String> some) async => classic == null
      ? await store.removeStickers(added!, some)
      : store.removeClassics(classic!, some);
  void rename(Store store, String name) => classic == null
      ? store.renameStickers(added!, name)
      : store.renameClassic(classic!, name);
  void arrange(Store store, List<String> order) => classic == null
      ? store.arrangeStickers(added!, order)
      : store.arrangeClassics(classic!, order);

  /// [only] picks some of them, such as the pinned ones for the tray.
  static List<PackTab> ordered(
    Store store, {
    Map<String, int>? scores,
    bool Function(String id)? only,
  }) {
    final tabs = [
      for (final pack in store.myStickers)
        if (!pack.loose && pack.stickers.isNotEmpty) PackTab.added(pack),
      for (final pack in store.availablePacks)
        if (store.stickersIn(pack).isNotEmpty) PackTab.classic(store, pack),
    ];
    final byId = {
      for (final p in tabs)
        if (only == null || only(p.id)) p.id: p,
    };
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
    place(store, list, list.removeAt(from), to);
  }

  /// Puts [moved] into [list], which does not have it yet. Favorites stay
  /// first, so between them it becomes one.
  static void place(Store store, List<PackTab> list, PackTab moved, int to) {
    store.trayHistory.placed.add(moved.id);
    final stars = {...store.favorites};
    final boundary = list.where((p) => stars.contains(p.id)).length;
    if (to < boundary) stars.add(moved.id);
    if (to > boundary) stars.remove(moved.id);
    store.arrangePacks([
      for (final p in [...list]..insert(to, moved)) p.id,
    ], stars);
  }
}
