import '../core/store.dart';
import 'added.dart';
import 'added_page.dart';
import '../links/browser_page.dart';
import 'tray_history.dart';
import '../links/giphy.dart';
import '../links/gif_card.dart';

import 'package:flutter/material.dart';

import '../widgets/cute_icons.dart';

import '../core/theme.dart';
import 'emoji_page.dart';
import 'sticker_data.dart';
import 'sticker_shop.dart';
import 'sticker_view.dart';

/// Emojis, then sticker packs four across, with a strip along the bottom.
/// Opens on the stickers.
class StickerTray extends StatefulWidget {
  final ValueChanged<String> onPick, onAdded, onEmoji, onLink;
  final VoidCallback onErase;
  const StickerTray({
    super.key,
    required this.onPick,
    required this.onAdded,
    required this.onLink,
    required this.onEmoji,
    required this.onErase,
  });
  @override
  State<StickerTray> createState() => _StickerTrayState();
}

class _StickerTrayState extends State<StickerTray> {
  static const _firstPack = 3;
  final _pages = PageController(initialPage: _firstPack);
  // Snapshot counts so a send never moves a tab under the user's finger.
  late final _scores = StoreScope.read(context).trayHistory.scores();
  final _strip = ScrollController();
  String? _selectedKey;
  List<_Pack> _tabs = [];
  bool _dragging = false;
  void _selectKey(String id) {
    final index = _tabs.indexWhere((p) => p.id == id);
    if (index < 0 || !_pages.hasClients) return;
    _pages.jumpToPage(index + _firstPack);
    _selected(index + _firstPack);
  }

