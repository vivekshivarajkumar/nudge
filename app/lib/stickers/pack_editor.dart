import 'package:flutter/material.dart';

import '../chats/pattern_lock.dart' show askWho;
import '../core/store.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/cute_icons.dart';
import 'added.dart';
import 'pack_tab.dart';

/// Nearly the whole screen, to see a pack properly and make it your own.
Future<void> editPack(BuildContext context, String id) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => SizedBox(
        height: MediaQuery.sizeOf(sheet).height * .92,
        child: PackEditor(id),
      ),
    );

/// Asks first. Returns whether the pack is gone.
Future<bool> deletePack(BuildContext context, String id) async {
  final store = StoreScope.read(context);
  final messenger = ScaffoldMessenger.of(context);
  final pack = PackTab.find(store, id);
  if (pack == null) return false;
  if (!await confirm(
    context,
    pack.added?.loose == true
        ? 'Delete all your stickers?'
        : 'Delete ${pack.name}?',
    pack.classic == null
        ? 'Messages you already sent keep their stickers.'
        : 'Messages you already sent keep their stickers. '
              'You can bring it back from the sticker shop.',
    'Delete',
  )) {
    return false;
  }
  try {
    final now = PackTab.find(store, id);
    await now?.remove(store, {...now.bodies});
    return true;
  } catch (_) {
    if (messenger.mounted) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Couldn’t delete. Try again.')),
      );
    }
    return false;
  }
}

/// The first time this asks for a pattern. True when the pack is hidden.
Future<bool> hidePack(BuildContext context, PackTab pack) async {
  final store = StoreScope.read(context);
  if (!store.hasPattern && !await askWho(context)) return false;
  if (!context.mounted) return false;
  store.hidePack(pack.id, true);
  toast(
    context,
    store.unpinned.contains(pack.id)
        ? 'Hidden from Stickers'
        : 'Hidden from Stickers. Still pinned to your chat tray',
  );
  return true;
}

/// Asks what to call them. True once they are one pack.
Future<bool> mergePacks(BuildContext context, List<PackTab> packs) async {
  final store = StoreScope.read(context);
  final name = await askText(
    context,
    'Name the merged pack',
    initial: packs.map((p) => p.name).join(' + ').characters.take(40).string,
    max: 40,
    button: 'Merge',
  );
  if (name == null || !context.mounted) return false;
  // As they are now, in case one changed meanwhile.
  final now = [for (final p in packs) ?PackTab.find(store, p.id)];
  if (now.length < 2) return false;
  store.mergePacks(now, name);
  toast(context, 'Merged into $name');
  return true;
}

class DeletePackButton extends StatelessWidget {
  final PackTab pack;
  final VoidCallback? onGone;
  const DeletePackButton(this.pack, {super.key, this.onGone});
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Delete ${pack.name}',
    onPressed: () async {
      if (await deletePack(context, pack.id)) onGone?.call();
    },
    icon: CuteIcon(Cute.trash, size: 20, color: context.skin.muted),
  );
}

/// Tap to choose, hold and drag to move. The first sticker is the cover.
class PackEditor extends StatefulWidget {
  final String id;
  const PackEditor(this.id, {super.key});
  @override
  State<PackEditor> createState() => _PackEditorState();
}

class _PackEditorState extends State<PackEditor> {
  final _chosen = <String>{};
  List<String>? _order; // while one is being dragged
  EdgeDraggingAutoScroller? _scroller;
  var _busy = false;

  void _over(String moved, String target) {
    final order = _order;
    if (order == null || moved == target) return;
    final to = order.indexOf(target);
    if (to < 0 || !order.contains(moved)) return;
    setState(
      () => order
        ..remove(moved)
        ..insert(to, moved),
    );
  }

  void _drop(Store store) {
    final order = _order;
    _scroller?.stopAutoScroll();
    if (!mounted || order == null) return;
    setState(() => _order = null);
    PackTab.find(store, widget.id)?.arrange(store, order);
  }

