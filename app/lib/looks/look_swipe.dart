import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../core/haptics.dart';
import 'look_kit.dart';

/// A row of cards, one for every look, that stops with one in the middle.
mixin LookSwipe<T extends StatefulWidget>
    on State<T>, TickerProviderStateMixin<T> {
  /// The looks to swipe through.
  List<LookKit> get kits;
  int get firstLook;
  late var near = firstLook;

  /// Which card is in the middle, also between two of them.
  late final at = AnimationController.unbounded(
    vsync: this,
    value: firstLook.toDouble(),
  )..addListener(_moved);

  bool get still => MediaQuery.disableAnimationsOf(context);

  @override
  void dispose() {
    at.dispose();
    super.dispose();
  }

  void _moved() {
    final now = at.value.round().clamp(0, kits.length - 1);
    if (now == near) return;
    Haptics.play(Haptic.tick);
    setState(() => near = now);
  }

  Future<void> go(int i, [double speed = 0]) async {
    final to = i.clamp(0, kits.length - 1).toDouble();
    if (still) {
      at.value = to;
      return;
    }
    // Far away looks would all fly past.
    if ((at.value - to).abs() > 1.6) at.value = to + (at.value - to).sign;
    await at
        .animateWith(
          SpringSimulation(
            SpringDescription.withDampingRatio(
              mass: 1,
              stiffness: 260,
              ratio: 1,
            ),
            at.value,
            to,
            speed,
            tolerance: const Tolerance(distance: .001, velocity: .01),
            snapToEnd: true,
          ),
        )
        .orCancel
        .catchError((_) {});
  }

  double _vertical = 0;

  /// A deliberate upward drag accepts the centred card on either chooser.
  Widget swipeUpToChoose({
    required VoidCallback onChoose,
    required Widget child,
  }) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onVerticalDragStart: (_) => _vertical = 0,
    onVerticalDragUpdate: (d) => _vertical += d.delta.dy,
    onVerticalDragEnd: (d) {
      if (_vertical <= -56 || (d.primaryVelocity ?? 0) < -550) onChoose();
    },
    child: child,
  );

  void drag(DragUpdateDetails d, double step) {
    final next = at.value - d.primaryDelta! / step;
    // Pulls harder past the first and the last.
    final out = next < 0 || next > kits.length - 1;
    at.value = out ? at.value - d.primaryDelta! / step * .3 : next;
  }

  void dragged(DragEndDetails d, double step) {
    final speed = -(d.primaryVelocity ?? 0) / step;
    final from = at.value;
    go(
      speed.abs() > 1.2
          ? (speed > 0 ? from.floor() + 1 : from.ceil() - 1)
          : from.round(),
      speed,
    );
  }

  /// A colour of the looks, on its way from one to the next.
  Color mixed(Color Function(LookKit kit) of) {
    final p = at.value.clamp(0.0, kits.length - 1.0), i = p.floor();
    return Color.lerp(
      of(kits[i]),
      of(kits[min(i + 1, kits.length - 1)]),
      p - i,
    )!;
  }
}
