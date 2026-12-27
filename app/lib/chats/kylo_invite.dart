import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../widgets/nudge_orb.dart';

/// Kylo waiting for company, with two friends peeking out from behind. Drawn
/// by the app, so it is there before any sticker was downloaded. Tap for more.
class KyloInvite extends StatefulWidget {
  const KyloInvite({super.key});
  @override
  State<KyloInvite> createState() => _KyloInviteState();
}

class _KyloInviteState extends State<KyloInvite>
    with SingleTickerProviderStateMixin {
  static const _scenes = [
    ('Who’s coming?', OrbMood.happy),
    ('Bring your people!', OrbMood.laugh),
    ('Pretty please?', OrbMood.love),
    ('I saved you a seat', OrbMood.wink),
  ];
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );
  var _scene = 0;
  bool? _still;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.disableAnimationsOf(context);
    if (_still == still) return;
    _still = still;
    still ? _c.value = 1 : _c.forward(from: 0);
  }

  void _next() {
    setState(() => _scene = (_scene + 1) % _scenes.length);
    if (_still == false) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final (line, mood) = _scenes[_scene];
    return Semantics(
      button: true,
      label: 'Kylo says: $line',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: _next,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 280,
          height: 206,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) {
              final t = _c.value;
              double part(double from, double length) =>
                  ((t - from) / length).clamp(0.0, 1.0);
              final pop = Curves.easeOutBack.transform(part(0, .14));
              final peek = Curves.easeOutBack.transform(part(.12, .2));
              final hop = sin(pi * part(.3, .12)) + sin(pi * part(.44, .1)) / 2;
              final blink = sin(pi * part(.2, .05)) + sin(pi * part(.8, .05));

              Widget friend(Orb orb, double side, OrbMood mood) => Positioned(
                left: 140 - 41 + side * (34 + 40 * peek),
                top: 104 - 6 * peek,
                child: Transform.rotate(
                  angle: side * .2 * peek,
                  child: NudgeOrb(
                    size: 82,
                    orb: orb,
                    gaze: -side,
                    mood: mood,
                    blink: sin(pi * part(side < 0 ? .5 : .62, .05)),
                  ),
                ),
              );

              Widget heart(double x, double y, double size, double from) {
                final up = Curves.easeOut.transform(part(from, .3));
                return Positioned(
                  left: x,
                  top: y + 16 * (1 - up),
                  child: Opacity(
                    opacity: up * .8,
                    child: Icon(
                      Icons.favorite_rounded,
                      size: size,
                      color: Brand.berry,
                    ),
                  ),
                );
              }

              return Stack(
                children: [
                  heart(26, 84, 18, .45),
                  heart(238, 66, 14, .55),
                  heart(252, 92, 20, .5),
                  friend(Orb.sunset, -1, OrbMood.happy),
                  friend(Orb.mint, 1, OrbMood.laugh),
                  Positioned(
                    left: 78,
                    top: 70 - 10 * hop,
                    child: NudgeOrb(
                      size: 124,
                      mood: mood,
                      gaze: 0,
                      blink: blink.clamp(0, 1),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: 0,
                    child: Center(
                      child: Transform.scale(
                        scale: pop,
                        alignment: Alignment.bottomCenter,
                        child: _Bubble(line, skin.strong),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  final String text;
  final Color color;
  const _Bubble(this.text, this.color);

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Text(
          text,
          textScaler: TextScaler.noScaling,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      CustomPaint(size: const Size(18, 9), painter: _Tail(color)),
    ],
  );
}

class _Tail extends CustomPainter {
  final Color color;
  const _Tail(this.color);
  @override
  void paint(Canvas canvas, Size size) => canvas.drawPath(
    Path()
      ..moveTo(0, -1)
      ..quadraticBezierTo(size.width * .4, 0, size.width / 2, size.height)
      ..quadraticBezierTo(size.width * .6, 0, size.width, -1)
      ..close(),
    Paint()..color = color,
  );
  @override
  bool shouldRepaint(_Tail old) => old.color != color;
}
