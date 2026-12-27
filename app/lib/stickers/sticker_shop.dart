import 'added.dart' show StickerProgress;
import '../core/store.dart';
import 'catalog.dart';

import 'package:flutter/material.dart';

import '../widgets/cute_icons.dart';

import '../core/theme.dart';
import '../widgets/common.dart';
import '../chats/kylo_cover.dart' show KyloFriends;
import 'sticker_data.dart';
import 'sticker_view.dart';

/// A banner, then shelves of pack cards.
class StickerShop extends StatefulWidget {
  final bool fromChat;
  const StickerShop({super.key, this.fromChat = false});

  @override
  State<StickerShop> createState() => _StickerShopState();
}

class _StickerShopState extends State<StickerShop> {
  final _search = TextEditingController();
  String _query = '';

  bool _loading = false, _failed = false;
  final _busy = <String, StickerProgress>{};

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final store = StoreScope.read(context);
    final updates = store.updates;
    if (updates == null || _loading) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      await store.syncPacks();
      _failed = store.classics?.failed ?? true;
    } catch (_) {
      _failed = true;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add(Store store, CatalogPack pack) async {
    setState(() => _busy[pack.id] = (label: 'Downloading…', fraction: null));
    try {
      await store.installPack(
        pack,
        onProgress: (progress) {
          if (mounted) setState(() => _busy[pack.id] = progress);
        },
      );
      if (!mounted) return;
      if (widget.fromChat) {
        Navigator.pop(context, store.installedPack(pack.id));
      } else {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('${pack.name} is in your tray')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Couldn’t save this pack. Try again.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove(pack.id));
    }
  }

  Widget _row(Store store, CatalogPack pack) {
    final progress = _busy[pack.id];
    var installed = store.installedPack(pack.id);
    // A hidden pack looks like one you never added, unless it is in view.
    if (installed != null &&
        store.hiddenPacks.contains(installed.key) &&
        !store.packsOpen &&
        !store.hiddenOpen &&
        !(widget.fromChat && !store.unpinned.contains(installed.key))) {
      installed = null;
    }
    final current =
        installed?.hash == pack.hash &&
        installed?.stickers.length == pack.count;
    return Card(
      color: context.skin.card,
      elevation: 0,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        leading: Image.memory(
          pack.cover,
          width: 56,
          height: 56,
          fit: BoxFit.contain,
        ),
        title: Text(
          pack.name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(
          progress?.label ??
              '${pack.count} stickers · ${current
                  ? "Offline"
                  : pack.size < 1000000
                  ? "${(pack.size / 1000).ceil()} KB"
                  : "${(pack.size / 1000000).toStringAsFixed(1)} MB"}',
        ),
        trailing: progress != null
            ? SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  value: progress.fraction,
                  semanticsLabel: progress.label,
                ),
              )
            : FilledButton.tonal(
                onPressed: current
                    ? widget.fromChat
                          ? () => Navigator.pop(context, installed)
                          : null
                    : () => _add(store, pack),
                child: Text(
                  current
                      ? widget.fromChat
                            ? 'Open'
                            : 'Added'
                      : installed == null
                      ? 'Add'
                      : installed.hash == pack.hash
                      ? 'Restore'
                      : 'Update',
                ),
              ),
      ),
    );
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  bool _matches(StickerPack pack) => [
    pack.name,
    pack.shelf,
    ...pack.tags,
    for (final sticker in pack.stickers) ...[sticker.caption, ...sticker.words],
  ].any((value) => value.toLowerCase().contains(_query));

  void _open(BuildContext context, StickerPack pack) =>
      previewPack(context, pack, fromChat: widget.fromChat);

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final store = StoreScope.of(context);
    final packs = store.availablePacks;
    final remote = (store.classics?.entries ?? <CatalogPack>[])
        .where((p) => !p.classic && !p.hidden && p.matches(_query))
        .toList();
    final visible = _query.isEmpty ? packs : packs.where(_matches).toList();
    final cards = visible.where((p) => _query.isNotEmpty || p != friendsPack);
    final shelves = {for (final p in cards) p.shelf};
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 16, 10),
              child: Row(
                children: [
                  RoundButton(
                    Cute.back,
                    tooltip: 'Back',
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    'Stickers',
                    style: TextStyle(
                      color: skin.ink,
                      fontSize: 28,
                      letterSpacing: -.7,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: TextField(
                controller: _search,
                onChanged: (value) =>
                    setState(() => _query = value.trim().toLowerCase()),
                decoration: InputDecoration(
                  hintText: 'Search packs, languages or replies',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _search.clear();
                            setState(() => _query = '');
                          },
                        ),
                  filled: true,
                  fillColor: skin.card,
                  border: OutlineInputBorder(
                    borderSide: BorderSide.none,
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
            if (_query.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Material(
                  color: const Color(0xFF48218B),
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _open(context, friendsPack),
                    child: Row(
                      children: [
                        Expanded(
                          child: AspectRatio(
                            aspectRatio: 1.24,
                            child: CustomPaint(painter: KyloFriends()),
                          ),
                        ),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 14,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  friendsPack.name,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 21,
                                    height: 1.12,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${friendsPack.stickers.length} animated stickers',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (store.updates != null && store.files != null) ...[
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _failed ? 'Can’t load new packs' : 'New packs',
                        style: TextStyle(
                          color: skin.ink,
                          fontWeight: FontWeight.w700,
                          fontSize: 19,
                        ),
                      ),
                    ),
                    if (_loading)
                      const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else
                      IconButton(
                        tooltip: 'Refresh packs',
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                  ],
                ),
              ),
              for (final pack in remote) _row(store, pack),
            ],
            if (visible.isEmpty && remote.isEmpty && !_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No matching stickers',
                  textAlign: TextAlign.center,
                ),
              ),
            for (final shelf in shelves) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 24, 18, 10),
                child: Text(
                  shelf,
                  style: TextStyle(
                    color: skin.ink,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              SizedBox(
                height: 182,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  children: [
                    for (final p in cards.where((p) => p.shelf == shelf))
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: Material(
                          color: skin.card,
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _open(context, p),
                            child: SizedBox(
                              width:
                                  ((MediaQuery.sizeOf(context).width - 42) / 2)
                                      .clamp(140.0, 190.0),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  StickerView(
                                    p.stickers.first.id,
                                    size: 104,
                                    play: true,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    p.name,
                                    style: TextStyle(
                                      color: skin.ink,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    '${p.stickers.length} stickers',
                                    style: TextStyle(
                                      color: skin.muted,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

void previewPack(
  BuildContext context,
  StickerPack pack, {
  bool fromChat = false,
}) => showModalBottomSheet(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (sheet) {
    final store = StoreScope.of(sheet);
    final left = store.stickersIn(pack).length;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              pack.name,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            Text(
              left == pack.stickers.length
                  ? '$left stickers'
                  : '$left of ${pack.stickers.length} stickers left',
              style: TextStyle(color: sheet.skin.muted, fontSize: 15),
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final s in pack.stickers)
                  StickerView(s.id, size: 100, play: s.isOrbReply),
              ],
            ),
            if (left < pack.stickers.length) ...[
              const SizedBox(height: 16),
              FilledButton.tonal(
                onPressed: () => store.restoreClassics(pack),
                child: Text(
                  'Bring back ${pack.stickers.length - left} deleted',
                ),
              ),
            ],
            if (fromChat && left > 0) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                icon: const Icon(Icons.chat_bubble_outline),
                label: const Text('Open in chat'),
                onPressed: () {
                  Navigator.pop(sheet);
                  Navigator.pop(context, pack);
                },
              ),
            ],
          ],
        ),
      ),
    );
  },
);
