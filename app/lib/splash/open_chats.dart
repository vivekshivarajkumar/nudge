import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../home.dart';
import '../faces/face.dart';
import '../looks/bubble/bubble.dart';
import '../looks/look_kit.dart';

/// Leaving the name screen: a circle grows from the chosen face and says hi,
/// then opens onto the chats.
Route<void> openChats({
  required String name,
  required String face,
  required Offset from,
}) => PageRouteBuilder(
  transitionDuration: const Duration(milliseconds: 2300),
  pageBuilder: (_, _, _) => const Home(),
  transitionsBuilder: (context, clock, _, child) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return FadeTransition(opacity: clock, child: child);
    }
    return AnimatedBuilder(
      animation: clock,
      child: child,
      builder: (context, home) {
        final t = clock.value;
        if (t >= 1) return home!;
        double part(double a, double b, Curve c) =>
            c.transform(((t - a) / (b - a)).clamp(0.0, 1.0));
        final fill = part(0, .3, Curves.easeInCubic);
        final hello = part(.24, .42, Curves.easeOutBack);
        final gone = part(.66, .76, Curves.easeIn);
        final open = part(.68, 1, Curves.easeInOutCubic);
        return Stack(
          fit: StackFit.expand,
          children: [
            ClipPath(
              clipper: _CircleClip(from, fill),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: context.skin.backdrop,
                  ),
                ),
                child: Opacity(
                  opacity: (hello.clamp(0.0, 1.0)) * (1 - gone),
                  child: Transform.scale(
                    scale: .7 + .3 * hello,
                    child: _Hello(name, face),
                  ),
                ),
              ),
            ),
            // Kept in the tree from the start, so the chats are ready.
            ClipPath(clipper: _CircleClip(null, open), child: home),
          ],
        );
      },
    );
  },
);

class _Hello extends StatelessWidget {
  final String name, face;
  const _Hello(this.name, this.face);

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          context.skin.kit is BubbleKit
              ? Face(face, size: 180)
              : context.skin.kit.picture(context, Person(face, name), 180),
          const SizedBox(height: 20),
          DefaultTextStyle(
            style: Theme.of(context).textTheme.headlineLarge!.copyWith(
              color: context.skin.onBackdrop,
              fontSize: 38,
              fontWeight: FontWeight.w900,
            ),
            child: FittedBox(child: Text('Hi $name!')),
          ),
        ],
      ),
    ),
  );
}

/// Nothing at 0, the whole screen at 1. Centred when [from] is null.
class _CircleClip extends CustomClipper<Path> {
  final Offset? from;
  final double grow;
  const _CircleClip(this.from, this.grow);

  @override
  Path getClip(Size size) {
    if (grow <= 0) return Path();
    if (grow >= 1) return Path()..addRect(Offset.zero & size);
    final middle = size.center(Offset.zero);
    final far = sqrt(size.width * size.width + size.height * size.height);
    return Path()..addOval(
      Rect.fromCircle(
        center: Offset.lerp(from ?? middle, middle, grow)!,
        radius: far * grow,
      ),
    );
  }

  @override
  bool shouldReclip(_CircleClip old) => old.grow != grow || old.from != from;
}
