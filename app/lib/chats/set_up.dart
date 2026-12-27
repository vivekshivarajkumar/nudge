import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/phone.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../looks/look_kit.dart';
import '../widgets/nudge_orb.dart';

/// One setting that changes how Nudge feels, above the invite in the chat
/// list. An answer brings the next one. Answered or swiped away, it never
/// comes back. All of them stay in Profile.
class SetUpCard extends StatefulWidget {
  const SetUpCard({super.key});
  @override
  State<SetUpCard> createState() => _SetUpCardState();
}

typedef _Step = ({
  String id,
  String title,
  String note,
  bool on,
  ValueChanged<bool> set,
  Orb orb,
  OrbMood mood,
});

class _SetUpCardState extends State<SetUpCard> with WidgetsBindingObserver {
  /// Whether Android lets Nudge run while the phone sleeps. Null until known,
  /// so that no other card flashes by first.
  bool? _onTime;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _look();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// Android asks on a screen of its own.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _look();
  }

  Future<void> _look() async {
    final free = await Phone.batteryFree;
    if (mounted && free != _onTime) setState(() => _onTime = free);
  }

  void _done(Store store, String id) =>
      store.saveProfile((p) => p.swiped = {...p.swiped, id});

  void _answer(Store store, _Step step, bool on) {
    if (step.id == 'time') {
      // Goes by itself once Android says yes.
      on ? Phone.askBatteryFree() : _done(store, step.id);
      return;
    }
    if (step.on != on) step.set(on);
    _done(store, step.id);
  }

  void _swipe(Store store, String id) {
    _done(store, id);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('You can still change this in Profile'),
          persist: false,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () =>
                store.saveProfile((p) => p.swiped = {...p.swiped}..remove(id)),
          ),
        ),
      );
  }

  _Step? _next(Store store) {
    final p = store.profile;
    final List<_Step> steps = [
      if (_onTime == false)
        (
          id: 'time',
          title: 'Get nudges on time?',
          note: 'Let them reach you even while your phone sleeps.',
          on: false,
          set: (_) {},
          orb: Orb.blue,
          mood: OrbMood.sleepy,
        ),
      (
        id: 'seen',
        title: 'Show seen, typing and online?',
        note: 'You see theirs, and they see yours.',
        on: p.shareSeen,
        set: (v) => store.saveProfile((p) => p.shareSeen = v),
        orb: Orb.aqua,
        mood: OrbMood.wink,
      ),
      (
        id: 'sounds',
        title: 'Hear your nudges?',
        note: 'A little sound for nudges and new messages.',
        on: p.sounds,
        set: (v) => store.saveProfile((p) => p.sounds = v),
        orb: Orb.sunset,
        mood: OrbMood.laugh,
      ),
      (
        id: 'vibration',
        title: 'Feel your nudges?',
        note: 'Your phone buzzes when somebody nudges you.',
        on: p.vibration,
        set: (v) {
          store.saveProfile((p) => p.vibration = v);
          if (v) Haptics.play(Haptic.tap);
        },
        orb: Orb.mint,
        mood: OrbMood.surprised,
      ),
      (
        id: 'hidden',
        title: 'Ring for hidden chats?',
        note: 'You hear that something came, never from whom.',
        on: p.ringForHidden,
        set: (v) => store.saveProfile((p) => p.ringForHidden = v),
        orb: Orb.blue,
        mood: OrbMood.wink,
      ),
    ];
    return steps.where((s) => !p.swiped.contains(s.id)).firstOrNull;
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context), skin = context.skin;
    final step = _onTime == null ? null : _next(store);
    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: step == null
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Semantics(
                onDismiss: () => _swipe(store, step.id),
                child: Dismissible(
                  key: ValueKey(step.id),
                  onDismissed: (_) => _swipe(store, step.id),
                  child: Material(
                    color: skin.card,
                    shape: skin.kit.edge(skin, 24, raised: false),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 16, 14, 12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              LookFigure(
                                size: 58,
                                orb: step.orb,
                                mood: step.mood,
                                gaze: 1,
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(step.title, style: skin.rowTitle),
                                    const SizedBox(height: 2),
                                    Text(step.note, style: skin.rowNote),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: TextButton(
                                  onPressed: () => _answer(store, step, false),
                                  child: Text(step.on ? 'Turn off' : 'Not now'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: FilledButton(
                                  onPressed: () => _answer(store, step, true),
                                  child: Text(step.on ? 'Keep on' : 'Turn on'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
