import 'package:flutter/material.dart';

import '../core/store.dart';
import '../core/theme.dart';
import '../emoji/emoji_view.dart';
import '../widgets/common.dart';
import '../widgets/cute_icons.dart';
import 'added.dart';

/// The tab with everybody's own stickers.
class AddedPage extends StatelessWidget {
  final ValueChanged<String> onPick;
  final String? firstId;
  const AddedPage({super.key, this.firstId, required this.onPick});

  Future<void> _remove(
    BuildContext context,
    Store store,
    String? one,
    AddedPack pack,
  ) async {
    if (await confirm(
      context,
      one == null ? 'Remove ${pack.name}?' : 'Remove this sticker?',
      'Messages you already sent keep it.',
      'Remove',
    )) {
      store.removeStickers(pack, one);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context), skin = context.skin;
    final quiet = TextStyle(
      color: skin.muted,
      fontSize: 14,
      fontWeight: FontWeight.w600,
    );
    if (store.myStickers.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const EmojiView.ours('😋', size: 76, play: true),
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
    final packs = [...store.myStickers];
    final first = firstId == null ? null : store.installedPack(firstId!);
    if (first != null) {
      packs.remove(first);
      packs.insert(0, first);
    }
    return CustomScrollView(
      slivers: [
        for (final (i, pack) in packs.indexed) ...[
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
                  if (i == 0)
                    TextButton.icon(
                      onPressed: () => pickStickers(context),
                      icon: CuteIcon(Cute.add, size: 18, color: skin.accent),
                      label: const Text('Add'),
                    ),
                  IconButton(
                    tooltip: 'Remove ${pack.name}',
                    onPressed: () => _remove(context, store, null, pack),
                    icon: CuteIcon(Cute.trash, size: 19, color: skin.muted),
                  ),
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
                    child: Center(child: AddedSticker(s, size: 78)),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
