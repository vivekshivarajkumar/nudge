import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Three little dots that hop while your friend is typing.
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
            borderRadius: context.skin
                .round(18)
                .copyWith(bottomLeft: Radius.circular(skin.kit.corner(4))),
          ),
          child: skin.kit.typing(context, _c),
        ),
      ),
    );
  }
}
