import 'package:flutter/material.dart';

import '../widgets/cute_icons.dart';

import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/doodles.dart';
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

  void _open(BuildContext context, StickerPack pack) => showModalBottomSheet(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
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
              '${pack.stickers.length} stickers in your tray',
              style: TextStyle(color: sheet.skin.muted, fontSize: 15),
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final s in pack.stickers) StickerView(s.id, size: 100),
              ],
            ),
            if (widget.fromChat) ...[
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
    ),
  );

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final visible = _query.isEmpty ? packs : packs.where(_matches).toList();
    final shelves = {for (final p in visible) p.shelf};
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
            if (visible.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No matching stickers',
                  textAlign: TextAlign.center,
                ),
              ),
            if (_query.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Material(
                  color: skin.strong,
                  borderRadius: BorderRadius.circular(18),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _open(context, packs.first),
                    child: CustomPaint(
                      painter: const DoodlePainter(Color(0x18FFFFFF)),
                      child: const SizedBox(
                        height: 132,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            StickerView(
                              'yaar_0',
                              size: 114,
                              caption: false,
                              play: true,
                            ),
                            SizedBox(width: 14),
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  'Oye Yaar!\n9 reactions',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    height: 1.1,
                                    letterSpacing: -.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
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
                    for (final p in visible.where((p) => p.shelf == shelf))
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
