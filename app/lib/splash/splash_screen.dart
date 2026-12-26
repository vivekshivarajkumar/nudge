import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../widgets/cute_icons.dart';

import '../core/sound.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../chats/theme_art.dart';
import '../home.dart';
import '../main.dart';
import '../stickers/sticker_view.dart';
import '../emoji/emoji_view.dart';
import 'welcome_screen.dart';

/// The colours of the first page, the same for everybody.
class SplashPage extends StatelessWidget {
  /// 0 is the plain colour Android shows while it opens the app.
  final double reveal;
  final Widget child;
  const SplashPage({super.key, this.reveal = 1, required this.child});

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    value: SystemUiOverlayStyle.light.clear,
    child: ColoredBox(
      color: Brand.berry,
      child: CustomPaint(painter: _Backdrop(reveal), child: child),
    ),
  );
}

class _Backdrop extends CustomPainter {
  final double reveal;
  const _Backdrop(this.reveal);

  @override
  void paint(Canvas canvas, Size size) {
    if (reveal == 0) return;
    final all = Offset.zero & size;
    canvas.drawRect(
      all,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            for (final c in looks.first.page)
              Color.lerp(Brand.berry, c, reveal)!,
          ],
        ).createShader(all),
    );
    paintSymbols(canvas, size, looks[6], .13 * reveal);
  }

  @override
  bool shouldRepaint(_Backdrop old) => old.reveal != reveal;
}

/// Three beats: a white heart on pink, stickers orbiting it, wordmark.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});
  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4300),
  );
  var _rang = false;

  // sticker, ring radius, starting angle, size
  static const _orbit = [
    ('yaar_1', 80.0, .4, 54.0),
    ('tamil_0', 80.0, 2.5, 50.0),
    ('mochi_6', 80.0, 4.6, 50.0),
    ('telugu_2', 140.0, 1.1, 70.0),
    ('tiny_2', 140.0, 2.4, 60.0),
    ('snacks_5', 140.0, 3.7, 66.0),
    ('ishq_1', 140.0, 5.1, 68.0),
  ];

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (_rang || _c.value < .135) return;
      _rang = true;
      StoreScope.read(context).sounds.play(Tone.bell);
    });
    // On a first start the phone needs a moment to show anything at all. The
    // clock waits for that, or the beginning would play unseen.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await Future.delayed(const Duration(milliseconds: 350));
      if (!mounted) return;
      await _c.forward().orCancel.catchError((_) {});
      if (!mounted) return;
      final ready = StoreScope.read(context).onboarded;
      Navigator.of(context).pushReplacement(
        PageRouteBuilder(
          transitionDuration: const Duration(milliseconds: 420),
          pageBuilder: (_, _, _) =>
              ready ? const Home() : const WelcomeScreen(),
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
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) {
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
                      color: Colors.white.withValues(
                        alpha: .4 * min(spread, 1),
                      ),
                    ),
                  ),
                ),
              for (final (id, radius, start, size) in _orbit)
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
                        ? EmojiView.ours(
                            const {
                              'yaar_1': '😂',
                              'tamil_0': '😍',
                              'mochi_6': '🥰',
                              'telugu_2': '😎',
                              'tiny_2': '😋',
                              'snacks_5': '😜',
                              'ishq_1': '❤️',
                            }[id]!,
                            size: size,
                          )
                        : StickerView(id, size: size),
                  ),
                ),
              Transform.translate(
                offset: Offset(0, -42 * word),
                child: Transform.rotate(
                  angle: swing,
                  alignment: Alignment.topCenter,
                  child: HeartMark(
                    size: 78,
                    color: Colors.white,
                    face: Brand.berry,
                  ),
                ),
              ),
              Transform.translate(
                offset: Offset(0, 48 - 14 * word),
                child: Opacity(opacity: word, child: const Wordmark()),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class Wordmark extends StatelessWidget {
  const Wordmark({super.key});
  @override
  Widget build(BuildContext context) => const Text(
    Brand.name,
    style: TextStyle(
      color: Colors.white,
      decoration: TextDecoration.none,
      fontSize: 40,
      letterSpacing: -1.2,
      fontWeight: FontWeight.w900,
    ),
  );
}
