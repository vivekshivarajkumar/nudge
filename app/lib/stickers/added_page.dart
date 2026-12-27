import 'package:flutter/material.dart';

import '../core/store.dart';
import '../core/theme.dart';

import '../widgets/common.dart';
import '../widgets/cute_icons.dart';
import 'added.dart';
import 'pack_editor.dart';
import 'pack_tab.dart';

/// The tab with everybody's own stickers.
class AddedPage extends StatelessWidget {
  final ValueChanged<String> onPick;
  final AddedPack? pack;
  final Widget? action;
  const AddedPage({super.key, this.pack, this.action, required this.onPick});

  Future<void> _remove(
    BuildContext context,
    Store store,
    String one,
    AddedPack pack,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    if (!await confirm(
      context,
      'Delete this sticker?',
      'Messages you already sent keep it.',
      'Delete',
    )) {
      return;
    }
    try {
      await store.removeStickers(pack, [one]);
    } catch (_) {
      if (messenger.mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Couldn’t delete. Try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    if (pack != null) return _content(context, store);
    return ValueListenableBuilder<StickerProgress?>(
      valueListenable: store.stickerImport,
      builder: (context, status, child) =>
          status == null ? child! : _ImportStatus(status),
      child: _content(context, store),
    );
  }

  Widget _content(BuildContext context, Store store) {
    final skin = context.skin;
    final quiet = TextStyle(
      color: skin.muted,
      fontSize: 14,
      fontWeight: FontWeight.w600,
    );
    final packs = pack == null
        ? store.myStickers.where((p) => p.loose).toList()
        : [pack!];
    if (packs.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.collections_bookmark_outlined,
              size: 54,
              color: skin.accent,
            ),
            const SizedBox(height: 8),
            Text(
              'Add your own stickers',
              style: TextStyle(
                color: skin.ink,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text('Pictures or sticker pack files', style: quiet),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => pickStickers(context),
              child: const Text('Add stickers'),
            ),
          ],
        ),
      );
    }
    return CustomScrollView(
      slivers: [
        for (final pack in packs) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 4, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      pack.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: quiet,
                    ),
                  ),
                  if (action != null) action!,
                  if (pack.loose)
                    TextButton.icon(
                      onPressed: () => pickStickers(context),
                      icon: CuteIcon(Cute.add, size: 18, color: skin.accent),
                      label: const Text('Add'),
                    ),
                  IconButton(
                    tooltip: 'Edit ${pack.name}',
                    onPressed: () => editPack(context, pack.key),
                    icon: Icon(Icons.edit_rounded, size: 21, color: skin.muted),
                  ),
                  DeletePackButton(PackTab.added(pack)),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            sliver: SliverGrid.count(
              crossAxisCount: 4,
              children: [
                for (final s in pack.stickers)
                  InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => onPick(s),
                    onLongPress: () => _remove(context, store, s, pack),
                    child: Center(child: TraySticker(s, size: 78)),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ImportStatus extends StatelessWidget {
  final StickerProgress status;
  const _ImportStatus(this.status);
  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Center(
      child: Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.collections_outlined, size: 36, color: skin.accent),
              const SizedBox(height: 12),
              Text(
                status.label,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: skin.ink,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: 210,
                child: LinearProgressIndicator(
                  value: status.fraction,
                  minHeight: 5,
                  borderRadius: BorderRadius.circular(5),
                  color: skin.accent,
                  backgroundColor: skin.accent.withValues(alpha: .15),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'You can keep chatting',
                style: TextStyle(color: skin.muted, fontSize: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
