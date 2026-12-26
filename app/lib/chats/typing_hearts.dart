import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../widgets/cute_icons.dart';

/// Three little hearts that hop while your friend is typing.
class TypingHearts extends StatefulWidget {
  const TypingHearts({super.key});
  @override
  State<TypingHearts> createState() => _TypingHeartsState();
}

class _TypingHeartsState extends State<TypingHearts>
    with SingleTickerProviderStateMixin {
  late final _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Semantics(
      label: 'Typing',
      child: Align(
        alignment: Alignment.centerLeft,
        child: Container(
          margin: const EdgeInsets.fromLTRB(14, 2, 14, 6),
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          decoration: BoxDecoration(
            color: skin.card,
            borderRadius: BorderRadius.circular(18)
                .copyWith(bottomLeft: const Radius.circular(4)),
          ),
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < 3; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: Transform.translate(
                      offset: Offset(
                        0,
                        -6 * max(0, sin((_c.value - i * .16) * 2 * pi)),
                      ),
                      child: HeartMark(
                        size: 15,
                        color: skin.accent,
                        face: skin.accent,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
