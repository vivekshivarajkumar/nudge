import 'package:flutter/material.dart';

import '../chats/look_picker.dart';
import '../core/store.dart';
import '../core/theme.dart';
import 'added.dart';
import 'pack_tab.dart';
import 'sticker_shop.dart';
import 'sticker_view.dart';

/// Only packs already on this phone. Loose stickers live in the chat tray.
class PacksScreen extends StatefulWidget {
  const PacksScreen({super.key});
  @override
  State<PacksScreen> createState() => _PacksScreenState();
}

class _PacksScreenState extends State<PacksScreen> {
  List<PackTab>? _dragging;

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

  void _preview(PackTab pack) {
    if (pack.classic case final classic?) {
      previewPack(context, classic);
      return;
    }
    final added = pack.added!;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(pack.name, style: sheet.skin.rowTitle),
            ),
            Flexible(
              child: GridView.builder(
                padding: const EdgeInsets.all(12),
                shrinkWrap: true,
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 112,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                ),
                itemCount: pack.count,
                itemBuilder: (_, i) => TraySticker(added.stickers[i], size: 96),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final skin = context.skin;
    final packs = _dragging ?? PackTab.ordered(store);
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
                  header: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'My packs',
                          style: TextStyle(
                            color: skin.ink,
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Drag to change the order in your chat tray.',
                          style: skin.rowNote,
                        ),
                      ],
                    ),
                  ),
                  buildDefaultDragHandles: false,
                  itemCount: packs.length,
                  onReorderStart: (_) => _dragging = packs,
                  onReorderEnd: (_) => setState(() => _dragging = null),
                  onReorderItem: (from, to) =>
                      PackTab.move(store, packs, from, to),
                  itemBuilder: (_, i) {
                    final p = packs[i];
                    return Card(
                      key: ValueKey(p.id),
                      margin: const EdgeInsets.only(bottom: 8),
                      elevation: 0,
                      color: skin.card,
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        onTap: () => _preview(p),
                        contentPadding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                        leading: SizedBox.square(
                          dimension: 56,
                          child: p.added != null
                              ? AddedSticker(p.added!.stickers.first, size: 56)
                              : StickerView(p.id, size: 56, caption: false),
                        ),
                        title: Text(
                          p.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: skin.rowTitle,
                        ),
                        subtitle: Row(
                          children: [
                            if (store.favorites.contains(p.id))
                              const Icon(
                                Icons.star_rounded,
                                color: Brand.marigold,
                                size: 17,
                              ),
                            Flexible(
                              child: Text(
                                p.count == 1
                                    ? '1 sticker'
                                    : '${p.count} stickers',
                                style: skin.rowNote,
                              ),
                            ),
                          ],
                        ),
                        trailing: ReorderableDragStartListener(
                          index: i,
                          child: Semantics(
                            label: 'Reorder ${p.name}',
                            child: SizedBox.square(
                              dimension: 48,
                              child: Icon(
                                Icons.drag_handle_rounded,
                                color: skin.muted,
                              ),
                            ),
                          ),
                        ),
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
