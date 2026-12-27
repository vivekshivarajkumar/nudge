import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../chats/chats_screen.dart';
import '../chats/theme_art.dart' show SymbolPainter;
import '../core/haptics.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../home.dart';
import '../main.dart' show ClearBars;
import 'all_looks.dart';
import 'look_kit.dart';
import 'look_swipe.dart';

/// The screen shrinks to a card and the other looks lie beside it: swipe, and
/// tap the one you want. Every card is the real Chats screen with your chats.
Future<void> showLooks(BuildContext context) =>
    Navigator.of(context).push<void>(
      PageRouteBuilder(
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        pageBuilder: (_, _, _) => const LookChooser(),
      ),
    );

class LookChooser extends StatefulWidget {
  const LookChooser({super.key});

  @override
  State<LookChooser> createState() => _LookChooserState();
}

class _LookChooserState extends State<LookChooser>
    with TickerProviderStateMixin, LookSwipe {
  late final _store = StoreScope.read(context);
  late final int _was = allLooks.indexOf(_store.kit);
  late var _look = _store.look;

  @override
  int get firstLook => _was;

  /// 0 fills the screen, 1 is a card.
  late final _small = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  final _cards = <String, Widget>{};
  var _leaving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_small.value == 0 && !_leaving) {
      still ? _small.value = 1 : _small.forward();
    }
  }

  @override
  void dispose() {
    _small.dispose();
    super.dispose();
  }

  /// Back to the full screen: in the look in the middle, or the old one.
  Future<void> _leave({required bool use}) async {
    if (_leaving) return;
    setState(() => _leaving = true);
    if (use) {
      Haptics.play(Haptic.tap);
      final kit = allLooks[near];
      _store.saveProfile((p) {
        p.style = kit.id;
        if (kit.colours.isNotEmpty) p.look = looks.indexOf(_look);
      });
      go(near);
    } else {
      if (_look != _store.look) setState(() => _paint(_store.look));
      await go(_was);
    }
    if (!mounted) return;
    if (!still) await _small.reverse();
    if (mounted) Navigator.of(context).pop();
  }

  void _paint(Look look) {
    _look = look;
    for (final k in allLooks.where((k) => k.colours.isNotEmpty)) {
      _cards.remove(k.id);
    }
  }

  Widget _card(LookKit kit) => _cards[kit.id] ??= RepaintBoundary(
    child: Theme(
      data: buildTheme(kit.skin(_look)),
      child: TickerMode(
        enabled: false,
        child: IgnorePointer(
          child: ExcludeSemantics(
            child: HomeFrame(
              on: 0,
              unread: _store.visibleChats.where((c) => c.unread > 0).length,
              onTab: (_) {},
              body: ChatsScreen(dropped: ValueNotifier(false)),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final safe = MediaQuery.paddingOf(context);
    final kit = allLooks[near];
    final ink = kit.room.computeLuminance() > .4
        ? const Color(0xFF111111)
        : Colors.white;
    final top = safe.top + 64, bottom = safe.bottom + 148;
    final scale = min(.64, (size.height - top - bottom) / size.height);
    // Card to card, small. Full size, they are a whole screen apart.
    final step = size.width * scale + 16;
    final drop = (top - bottom) / 2;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _leave(use: false);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value:
            (ink == Colors.white
                    ? SystemUiOverlayStyle.light
                    : SystemUiOverlayStyle.dark)
                .clear,
        child: AnimatedBuilder(
          animation: Listenable.merge([at, _small]),
          builder: (context, _) {
            final t = Curves.easeInOutCubic.transform(_small.value);
            return Material(
              color: mixed((k) => k.room),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Semantics(
                    container: true,
                    button: true,
                    label: 'Use ${kit.name}',
                    value: '${near + 1} of ${allLooks.length}',
                    increasedValue: near == allLooks.length - 1
                        ? null
                        : allLooks[near + 1].name,
                    decreasedValue: near == 0 ? null : allLooks[near - 1].name,
                    onIncrease: near == allLooks.length - 1
                        ? null
                        : () => go(near + 1),
                    onDecrease: near == 0 ? null : () => go(near - 1),
                    onTap: () => _leave(use: true),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      excludeFromSemantics: true,
                      onHorizontalDragStart: (_) => at.stop(),
                      onHorizontalDragUpdate: _leaving
                          ? null
                          : (d) => drag(d, step),
                      onHorizontalDragEnd: _leaving
                          ? null
                          : (d) => dragged(d, step),
                      onTapUp: (d) {
                        if (_leaving) return;
                        final off = d.localPosition.dx - size.width / 2;
                        off.abs() <= size.width * scale / 2
                            ? _leave(use: true)
                            : go(near + off.sign.toInt());
                      },
                      child: Stack(
                        fit: StackFit.expand,
                        clipBehavior: Clip.none,
                        children: [
                          for (final (i, k) in allLooks.indexed)
                            if ((at.value - i).abs() < 1.7)
                              Transform(
                                key: ValueKey(k.id),
                                alignment: Alignment.center,
                                transform:
                                    Matrix4.translationValues(
                                      (i - at.value) *
                                          (size.width +
                                              (step - size.width) * t),
                                      drop * t,
                                      0,
                                    )..scaleByDouble(
                                      1 + (scale - 1) * t,
                                      1 + (scale - 1) * t,
                                      1,
                                      1,
                                    ),
                                child: Opacity(
                                  opacity:
                                      1 -
                                      .4 * t * (at.value - i).abs().clamp(0, 1),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(44 * t),
                                    child: _card(k),
                                  ),
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    top: safe.top + 6,
                    child: IgnorePointer(
                      ignoring: _leaving,
                      child: Opacity(opacity: t, child: _groups(kit, ink)),
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: safe.bottom + 14,
                    height: 122,
                    child: IgnorePointer(
                      ignoring: _leaving,
                      child: Opacity(opacity: t, child: _below(kit, ink)),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  /// Who a look is for. A tap goes to the first one for them.
  Widget _groups(LookKit kit, Color ink) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(width: 8),
        for (final g in LookGroup.values)
          if (allLooks.any((k) => k.group == g))
            Semantics(
              button: true,
              selected: g == kit.group,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => go(allLooks.indexWhere((k) => k.group == g)),
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Container(
                    padding: const EdgeInsets.only(bottom: 5),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: g == kit.group ? ink : Colors.transparent,
                          width: 2,
                        ),
                      ),
                    ),
                    child: Text(
                      g.label,
                      style: TextStyle(
                        color: ink.withValues(alpha: g == kit.group ? 1 : .75),
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        const SizedBox(width: 8),
      ],
    ),
  );

  Widget _below(LookKit kit, Color ink) {
    final here = allLooks.where((k) => k.group == kit.group).toList();
    return Column(
      children: [
        ExcludeSemantics(
          child: SizedBox(
            height: 38,
            child: FittedBox(
              child: Text(kit.name, style: kit.nameStyle.copyWith(color: ink)),
            ),
          ),
        ),
        const SizedBox(height: 8),
        ExcludeSemantics(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (here.length > 1)
                for (final k in here)
                  Container(
                    width: 7,
                    height: 7,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: ink.withValues(alpha: k == kit ? 1 : .4),
                      shape: BoxShape.circle,
                    ),
                  ),
            ],
          ),
        ),
        const Spacer(),
        if (kit.colours.isNotEmpty)
          SizedBox(
            height: 48,
            child: _Colours(kit.colours, _look, (look) {
              Haptics.play(Haptic.tick);
              setState(() => _paint(look));
            }),
          )
        else
          Text(
            'Tap the card to use it',
            style: TextStyle(color: ink.withValues(alpha: .85), fontSize: 14.5),
          ),
      ],
    );
  }
}

/// The colours inside one look.
class _Colours extends StatelessWidget {
  final List<Look> all;
  final Look on;
  final ValueChanged<Look> onPick;
  const _Colours(this.all, this.on, this.onPick);

  @override
  Widget build(BuildContext context) => Center(
    child: ListView(
      scrollDirection: Axis.horizontal,
      shrinkWrap: true,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children: [
        for (final look in all)
          Semantics(
            button: true,
            selected: look == on,
            label: look.name,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onPick(look),
              child: SizedBox.square(
                dimension: 48,
                child: Center(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: look == on ? 42 : 34,
                    height: look == on ? 42 : 34,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: look.page,
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(
                          alpha: look == on ? 1 : .55,
                        ),
                        width: look == on ? 2.5 : 1.5,
                      ),
                    ),
                    child: CustomPaint(painter: SymbolPainter(look, faint: 1)),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
