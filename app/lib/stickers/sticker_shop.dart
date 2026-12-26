import 'package:flutter/material.dart';

import '../widgets/cute_icons.dart';

import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/doodles.dart';
import 'sticker_data.dart';
import 'sticker_view.dart';

/// A banner, then shelves of pack cards.
class StickerShop extends StatelessWidget {
  const StickerShop({super.key});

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
              '${pack.stickers.length} animated stickers, in your tray',
              style: TextStyle(color: sheet.skin.muted, fontSize: 15),
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 14,
              runSpacing: 14,
              children: [
                for (final s in pack.stickers)
                  StickerView(s.id, size: 100, play: true),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final shelves = {for (final p in packs) p.shelf};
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
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Material(
                color: skin.strong,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _open(
                    context,
                    packs.firstWhere((p) => p.name == 'Mana Telugu'),
                  ),
                  child: CustomPaint(
                    painter: const DoodlePainter(Color(0x18FFFFFF)),
                    child: const SizedBox(
                      height: 158,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          StickerView(
                            'te_super',
                            size: 138,
                            caption: false,
                            play: true,
                          ),
                          SizedBox(width: 14),
                          Text(
                            'New: Mana\nTelugu',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 27,
                              height: 1.1,
                              letterSpacing: -.5,
                              fontWeight: FontWeight.w900,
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
                height: 186,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 11),
                  children: [
                    for (final p in packs.where((p) => p.shelf == shelf))
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: Material(
                          color: skin.card,
                          borderRadius: BorderRadius.circular(16),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _open(context, p),
                            child: SizedBox(
                              width: 150,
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
