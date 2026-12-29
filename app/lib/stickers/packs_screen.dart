import 'package:flutter/material.dart';

import '../chats/pattern_lock.dart' show askWho;
import '../core/store.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/nudge_orb.dart';
import 'added.dart';
import 'pack_editor.dart';
import 'pack_tab.dart';
import 'sticker_shop.dart';

/// Only packs already on this phone. Loose stickers live in the chat tray.
class PacksScreen extends StatefulWidget {
  const PacksScreen({super.key});
  @override
  State<PacksScreen> createState() => _PacksScreenState();
}

class _PacksScreenState extends State<PacksScreen> {
  /// The rows as they were when one was picked up, by whether they are hidden.
  Map<bool, List<PackTab?>>? _dragging;

  /// In the order they were picked. The first one gives the place and cover.
  final _picked = <String>{};

  Future<void> _add() async {
    final fromFile = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.storefront_rounded),
              title: const Text('Browse sticker packs'),
              onTap: () => Navigator.pop(sheet, false),
            ),
            ListTile(
              leading: const Icon(Icons.folder_open_rounded),
              title: const Text('Import from this device'),
              subtitle: const Text('Choose a sticker pack or pictures'),
              onTap: () => Navigator.pop(sheet, true),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
    if (!mounted || fromFile == null) return;
    if (fromFile) {
      await pickStickers(context);
    } else {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const StickerShop()),
      );
    }
  }

  Future<void> _showHidden(Store store) async {
    if (store.packsOpen) return store.openPacks(false);
    // In hidden mode you have shown who you are already.
    if (store.hiddenOpen || await askWho(context)) store.openPacks(true);
  }

  /// [rows] has null where the unpinned ones begin.
  void _move(Store store, List<PackTab?> rows, int from, int to) {
    if (from == to || rows[from] == null) return;
    final list = [...rows];
    final moved = list.removeAt(from)!;
    final line = list.indexOf(null);
    final pinned = to <= line;
    store.pinPack(moved.id, pinned);
    final part = pinned ? list.sublist(0, line) : list.sublist(line + 1);
    PackTab.place(
      store,
      part.nonNulls.toList(),
      moved,
      pinned ? to : to - line - 1,
    );
  }

  /// Hold a pack to pick it, then pick the ones to merge with it. Hidden packs
  /// go only with each other, so none comes into view.
  void _pick(Store store, PackTab p) {
    final hidden = store.hiddenPacks.contains(p.id);
    if (_picked.any((id) => store.hiddenPacks.contains(id) != hidden)) {
      return toast(context, 'Hidden packs merge only with each other');
    }
    // A notice would cover the pill.
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    setState(() => _picked.remove(p.id) || _picked.add(p.id));
  }

  Widget _mergePill(Store store, Skin skin) {
    final packs = [for (final id in _picked) ?PackTab.find(store, id)];
    final ready = packs.length > 1;
    return Material(
      color: skin.strong,
      elevation: 6,
      shape: skin.pill(48),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: InkWell(
              onTap: !ready
                  ? null
                  : () async {
                      if (await mergePacks(context, packs) && mounted) {
                        setState(_picked.clear);
                      }
                    },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 10, 14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (ready) ...[
                      Icon(Icons.merge_rounded, color: skin.onStrong, size: 20),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        ready
                            ? 'Merge ${packs.length} packs'
                            : 'Pick another to merge',
                        style: TextStyle(
                          color: skin.onStrong,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Stop selecting',
            onPressed: () => setState(_picked.clear),
            icon: Icon(Icons.close_rounded, color: skin.onStrong, size: 20),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _row(Store store, PackTab p, int index) {
    final hidden = store.hiddenPacks.contains(p.id);
    final skin = context.skin;
    final pinned = !store.unpinned.contains(p.id);
    final picked = _picked.contains(p.id);
    return Card(
      key: ValueKey(p.id),
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: skin.card,
      shape: picked
          ? RoundedRectangleBorder(
              borderRadius: skin.round(12),
              side: BorderSide(color: skin.accent, width: 2),
            )
          : skin.kit.edge(skin, 12, raised: false),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: () =>
            _picked.isEmpty ? editPack(context, p.id) : _pick(store, p),
        onLongPress: () => _pick(store, p),
        selected: picked,
        contentPadding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
        horizontalTitleGap: 12,
        leading: SizedBox.square(dimension: 56, child: p.cover(56)),
        title: Text(
          p.name,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: skin.rowTitle,
        ),
        subtitle: Row(
          children: [
            if (store.favorites.contains(p.id))
              const Icon(Icons.star_rounded, color: Brand.marigold, size: 17),
            Flexible(child: Text(p.size, style: skin.rowNote)),
          ],
        ),
        trailing: _picked.isNotEmpty
            ? Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Icon(
                  picked ? Icons.check_circle_rounded : Icons.circle_outlined,
                  color: picked ? skin.accent : skin.muted,
                ),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: '${pinned ? "Unpin" : "Pin"} ${p.name}',
                    onPressed: () => store.pinPack(p.id, !pinned),
                    icon: Icon(
                      pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                      size: 21,
                      color: pinned ? skin.accent : skin.muted,
                    ),
                  ),
                  // Delete is inside the pack.
                  IconButton(
                    tooltip: '${hidden ? "Stop hiding" : "Hide"} ${p.name}',
                    onPressed: () => hidden
                        ? store.hidePack(p.id, false)
                        : hidePack(context, p),
                    icon: Icon(
                      hidden
                          ? Icons.visibility_rounded
                          : Icons.visibility_off_outlined,
                      size: 21,
                      color: skin.muted,
                    ),
                  ),
                  ReorderableDragStartListener(
                    index: index,
                    child: Semantics(
                      label: 'Reorder ${p.name}',
                      child: SizedBox.square(
                        dimension: 44,
                        child: Icon(
                          Icons.drag_handle_rounded,
                          color: skin.muted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  /// Pinned above the line, the rest below. The hidden ones work the same.
  List<PackTab?> _rows(Store store, {required bool hidden}) {
    List<PackTab> shown({required bool pinned}) => PackTab.ordered(
      store,
      only: (id) =>
          store.hiddenPacks.contains(id) == hidden &&
          store.unpinned.contains(id) != pinned,
    );
    return [...shown(pinned: true), null, ...shown(pinned: false)];
  }

  /// Rows that can be dragged, also across the line, which pins or unpins.
  Widget _list(Store store, {required bool hidden}) {
    final now = _dragging?[hidden] ?? _rows(store, hidden: hidden);
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      sliver: SliverReorderableList(
        itemCount: now.length,
        onReorderStart: (_) => _dragging = {hidden: now},
        onReorderEnd: (_) => setState(() => _dragging = null),
        onReorderItem: (from, to) => _move(store, now, from, to),
        itemBuilder: (context, i) {
          final p = now[i];
          if (p != null) return _row(store, p, i);
          return SizedBox(
            key: const ValueKey('not pinned'),
            height: 28,
            child: i == now.length - 1
                ? null
                : Divider(
                    indent: 8,
                    endIndent: 8,
                    color: context.skin.ink.withValues(alpha: .1),
                  ),
          );
        },
      ),
    );
  }

  Widget _hiddenPart(Store store) {
    final skin = context.skin;
    final count = PackTab.ordered(
      store,
      only: store.hiddenPacks.contains,
    ).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        // Always here. The number is all it tells before you unlock it.
        Center(
          child: TextButton.icon(
            onPressed: () => _showHidden(store),
            style: TextButton.styleFrom(foregroundColor: skin.muted),
            icon: Icon(
              store.packsOpen
                  ? Icons.lock_open_rounded
                  : Icons.lock_outline_rounded,
              size: 18,
            ),
            label: Text(
              '${store.packsOpen ? "Close hidden packs" : "Hidden packs"}'
              ' ($count)',
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (store.packsOpen && count == 0)
          Text(
            'No hidden packs. Tap the crossed eye on a pack to hide it.',
            textAlign: TextAlign.center,
            style: skin.rowNote,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final skin = context.skin;
    // Gone, or out of view again.
    _picked.removeWhere(
      (id) =>
          PackTab.find(store, id) == null ||
          store.hiddenPacks.contains(id) && !store.packsOpen,
    );
    return PopScope(
      canPop: _picked.isEmpty,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(_picked.clear);
      },
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 22, 16, 22),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Transform.rotate(
                            angle: -.18,
                            child: const NudgeOrb(
                              size: 40,
                              orb: Orb.sunset,
                              mood: OrbMood.wink,
                            ),
                          ),
                          const SizedBox(width: 9),
                          Flexible(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'Stickers',
                                style: skin.kit.heading(skin, 30),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ),
                    ),
                    ValueListenableBuilder<StickerProgress?>(
                      valueListenable: store.stickerImport,
                      builder: (_, progress, child) => progress == null
                          ? FilledButton.icon(
                              onPressed: _add,
                              icon: const Icon(Icons.add_rounded),
                              label: const Text('Add'),
                              style: FilledButton.styleFrom(
                                backgroundColor: skin.page,
                                foregroundColor: skin.accent,
                              ),
                            )
                          : CircularProgressIndicator(
                              value: progress.fraction,
                              color: skin.onBackdrop,
                              semanticsLabel: progress.label,
                            ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: skin.kit.sheet(
                  context,
                  title: 'Packs',
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      CustomScrollView(
                        slivers: [
                          const SliverPadding(
                            padding: EdgeInsets.only(top: 22),
                          ),
                          _list(store, hidden: false),
                          SliverToBoxAdapter(child: _hiddenPart(store)),
                          if (store.packsOpen &&
                              PackTab.ordered(
                                store,
                                only: store.hiddenPacks.contains,
                              ).isNotEmpty)
                            _list(store, hidden: true),
                          SliverPadding(
                            padding: EdgeInsets.only(
                              bottom: _picked.isEmpty ? 20 : 90,
                            ),
                          ),
                        ],
                      ),
                      if (_picked.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 18),
                          child: _mergePill(store, skin),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
