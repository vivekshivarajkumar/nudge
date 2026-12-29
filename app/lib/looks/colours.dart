import 'package:flutter/material.dart';

import '../chats/theme_art.dart' show SymbolPainter;
import '../core/haptics.dart';
import '../core/store.dart';
import '../core/theme.dart';

/// The button beside "New group": a dot of many colours. It opens
/// [ColourSheet], where a tap changes the app at once.
class ColourButton extends StatelessWidget {
  final List<Look> all;
  const ColourButton(this.all, {super.key});

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final some = [for (final look in all.take(7)) look.page.first];
    return IconButton(
      tooltip: 'Colours',
      style: skin.kit.headerButton(skin),
      onPressed: () {
        Haptics.play(Haptic.tick);
        showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          useSafeArea: true,
          isScrollControlled: true,
          builder: (_) => ColourSheet(all),
        );
      },
      icon: SizedBox.square(
        dimension: 24,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: SweepGradient(colors: [...some, some.first]),
            border: Border.all(color: skin.kit.headerInk(skin), width: 2),
          ),
        ),
      ),
    );
  }
}

/// Every colour of the look, with its name. The sheet stays open, so that the
/// app behind it can be seen changing.
class ColourSheet extends StatelessWidget {
  final List<Look> all;
  const ColourSheet(this.all, {super.key});

  void _pick(BuildContext context, Look look) {
    Haptics.play(Haptic.tick);
    StoreScope.read(context).saveProfile((p) => p.look = looks.indexOf(look));
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin, on = StoreScope.of(context).look;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Colours',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 4,
              runSpacing: 12,
              children: [
                for (final look in all)
                  Semantics(
                    button: true,
                    selected: look == on,
                    label: look.name,
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _pick(context, look),
                      child: SizedBox(
                        width: 76,
                        child: Column(
                          children: [
                            _dot(look, look == on, skin.ink),
                            const SizedBox(height: 6),
                            Text(
                              look.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: skin.rowNote.copyWith(
                                fontWeight: look == on ? FontWeight.w800 : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _dot(Look look, bool on, Color ink) => AnimatedContainer(
    duration: const Duration(milliseconds: 160),
    width: 52,
    height: 52,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: look.page,
      ),
      border: Border.all(
        color: on ? ink : Colors.white.withValues(alpha: .55),
        width: on ? 3 : 1.5,
      ),
    ),
    child: CustomPaint(painter: SymbolPainter(look, faint: 1)),
  );
}
