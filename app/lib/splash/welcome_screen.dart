import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../widgets/wordmark.dart';
import '../widgets/nudge_orb.dart';
import 'splash_screen.dart';
import 'your_profile_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SplashPage(
      child: SafeArea(
        minimum: const EdgeInsets.fromLTRB(22, 12, 22, 24),
        child: Column(
          children: [
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Flexible(child: FittedBox(child: _Friends())),
                  const SizedBox(height: 32),
                  const Wordmark(),
                  const SizedBox(height: 6),
                  const Text(
                    Brand.tagline,
                    style: TextStyle(color: Colors.white, fontSize: 18),
                  ),
                ],
              ),
            ),
            const Text(
              'No phone number needed',
              style: TextStyle(color: Colors.white, fontSize: 15),
            ),
            const SizedBox(height: 14),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size(double.infinity, 56),
                backgroundColor: Colors.white,
                foregroundColor: dusk.strong,
                textStyle: Theme.of(context).textTheme.titleMedium!
                    .copyWith(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              onPressed: () => Navigator.of(context).push(yourProfileRoute()),
              child: const Text('Get started'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Fixed illustration coordinates scale together, including the speech bubbles.
class _Friends extends StatefulWidget {
  const _Friends();
  @override
  State<_Friends> createState() => _FriendsState();
}

class _FriendsState extends State<_Friends>
    with SingleTickerProviderStateMixin {
  late final _talk = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );
  static const _lines = [
    ('Ayo', ''),
    ('Hey!', 'Hi!'),
    ('You in?', 'Yes!'),
    ('Haha!', 'Oops!'),
  ];
  int _scene = 0;
  bool? _still;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (_still == still) return;
    _still = still;
    if (still) {
      _talk.value = 1;
    } else {
      _talk.forward(from: 0);
    }
  }

  void _reply() {
    setState(() => _scene = (_scene + 1) % _lines.length);
    if (_still == false) _talk.forward(from: 0);
  }

  @override
  void dispose() {
    _talk.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Play the next Nudge Friends reply',
    child: GestureDetector(
      onTap: _reply,
      behavior: HitTestBehavior.opaque,
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: SizedBox(
            width: 350,
            height: 244,
            child: AnimatedBuilder(
              animation: _talk,
              builder: (_, _) {
                final t = _talk.value;
                final (call, answer) = _lines[_scene];
                double part(double start, double duration) =>
                    ((t - start) / duration).clamp(0.0, 1.0);
                Widget friend(
                  Orb orb,
                  double x,
                  double y,
                  double side,
                  double start,
                  double direction,
                  OrbMood mood,
                ) {
                  final beat = sin(pi * part(start, .38));
                  final blink = sin(pi * part(start + .32, .065));
                  final face = NudgeOrb(
                    size: side,
                    orb: orb,
                    blink: blink,
                    gaze: direction * (1 - 1.45 * beat),
                    mood: beat > .32 || (_scene != 0 && t == 1)
                        ? mood
                        : OrbMood.surprised,
                  );
                  return Positioned(
                    left: x,
                    top: y,
                    child: Transform.translate(
                      offset: Offset(0, -6 * beat),
                      child: Transform.rotate(
                        angle: direction * beat * .09,
                        child: orb == Orb.aqua
                            ? Hero(tag: 'mascot', child: face)
                            : face,
                      ),
                    ),
                  );
                }

                Widget speech(bool left, String words) {
                  final pop = Curves.easeOutBack.transform(
                    part(left ? .25 : 0, .2),
                  );
                  return Positioned(
                    left: left ? 0 : null,
                    right: left ? null : 0,
                    top: left ? 149 : 45,
                    child: Transform.scale(
                      scale: pop,
                      alignment: left
                          ? Alignment.bottomRight
                          : Alignment.bottomLeft,
                      child: _bubble(
                        left,
                        words.isEmpty
                            ? const _Fire()
                            : Text(
                                words,
                                textScaler: TextScaler.noScaling,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: Brand.ink,
                                ),
                              ),
                      ),
                    ),
                  );
                }

                return Stack(
                  children: [
                    friend(Orb.blue, 60, 12, 130, .5, -1, OrbMood.wink),
                    friend(
                      Orb.sunset,
                      155,
                      4,
                      130,
                      0,
                      1,
                      _scene == 3 ? OrbMood.laugh : OrbMood.happy,
                    ),
                    friend(Orb.mint, 151, 96, 136, .6, -1, OrbMood.laugh),
                    friend(
                      Orb.aqua,
                      50,
                      106,
                      136,
                      .25,
                      1,
                      _scene == 3 ? OrbMood.sad : OrbMood.wink,
                    ),
                    speech(false, call),
                    speech(true, answer),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );

  Widget _bubble(bool left, Widget child) => Container(
    width: 82,
    height: 54,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(28).copyWith(
        bottomRight: left ? const Radius.circular(4) : null,
        bottomLeft: left ? null : const Radius.circular(4),
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x230E093B),
          blurRadius: 14,
          offset: Offset(0, 6),
        ),
      ],
    ),
    child: child,
  );
}

class _Fire extends StatelessWidget {
  const _Fire();
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 2; i++)
        const Stack(
          alignment: Alignment.bottomCenter,
          children: [
            Icon(
              Icons.local_fire_department_rounded,
              color: Color(0xFFFF651B),
              size: 26,
            ),
            Icon(
              Icons.local_fire_department_rounded,
              color: Color(0xFFFFDF42),
              size: 16,
            ),
          ],
        ),
    ],
  );
}
