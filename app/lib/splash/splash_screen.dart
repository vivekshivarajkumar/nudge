import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/nudge_orb.dart';

import '../core/sound.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../looks/all_looks.dart';
import '../looks/bubble/bubble.dart';
import '../looks/bubble/bubble_page.dart';
import 'theme_opening.dart';
import '../widgets/wordmark.dart';
import '../home.dart';
import '../main.dart';
import '../stickers/sticker_view.dart';

import 'fresh_start_screen.dart';
import 'welcome_screen.dart';

/// Bubble opens in its saved colour and brightness.
class SplashPage extends StatelessWidget {
  /// Fade the artwork in over the plain page.
  final double reveal;
  final Widget child;
  const SplashPage({super.key, this.reveal = 1, required this.child});

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: skin.pageBars.clear,
      child: ColoredBox(
        color: skin.page,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Opacity(
              opacity: reveal,
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: BubblePage(skin.backdrop, skin.colour),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        radius: 1.25,
                        colors: [
                          skin.page.withValues(alpha: skin.isLight ? .96 : .16),
                          skin.page.withValues(alpha: skin.isLight ? .48 : 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            child,
          ],
        ),
      ),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final _store = StoreScope.read(context);

  /// The theme Welcome starts with, picked here so that both match.
  late final _kits = looksFor(dark: _store.dark);
  late final int _first = WelcomeScreen.pick(_kits.length);
  late final _kit = _store.onboarded ? _store.kit : _kits[_first];
  late final bool _friends = _kit is BubbleKit;
  late final _theme = buildTheme(
    _kit.skin(_store.onboarded ? _store.look : dusk),
  );
  late final _c = AnimationController(
    vsync: this,
    duration: _friends ? const Duration(milliseconds: 4300) : ThemeOpening.time,
  );
  var _rang = false;

  // sticker, ring radius, starting angle, size
  static const _orbit = [
    ('tiny_1', 80.0, .4, 54.0),
    ('pals_0', 80.0, 2.5, 50.0),
    ('mochi_6', 80.0, 4.6, 50.0),
    ('mochi_0', 140.0, 1.1, 70.0),
    ('tiny_2', 140.0, 2.4, 60.0),
    ('pals_1', 140.0, 3.7, 66.0),
    ('tiny_0', 140.0, 5.1, 68.0),
  ];

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (_rang || _c.value < (_friends ? .135 : .3)) return;
      _rang = true;
      _store.sounds.play(Tone.bell);
    });
    // On a first start the phone needs a moment to show anything at all. The
    // clock waits for that, or the beginning would play unseen.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(milliseconds: 350));
      if (!mounted) return;
      if (!_friends && MediaQuery.disableAnimationsOf(context)) {
        _c.value = 1;
        await Future.delayed(const Duration(milliseconds: 700));
      } else {
        await _c.forward().orCancel.catchError((_) {});
      }
      if (!mounted) return;
      final ready = _store.onboarded;
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 420),
          pageBuilder: (_, _, _) => !ready
              ? WelcomeScreen(first: _first)
              : _store.mustBeginAgain
              ? const FreshStartScreen()
              : const Home(),
          transitionsBuilder: (_, a, _, child) =>
              FadeTransition(opacity: a, child: child),
        ),
      );
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _part(double from, double to, Curve curve) =>
      curve.transform(((_c.value - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) =>
      Theme(data: _theme, child: _friends ? _opening() : ThemeOpening(_c));

  Widget _opening() => AnimatedBuilder(
    animation: _c,
    builder: (context, _) {
      final skin = context.skin;
      final ink = skin.isLight ? skin.strong : skin.onBackdrop;
      final reveal = _part(.127, .206, Curves.easeOut);
      final word = _part(.62, .74, Curves.easeOutCubic);
      final spread = max(
        0.0,
        _part(.158, .332, Curves.easeOutBack) *
            (1 - _part(.55, .65, Curves.easeInCubic)),
      );
      final ring = _part(.135, .45, Curves.easeOut);
      final swing = sin(ring * pi * 6) * .3 * (1 - ring);
      return SplashPage(
        reveal: reveal,
        child: SizedBox.expand(
          child: Stack(
            alignment: Alignment.center,
            children: [
              for (final radius in [80.0, 140.0])
                Container(
                  width: radius * 2 * spread,
                  height: radius * 2 * spread,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: ink.withValues(alpha: .4 * min(spread, 1)),
                    ),
                  ),
                ),
              for (final (i, (id, radius, start, size)) in _orbit.indexed)
                Transform.translate(
                  offset: Offset.fromDirection(
                    start + _c.value * (radius < 100 ? 2.2 : -1.5),
                    radius * spread,
                  ),
                  child: Transform.scale(
                    scale: spread,
                    child:
                        context
                                .dependOnInheritedWidgetOfExactType<
                                  StoreScope
                                >()
                                ?.notifier
                                ?.classics
                                ?.images[id] ==
                            null
                        ? NudgeOrb(
                            size: size,
                            orb: Orb.cast[i % Orb.cast.length],
                          )
                        : StickerView(id, size: size),
                  ),
                ),
              Transform.translate(
                offset: Offset(0, -42 * word),
                child: Transform.rotate(
                  angle: swing,
                  alignment: Alignment.topCenter,
                  child: const NudgeOrb(size: 78),
                ),
              ),
              Transform.translate(
                offset: Offset(0, 48 - 14 * word),
                child: Opacity(
                  opacity: word,
                  child: ColorFiltered(
                    colorFilter: ColorFilter.mode(ink, BlendMode.srcIn),
                    child: const Wordmark(bubble: true),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
