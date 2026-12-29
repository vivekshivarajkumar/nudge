import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/haptics.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../looks/all_looks.dart';
import '../looks/bubble/bubble.dart';
import '../looks/look_kit.dart';
import '../looks/look_story.dart';
import '../looks/look_swipe.dart';
import '../main.dart' show ClearBars;
import '../widgets/wordmark.dart';
import 'your_profile_screen.dart';

/// Where Nudge begins: pick a theme. One is already in the middle, a different
/// one every time, and each card plays a short chat in that theme.
class WelcomeScreen extends StatefulWidget {
  /// The theme in the middle. Picked by chance when null.
  final int? first;
  const WelcomeScreen({super.key, this.first});

  /// Which theme to start with, out of so many.
  static int Function(int many) pick = Random().nextInt;

  @override
  State<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends State<WelcomeScreen>
    with TickerProviderStateMixin, LookSwipe {
  static const _wide = 296.0;
  static const _done = AlwaysStoppedAnimation(1.0);

  @override
  late final kits = looksFor(dark: StoreScope.read(context).dark);
  @override
  late final firstLook = widget.first ?? WelcomeScreen.pick(kits.length);

  late final _story = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4800),
  );
  late final _skins = [for (final k in kits) k.skin(dusk)];
  late final _themes = [for (final s in _skins) buildTheme(s)];

  /// The card that is playing. The ones beside it show the whole chat.
  late var _playing = firstLook;

  @override
  void initState() {
    super.initState();
    at.addStatusListener((s) {
      if (!s.isAnimating && _playing != near) _tell();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (still) {
      _story.value = 1;
    } else if (_story.value == 0) {
      _story.forward();
    }
  }

  @override
  void dispose() {
    _story.dispose();
    super.dispose();
  }

  void _tell() {
    setState(() => _playing = near);
    if (!still) _story.forward(from: 0);
  }

  void _start() {
    Haptics.play(Haptic.tap);
    final kit = kits[near];
    StoreScope.read(context).saveProfile((p) {
      p.style = kit.family;
      if (kit.colours.isNotEmpty) p.look = looks.indexOf(dusk);
    });
    Navigator.of(context).push(yourProfileRoute());
  }

  @override
  Widget build(BuildContext context) =>
      swipeUpToChoose(onChoose: _start, child: _welcome());

  Widget _welcome() => Theme(
    data: _themes[near],
    child: Builder(
      builder: (context) {
        final skin = context.skin, kit = skin.kit;
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: skin.bars.clear,
          child: Material(
            child: AnimatedBuilder(
              animation: at,
              builder: (context, child) => DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      mixed((k) => _skins[kits.indexOf(k)].backdrop.first),
                      mixed((k) => _skins[kits.indexOf(k)].backdrop.last),
                    ],
                  ),
                ),
                child: child,
              ),
              child: SafeArea(
                minimum: const EdgeInsets.only(top: 12, bottom: 20),
                child: Column(
                  children: [
                    // As high in every theme, so the cards stay in place.
                    SizedBox(
                      height: 70,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ExcludeSemantics(
                            child: kit.mark(context, const MarkMood(), 44),
                          ),
                          const SizedBox(width: 10),
                          const Wordmark(width: 130),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      Brand.tagline,
                      style: TextStyle(color: skin.onBackdrop, fontSize: 17),
                    ),
                    const SizedBox(height: 16),
                    Expanded(child: LayoutBuilder(builder: _cards)),
                    const SizedBox(height: 14),
                    _name(kit, skin),
                    const SizedBox(height: 12),
                    Text(
                      'Choose a theme',
                      style: TextStyle(color: skin.onBackdrop, fontSize: 16),
                    ),
                    const SizedBox(height: 12),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 22),
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(double.infinity, 56),
                          backgroundColor: skin.onBackdrop,
                          foregroundColor: kit is BubbleKit
                              ? skin.strong
                              : skin.backdrop.last,
                          shape: skin.pill(56),
                          textStyle: Theme.of(context).textTheme.titleMedium!
                              .copyWith(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        onPressed: _start,
                        child: const Text('Get started'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  Widget _name(LookKit kit, Skin skin) => ExcludeSemantics(
    child: Column(
      children: [
        SizedBox(
          height: 34,
          child: FittedBox(
            child: Text(
              kit.name,
              style: kit.nameStyle.copyWith(color: skin.onBackdrop),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 0; i < kits.length; i++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: i == near ? 18 : 7,
                height: 7,
                margin: const EdgeInsets.symmetric(horizontal: 3.5),
                decoration: BoxDecoration(
                  color: skin.onBackdrop.withValues(alpha: i == near ? 1 : .4),
                  borderRadius: skin.round(4),
                ),
              ),
          ],
        ),
      ],
    ),
  );

  Widget _cards(BuildContext context, BoxConstraints box) {
    final last = kits.length - 1;
    // Never so wide that the next ones are out of sight.
    final width = min(box.maxWidth * .66, box.maxHeight * .72);
    final scale = width / _wide, step = width + 18;
    return Semantics(
      container: true,
      label: 'Theme',
      value: '${kits[near].group.label}, ${near + 1} of ${kits.length}',
      increasedValue: near == last ? null : kits[near + 1].group.label,
      decreasedValue: near == 0 ? null : kits[near - 1].group.label,
      onIncrease: near == last ? null : () => go(near + 1),
      onDecrease: near == 0 ? null : () => go(near - 1),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onHorizontalDragStart: (_) => at.stop(),
        onHorizontalDragUpdate: (d) => drag(d, step),
        onHorizontalDragEnd: (d) => dragged(d, step),
        onTapUp: (d) {
          final off = d.localPosition.dx - box.maxWidth / 2;
          off.abs() <= width / 2 ? _tell() : go(near + off.sign.toInt());
        },
        child: ExcludeSemantics(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: at,
              builder: (_, _) => Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  for (var i = 0; i < kits.length; i++)
                    if ((at.value - i).abs() < 1.7)
                      Transform.translate(
                        key: ValueKey(i),
                        offset: Offset((i - at.value) * step, 0),
                        child: Transform.scale(
                          scale: 1 - .07 * (at.value - i).abs().clamp(0, 1),
                          child: SizedBox(
                            width: width,
                            height: box.maxHeight,
                            child: _card(i, Size(_wide, box.maxHeight / scale)),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _card(int i, Size size) => RepaintBoundary(
    child: Container(
      // Some headers have the colour of the page behind the card.
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: _skins[i].onBackdrop.withValues(alpha: .3)),
      ),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(24)),
      child: FittedBox(
        child: SizedBox.fromSize(
          size: size,
          child: MediaQuery(
            data: MediaQueryData(
              size: size,
              padding: const EdgeInsets.only(top: 14),
            ),
            child: Theme(
              data: _themes[i],
              child: LookStory(i == _playing ? _story : _done),
            ),
          ),
        ),
      ),
    ),
  );
}
