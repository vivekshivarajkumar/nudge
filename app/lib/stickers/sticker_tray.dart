import 'added.dart';
import 'added_page.dart';
import '../links/browser_page.dart';
import '../emoji/emoji_view.dart';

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
  final _pages = PageController(initialPage: 2);
  final _strip = ScrollController();
  String? _firstId;
  var _page = 2; // emojis, your own, then the packs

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
      setState(() => _firstId = selected.catalogId);
      _pages.jumpToPage(1);
    } else if (selected is StickerPack) {
      _pages.jumpToPage(packs.indexOf(selected) + 2);
    }
  }

  void _selected(int page) {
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
                  itemCount: packs.length + 2,
                  onPageChanged: _selected,
                  itemBuilder: (_, page) => page == 0
                      ? EmojiPage(onPick: widget.onEmoji)
                      : page == 1
                      ? AddedPage(
                          key: ValueKey(_firstId),
                          firstId: _firstId,
                          onPick: widget.onAdded,
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                              child: Text(
                                packs[page - 2].name,
                                style: TextStyle(
                                  color: skin.muted,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Expanded(
                              child: GridView.count(
                                crossAxisCount: 4,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                ),
                                children: [
                                  for (final s in packs[page - 2].stickers)
                                    InkWell(
                                      borderRadius: BorderRadius.circular(16),
                                      onTap: () => widget.onPick(s.id),
                                      child: LayoutBuilder(
                                        builder: (_, box) => Center(
                                          child: StickerView(
                                            s.id,
                                            size: box.maxWidth * .86,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                ),
              ),
              SizedBox(
                height: 54,
                child: Row(
                  children: [
                    Expanded(
                      child: ListView(
                        controller: _strip,
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        children: [
                          _tab(
                            0,
                            'Emojis',
                            const ExcludeSemantics(
                              child: EmojiView.ours('😍', size: 38),
                            ),
                          ),
                          _tab(
                            1,
                            'Your stickers',
                            Icon(
                              Icons.add_reaction_rounded,
                              size: 29,
                              color: skin.accent,
                            ),
                          ),
                          for (final (i, p) in packs.indexed)
                            _tab(
                              i + 2,
                              p.name,
                              StickerView(
                                p.stickers.first.id,
                                size: 36,
                                caption: false,
                              ),
                            ),
                        ],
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
                    if (_page == 0)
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
}
