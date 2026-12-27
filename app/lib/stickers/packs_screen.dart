import 'package:flutter/material.dart';

import '../chats/look_picker.dart';
import '../chats/pattern_lock.dart' show askWho;
import '../core/store.dart';
import '../core/theme.dart';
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
  List<PackTab?>? _dragging;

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

  Widget _heading(Skin skin, String title, String note) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 0, 8, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: skin.ink,
            fontSize: 21,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(note, style: skin.rowNote),
      ],
    ),
  );

  /// Without [index] it cannot be dragged.
  Widget _row(Store store, PackTab p, {int? index}) {
    final skin = context.skin;
    final pinned = !store.unpinned.contains(p.id);
    return Card(
      key: ValueKey(p.id),
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      color: skin.card,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: () => editPack(context, p.id),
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
            Flexible(
              child: Text(
                p.count == 1 ? '1 sticker' : '${p.count} stickers',
                style: skin.rowNote,
              ),
            ),
          ],
        ),
        trailing: Row(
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
            if (index == null)
              IconButton(
                tooltip: 'Stop hiding ${p.name}',
                onPressed: () => store.hidePack(p.id, false),
                icon: Icon(
                  Icons.visibility_rounded,
                  size: 21,
                  color: skin.muted,
                ),
              ),
            DeletePackButton(p),
            if (index != null)
              ReorderableDragStartListener(
                index: index,
                child: Semantics(
                  label: 'Reorder ${p.name}',
                  child: SizedBox.square(
                    dimension: 44,
                    child: Icon(Icons.drag_handle_rounded, color: skin.muted),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _hiddenPart(Store store) {
    final skin = context.skin;
    final packs = store.packsOpen
        ? PackTab.ordered(store, only: store.hiddenPacks.contains)
        : const <PackTab>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        // Always here, so it does not tell whether there are any.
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
              store.packsOpen ? 'Close hidden packs' : 'Hidden packs',
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (store.packsOpen && packs.isEmpty)
          Text(
            'No hidden packs. Open a pack and tap Hide pack.',
            textAlign: TextAlign.center,
            style: skin.rowNote,
          ),
        for (final p in packs) _row(store, p),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final skin = context.skin;
    List<PackTab> shown({required bool pinned}) => PackTab.ordered(
      store,
      only: (id) =>
          !store.hiddenPacks.contains(id) &&
          store.unpinned.contains(id) != pinned,
    );
    final rows =
        _dragging ?? [...shown(pinned: true), null, ...shown(pinned: false)];
    return LookPage(
      colors: skin.backdrop,
      look: store.look,
      plain: store.hiddenOpen,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 16, 22),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Stickers',
                      style: TextStyle(
                        fontSize: 30,
                        letterSpacing: -.8,
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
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
                              backgroundColor: Colors.white,
                              foregroundColor: skin.strong,
                            ),
                          )
                        : CircularProgressIndicator(
                            value: progress.fraction,
                            color: Colors.white,
                            semanticsLabel: progress.label,
                          ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Material(
                color: skin.page,
                borderRadius: Brand.sheetCorners,
                clipBehavior: Clip.antiAlias,
                child: ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 22, 12, 20),
                  header: _heading(
                    skin,
                    'Pinned',
                    'These are in your chat tray. Tap a pack to edit or '
                        'hide it.',
                  ),
                  footer: _hiddenPart(store),
                  buildDefaultDragHandles: false,
                  itemCount: rows.length,
                  onReorderStart: (_) => _dragging = rows,
                  onReorderEnd: (_) => setState(() => _dragging = null),
                  onReorderItem: (from, to) => _move(store, rows, from, to),
                  itemBuilder: (_, i) {
                    final p = rows[i];
                    if (p != null) return _row(store, p, index: i);
                    return Padding(
                      key: const ValueKey('not pinned'),
                      padding: const EdgeInsets.only(top: 16),
                      child: _heading(
                        skin,
                        'Not pinned',
                        i == rows.length - 1
                            ? 'Drag a pack here to take it out of your tray.'
                            : 'Only here. Drag one up to pin it.',
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