  void _save(
    Store store,
    List<_Pack> list,
    Set<String> stars,
    String selected,
  ) {
    _selectedKey = selected;
    store.arrangePacks([for (final p in list) p.id], stars);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _selectKey(selected);
    });
  }

  void _star(Store store, _Pack tab) {
    final stars = {...store.favorites};
    final list = [..._tabs]..remove(tab);
    if (stars.remove(tab.id)) {
      list.insert(list.where((p) => stars.contains(p.id)).length, tab);
    } else {
      stars.add(tab.id);
      list.insert(0, tab);
    }
    _save(store, list, stars, tab.id);
  }

  void _move(Store store, int from, int to) {
    if (from == to) return;
    final list = [..._tabs];
    final moved = list.removeAt(from);
    store.trayHistory.placed.add(moved.id);
    final stars = {...store.favorites};
    final boundary = list.where((p) => stars.contains(p.id)).length;
    if (to < boundary) {
      stars.add(moved.id);
    }
    if (to > boundary) {
      stars.remove(moved.id);
    }
    list.insert(to, moved);
    _save(store, list, stars, moved.id);
  }

  var _page = _firstPack;

  @override
  void dispose() {
    _strip.dispose();
    _pages.dispose();
    super.dispose();
  }

  Future<void> _browse() async {
    final selected = await Navigator.of(context).push<Object>(
      MaterialPageRoute(builder: (_) => const StickerShop(fromChat: true)),
    );
    if (!mounted || selected == null) return;
    if (selected is AddedPack) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _selectKey(selected.key);
      });
    } else if (selected is StickerPack) {
      _selectKey(selected.stickers.first.id);
    }
  }

  void _selected(int page) {
    if (!mounted) return;
    _selectedKey = page >= _firstPack && page - _firstPack < _tabs.length
        ? _tabs[page - _firstPack].id
        : null;
    setState(() => _page = page);
    if (!_strip.hasClients) return;
    final pos = _strip.position;
    final target = (8 + 52 * page + 26 - pos.viewportDimension / 2)
        .clamp(0.0, pos.maxScrollExtent)
        .toDouble();
    _strip.animateTo(
      target,
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOut,
    );
  }

  Widget _tab(int page, String label, Widget child) => Semantics(
    button: true,
    selected: page == _page,
    label: label,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _pages.animateToPage(
        page,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      ),
      child: Container(
        width: 48,
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: page == _page ? context.skin.page : null,
          borderRadius: BorderRadius.circular(14),
        ),
        child: child,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final store = StoreScope.of(context);
    final tabs = [
      for (final pack in store.myStickers)
        if (!pack.loose && pack.stickers.isNotEmpty) _Pack.added(pack),
      for (final pack in store.availablePacks) _Pack.classic(pack),
    ];
    final byId = {for (final p in tabs) p.id: p};
    final ids = {
      ...store.packOrder.where(byId.containsKey),
      ...byId.keys,
    }.toList();
    final next = [
      for (final id in store.trayHistory.ranked(ids, store.favorites, _scores))
        byId[id]!,
    ];
    if (!_dragging) {
      _tabs = next;
      final id = _selectedKey;
      if (id != null &&
          _tabs.any((p) => p.id == id) &&
          _tabs.indexWhere((p) => p.id == id) + _firstPack != _page) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _selectKey(id);
        });
      }
    }
    return Material(
      color: skin.card,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 292,
          child: Column(
            children: [
              Expanded(
                child: PageView.builder(
                  controller: _pages,
                  itemCount: _firstPack + (_tabs.isEmpty ? 1 : _tabs.length),
                  onPageChanged: _selected,
                  itemBuilder: (_, page) => page == 0
                      ? EmojiPage(onPick: widget.onEmoji)
                      : page == 1
                      ? AddedPage(onPick: widget.onAdded)
                      : page == 2
                      ? _recents(store)
                      : _tabs.isEmpty
                      ? Center(
                          child: store.classics?.failed == true
                              ? TextButton.icon(
                                  onPressed: store.syncPacks,
                                  icon: const Icon(Icons.refresh),
                                  label: const Text('Retry sticker download'),
                                )
                              : const Text('Loading sticker packs…'),
                        )
                      : _packPage(store, _tabs[page - _firstPack]),
                ),
              ),
              SizedBox(
                height: 54,
                child: Row(
                  children: [
                    Expanded(
                      child: ReorderableListView.builder(
                        scrollController: _strip,
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        buildDefaultDragHandles: false,
                        header: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _tab(
                              0,
                              'Emojis',
                              const ExcludeSemantics(
                                child: Icon(
                                  Icons.emoji_emotions_outlined,
                                  size: 29,
                                ),
                              ),
                            ),
                            _tab(
                              1,
                              'Your stickers',
                              ValueListenableBuilder<StickerProgress?>(
                                valueListenable: store.stickerImport,
                                builder: (context, status, child) =>
                                    status == null
                                    ? child!
                                    : SizedBox.square(
                                        dimension: 24,
                                        child: CircularProgressIndicator(
                                          value: status.fraction,
                                          semanticsLabel: status.label,
                                          color: skin.accent,
                                          strokeWidth: 2.5,
                                        ),
                                      ),
                                child: Icon(
                                  Icons.add_reaction_rounded,
                                  size: 29,
                                  color: skin.accent,
                                ),
                              ),
                            ),
                            _tab(
                              2,
                              'Recents',
                              Icon(
                                Icons.history_rounded,
                                size: 29,
                                color: skin.accent,
                              ),
                            ),
                          ],
                        ),
                        onReorderStart: (_) => _dragging = true,
                        onReorderEnd: (_) => setState(() => _dragging = false),
                        onReorderItem: (from, to) => _move(store, from, to),
                        itemCount: _tabs.length,
                        itemBuilder: (_, i) {
                          final p = _tabs[i];
                          return ReorderableDelayedDragStartListener(
                            key: ValueKey(p.id),
                            index: i,
                            child: _tab(
                              i + _firstPack,
                              p.name,
                              Stack(
                                alignment: Alignment.center,
                                children: [
                                  p.icon,
                                  if (store.favorites.contains(p.id))
                                    const Positioned(
                                      right: 0,
                                      bottom: 0,
                                      child: Icon(
                                        Icons.star_rounded,
                                        size: 16,
                                        color: Color(0xffffad23),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    IconButton(
                      tooltip: 'GIFs',
                      icon: Icon(
                        Icons.gif_box_outlined,
                        size: 32,
                        color: skin.accent,
                      ),
                      onPressed: () async {
                        final link = await Navigator.of(context).push<Uri>(
                          MaterialPageRoute(
                            builder: (_) => BrowserPage(
                              Uri.https('giphy.com', '/'),
                              pickGif: true,
                            ),
                          ),
                        );
                        if (mounted && link != null)
                          widget.onLink(link.toString());
                      },
                    ),
                    if (_page == 0 || _page == 2)
                      IconButton(
                        tooltip: 'Erase',
                        onPressed: widget.onErase,
                        icon: Icon(Icons.backspace_outlined, color: skin.ink),
                      )
                    else
                      IconButton(
                        tooltip: 'Sticker shop',
                        onPressed: _browse,
                        icon: CuteIcon(Cute.shop, color: skin.ink),
                      ),
                    const SizedBox(width: 6),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _previewGif(String body) async {
    final link = GiphyLink.find(body);
    if (link == null) return;
    final send = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GifCard(link),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => Navigator.pop(sheet, true),
                icon: const Icon(Icons.send_rounded),
                label: const Text('Send GIF'),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
    if (send == true && mounted) widget.onLink(body);
  }

  Widget _recents(Store store) {
    final items = store.trayHistory.items;
    final skin = context.skin;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 16, right: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Recents',
                  style: TextStyle(
                    color: skin.muted,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (items.isNotEmpty)
                TextButton(
                  onPressed: store.clearRecents,
                  child: const Text('Clear'),
                )
              else
                const SizedBox(height: 48),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Text(
                    'Recently used stickers, emoji and GIFs appear here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: skin.muted),
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 96,
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, i) {
                    final (kind, body) = items[i];
                    return InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => switch (kind) {
                        RecentKind.emoji => widget.onEmoji(body),
                        RecentKind.sticker => widget.onAdded(body),
                        RecentKind.gif => _previewGif(body),
                      },
                      child: Center(
                        child: switch (kind) {
                          RecentKind.emoji => Text(
                            body,
                            textScaler: TextScaler.noScaling,
                            style: const TextStyle(fontSize: 36),
                          ),
                          RecentKind.sticker => TraySticker(body, size: 74),
                          RecentKind.gif => Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.gif_box_outlined,
                                size: 32,
                                color: skin.accent,
                              ),
                              Text(
                                Uri.parse(body).pathSegments.last
                                    .replaceAll('-', ' '),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: skin.muted,
                                ),
                              ),
                            ],
                          ),
                        },
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _packPage(Store store, _Pack tab) {
    final star = store.favorites.contains(tab.id);
    final added = tab.added;
    final skin = context.skin;
    final button = IconButton(
      tooltip: star ? 'Remove from favorites' : 'Add to favorites',
      icon: Icon(
        star ? Icons.star_rounded : Icons.star_outline_rounded,
        color: star ? const Color(0xffffad23) : skin.muted,
      ),
      onPressed: () => _star(store, tab),
    );
    if (added != null) {
      return AddedPage(
        key: ValueKey("page-${tab.id}"),
        pack: added,
        action: button,
        onPick: widget.onAdded,
      );
    }
    return Column(
      key: ValueKey("page-${tab.id}"),
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 16, right: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  tab.name,
                  style: TextStyle(
                    color: skin.muted,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              button,
            ],
          ),
        ),
        Expanded(
          child: GridView.count(
            crossAxisCount: (MediaQuery.sizeOf(context).width / 108)
                .ceil()
                .clamp(4, 8),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            children: [
              for (final s in tab.classic!.stickers)
                InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => widget.onPick(s.id),
                  child: LayoutBuilder(
                    builder: (_, box) => Center(
                      child: StickerView(s.id, size: box.maxWidth * .86),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Pack {
  final String id, name;
  final AddedPack? added;
  final StickerPack? classic;
  _Pack.added(AddedPack p)
    : added = p,
      classic = null,
      id = p.key,
      name = p.name;
  _Pack.classic(StickerPack p)
    : classic = p,
      added = null,
      id = p.stickers.first.id,
      name = p.name;
  Widget get icon => added != null
      ? AddedSticker(added!.stickers.first, size: 36)
      : StickerView(id, size: 36, caption: false);
}
