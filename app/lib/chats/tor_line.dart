import 'package:flutter/material.dart';

import '../core/road.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/cute_icons.dart';
import 'set_up.dart';

/// Between your messages, where they begin to go through Tor, or stop. Only
/// this phone shows it: the friend is not told.
class TorLine extends StatelessWidget {
  final bool on;
  const TorLine({super.key, required this.on});

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Center(
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 10),
        padding: const EdgeInsets.fromLTRB(14, 9, 18, 9),
        decoration: BoxDecoration(
          color: skin.card,
          borderRadius: skin.round(26),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CuteIcon(
              Cute.shield,
              size: 26,
              color: on ? skin.guard : skin.muted,
              filled: on,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    on ? 'You are messaging through Tor' : 'Tor is off',
                    style: TextStyle(
                      color: skin.ink,
                      fontSize: 15.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    on
                        ? 'Your IP address is hidden'
                        : 'Your messages go directly again',
                    style: TextStyle(color: skin.muted, fontSize: 13.5),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// In the message box while "Hide my IP address" is on: red once Tor is there.
class TorShield extends StatelessWidget {
  const TorShield({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context), skin = context.skin;
    final there = Road.up && store.online && !Road.blocked;
    return Tooltip(
      message: 'Hide my IP address',
      child: InkResponse(
        radius: 22,
        onTap: () => toast(
          context,
          there
              ? 'Your messages go through Tor. Your IP address is hidden'
              : addressNote(store),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(0, 8, 8, 8),
          child: CuteIcon(
            Cute.shield,
            size: 23,
            color: there ? skin.guard : skin.muted,
            filled: there,
            semanticLabel: there ? 'Tor is on' : 'Connecting through Tor',
          ),
        ),
      ),
    );
  }
}
