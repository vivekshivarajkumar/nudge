import 'package:flutter/material.dart';

import '../core/phone.dart';
import '../core/road.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/tor.dart';
import '../looks/look_kit.dart';
import '../widgets/cute_icons.dart';

/// What "Hide my IP address" is doing right now.
String addressNote(Store store) => !store.profile.hideAddress
    ? 'Uses Tor. Slower, and may need more battery'
    : Road.blocked
    ? 'Tor could not start, so you are offline. Turn this off to go directly'
    : Road.stuck
    ? 'Tor cannot get through here. Turn this off to go directly'
    : Road.up && store.online
    ? 'On. The server does not see it'
    : 'Connecting through Tor';

/// One of the rows under the chats: Tor, identities, invite. The same mark,
/// height and end for each, so that the three read as one set. Build it
/// inside the look's row, with the row's own context.
class UnderRow extends StatelessWidget {
  /// Inside the mark. The look draws its own when there is none.
  final Widget? icon;
  final Widget title, end;
  final VoidCallback onTap;
  const UnderRow({
    super.key,
    this.icon,
    required this.title,
    required this.end,
    required this.onTap,
  });

  /// As wide as a friend's picture, so that the titles line up with names.
  static const lead = 54.0;

  /// What is at the end is centred in this, whatever its size.
  static const endWidth = 60.0;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      child: Row(
        children: [
          SizedBox(
            width: lead,
            child: Center(
              child: context.skin.kit.inviteMark(context, 42, icon: icon),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(child: title),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(
              minWidth: endWidth,
              minHeight: 44,
            ),
            child: Center(widthFactor: 1, heightFactor: 1, child: end),
          ),
        ],
      ),
    ),
  );
}

/// A thin line between the chats and the rows under them.
class UnderLine extends StatelessWidget {
  const UnderLine({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
    child: Divider(
      height: 1,
      thickness: 1,
      color: context.skin.ink.withValues(alpha: .08),
    ),
  );
}

/// The first row under the chats, lined up with the two after it.
class AddressRow extends StatelessWidget {
  const AddressRow({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context), on = store.profile.hideAddress;
    if (!Tor.here && !on) return const SizedBox.shrink();
    return context.skin.kit.row(
      context,
      index: -1,
      last: false,
      // In the colours of the row, which may differ from the page's.
      child: Builder(
        builder: (row) {
          final skin = row.skin;
          return MergeSemantics(
            child: Semantics(
              toggled: on,
              hint: addressNote(store),
              child: UnderRow(
                onTap: () => store.hideAddress(!on),
                icon: CuteIcon(
                  Cute.shield,
                  size: 23,
                  color: on ? skin.guard : skin.accent,
                  filled: on,
                ),
                title: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    'Hide my IP through Tor',
                    style: skin.rowTitle,
                    maxLines: 1,
                  ),
                ),
                end: ExcludeSemantics(
                  child: IgnorePointer(child: skin.kit.toggle(row, on: on)),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Switches worth turning on, in the chat list. Each goes once it is on, or
/// when it is swiped away. All of them stay in Profile.
class SetUpCard extends StatefulWidget {
  const SetUpCard({super.key});
  @override
  State<SetUpCard> createState() => _SetUpCardState();
}

class _SetUpCardState extends State<SetUpCard> with WidgetsBindingObserver {
  /// Whether Android lets Nudge run while the phone sleeps. Null until known,
  /// so that nothing flashes by first.
  bool? _onTime;

  /// Just switched on: stays for a moment, so that one sees it happen.
  var _justOn = false;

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

  static void _swiped(Store store, String id, bool yes) => store.saveProfile(
    (p) => p.swiped = yes ? {...p.swiped, id} : ({...p.swiped}..remove(id)),
  );

  Future<void> _seen(Store store, bool on) async {
    setState(() => _justOn = on);
    _swiped(store, 'seen', on);
    store.saveProfile((p) => p.shareSeen = on);
    await Future.delayed(const Duration(milliseconds: 900));
    if (mounted) setState(() => _justOn = false);
  }

  void _swipe(Store store, String id) {
    _swiped(store, id, true);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: const Text('You can still change this in Profile'),
          persist: false,
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => _swiped(store, id, false),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context), skin = context.skin;
    final p = store.profile;
    Widget row(
      String id,
      Widget icon,
      String title,
      String note,
      bool on,
      ValueChanged<bool> set,
    ) => Semantics(
      key: ValueKey(id),
      onDismiss: () => _swipe(store, id),
      child: Dismissible(
        key: ValueKey(id),
        onDismissed: (_) => _swipe(store, id),
        child: ToggleRow(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          leading: icon,
          title: Text(title, style: skin.rowTitle),
          subtitle: Text(note, style: skin.rowNote),
          value: on,
          onChanged: set,
        ),
      ),
    );
    final rows = [
      if (_justOn || !p.shareSeen && !p.swiped.contains('seen'))
        row(
          'seen',
          CuteIcon(Cute.seen, color: skin.accent),
          'Read receipts',
          'Let senders know when you read messages',
          p.shareSeen,
          (v) => _seen(store, v),
        ),
      if (_onTime == false && !p.swiped.contains('time'))
        row(
          'time',
          Icon(Icons.battery_saver_rounded, color: skin.accent),
          'Get nudges on time',
          'Turns off battery optimization for Nudge',
          false,
          // Goes by itself once Android says yes.
          (_) => Phone.askBatteryFree(),
        ),
    ];
    return AnimatedSize(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: _onTime == null || rows.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Material(
                color: skin.card,
                shape: skin.kit.edge(skin, 24, raised: false),
                clipBehavior: Clip.antiAlias,
                child: Column(children: rows),
              ),
            ),
    );
  }
}