  Future<void> _delete(Store store, PackTab pack) async {
    final gone = {..._chosen};
    final all = gone.length == pack.count;
    if (!await confirm(
      context,
      all
          ? 'Delete ${pack.name}?'
          : gone.length == 1
          ? 'Delete this sticker?'
          : 'Delete ${gone.length} stickers?',
      'Messages you already sent keep ${gone.length == 1 ? "it" : "them"}.',
      'Delete',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      await pack.remove(store, gone);
      if (!mounted) return;
      setState(_chosen.clear);
      if (PackTab.find(store, widget.id) == null) Navigator.pop(context);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn’t delete. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _hide(PackTab pack) async {
    if (await hidePack(context, pack) && mounted) Navigator.pop(context);
  }

  Future<void> _rename(Store store, PackTab pack) async {
    final name = await askText(
      context,
      'Rename pack',
      initial: pack.name,
      max: 40,
    );
    if (name != null) PackTab.find(store, widget.id)?.rename(store, name);
  }

  Widget _tile(BuildContext context, Store store, PackTab pack, String body) {
    final skin = context.skin;
    final items = _order ?? pack.bodies;
    final chosen = _chosen.contains(body);
    final cover = items.first == body && pack.added?.loose != true;
    final face = LayoutBuilder(
      builder: (_, box) => Stack(
        fit: StackFit.expand,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            decoration: BoxDecoration(
              color: chosen ? skin.accent.withValues(alpha: .16) : skin.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                width: 2,
                color: chosen ? skin.accent : Colors.transparent,
              ),
            ),
            alignment: Alignment.center,
            child: TraySticker(body, size: box.maxWidth * .8),
          ),
          if (cover)
            Positioned(
              left: 7,
              bottom: 7,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: skin.strong,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  child: Text(
                    'Cover',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ),
          if (chosen)
            Positioned(
              right: 6,
              top: 6,
              child: CircleAvatar(
                radius: 12,
                backgroundColor: skin.strong,
                child: const Icon(
                  Icons.check_rounded,
                  size: 17,
                  color: Colors.white,
                ),
              ),
            ),
        ],
      ),
    );
    return DragTarget<String>(
      onWillAcceptWithDetails: (d) {
        _over(d.data, body);
        return true;
      },
      builder: (tile, _, _) => LayoutBuilder(
        builder: (_, box) => LongPressDraggable<String>(
          data: body,
          maxSimultaneousDrags: _busy || _order != null ? 0 : 1,
          onDragStarted: () {
            _scroller = EdgeDraggingAutoScroller(
              Scrollable.of(tile),
              velocityScalar: 30,
            );
            setState(() => _order = [...pack.bodies]);
          },
          onDragUpdate: (d) => _scroller?.startAutoScrollIfNecessary(
            Rect.fromCenter(center: d.globalPosition, width: 90, height: 90),
          ),
          // Unlike onDragEnd, these still come after scrolling far away.
          onDragCompleted: () => _drop(store),
          onDraggableCanceled: (_, _) => _drop(store),
          feedback: SizedBox.square(
            dimension: box.maxWidth * 1.08,
            child: TraySticker(body, size: box.maxWidth * .92),
          ),
          childWhenDragging: Opacity(opacity: .25, child: face),
          child: Semantics(
            button: true,
            selected: chosen,
            label:
                'Sticker ${items.indexOf(body) + 1} of ${items.length}'
                '${cover ? ", cover" : ""}',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(
                () => chosen ? _chosen.remove(body) : _chosen.add(body),
              ),
              child: face,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final skin = context.skin;
    final pack = PackTab.find(store, widget.id);
    if (pack == null) return const SizedBox.shrink();
    _chosen.retainAll(pack.bodies);
    final items = _order ?? pack.bodies;
    final loose = pack.added?.loose == true;
    final all = _chosen.length == pack.count;
    final classic = pack.classic;
    final away = classic == null ? 0 : classic.stickers.length - pack.count;
    return SafeArea(
      top: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 10, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        loose ? 'Your stickers' : pack.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: skin.ink,
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        _chosen.isNotEmpty
                            ? '${_chosen.length} selected'
                            : pack.count == 1
                            ? '1 sticker'
                            : '${pack.count} stickers',
                        style: skin.rowNote,
                      ),
                    ],
                  ),
                ),
                if (!loose)
                  IconButton(
                    tooltip: 'Rename pack',
                    onPressed: () => _rename(store, pack),
                    icon: Icon(Icons.edit_rounded, color: skin.accent),
                  ),
                DeletePackButton(
                  pack,
                  onGone: () {
                    if (context.mounted) Navigator.pop(context);
                  },
                ),
                TextButton(
                  onPressed: () => setState(
                    () => all ? _chosen.clear() : _chosen.addAll(pack.bodies),
                  ),
                  child: Text(all ? 'Clear' : 'Select all'),
                ),
              ],
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 150,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
              ),
              itemCount: items.length,
              // Keeps the dragged tile alive while the others move around it.
              findChildIndexCallback: (key) {
                final i = items.indexOf((key as ValueKey<String>).value);
                return i < 0 ? null : i;
              },
              itemBuilder: (context, i) => KeyedSubtree(
                key: ValueKey(items[i]),
                child: _tile(context, store, pack, items[i]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: _chosen.isEmpty
                ? Column(
                    children: [
                      Text(
                        loose
                            ? 'Tap to select. Hold and drag to move.'
                            : 'Tap to select. Hold and drag to move. '
                                  'The first one is the cover.',
                        textAlign: TextAlign.center,
                        style: skin.rowNote,
                      ),
                      if (!loose && !store.hiddenPacks.contains(pack.id))
                        TextButton.icon(
                          onPressed: () => _hide(pack),
                          icon: const Icon(Icons.visibility_off_rounded),
                          label: const Text('Hide pack'),
                        ),
                      // The only way back out, now that the list has no eye.
                      if (!loose && store.hiddenPacks.contains(pack.id))
                        TextButton.icon(
                          onPressed: () {
                            store.hidePack(pack.id, false);
                            Navigator.pop(context);
                          },
                          icon: const Icon(Icons.visibility_rounded),
                          label: const Text('Stop hiding pack'),
                        ),
                      if (away > 0)
                        TextButton(
                          onPressed: () => store.restoreClassics(classic!),
                          child: Text('Bring back $away deleted'),
                        ),
                    ],
                  )
                : Row(
                    children: [
                      if (!loose &&
                          _chosen.length == 1 &&
                          _chosen.first != items.first) ...[
                        Expanded(
                          child: FilledButton.tonal(
                            onPressed: () {
                              final first = _chosen.first;
                              pack.arrange(store, [
                                first,
                                ...pack.bodies.where((b) => b != first),
                              ]);
                              setState(_chosen.clear);
                            },
                            child: const Text('Make cover'),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _busy ? null : () => _delete(store, pack),
                          icon: const Icon(Icons.delete_outline_rounded),
                          label: Text('Delete ${_chosen.length}'),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
