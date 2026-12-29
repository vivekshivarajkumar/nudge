import 'dart:math';

import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/identity.dart';
import '../core/road.dart';
import '../core/protocol.dart' show newId;
import '../core/store.dart';
import '../core/theme.dart';
import '../faces/face.dart';
import '../faces/face_picker.dart';
import '../looks/look_kit.dart';
import '../widgets/common.dart';
import '../widgets/cute_icons.dart';

/// Preview what the other person will see. The choices are local to this phone.
class SeenAsCard extends StatelessWidget {
  final SeenAs? value;
  final ValueChanged<SeenAs?> onChanged;
  final String title;

  /// On a page. A sheet has the colour of a card itself.
  final bool onPage;
  const SeenAsCard(
    this.value,
    this.onChanged, {
    super.key,
    this.title = 'They will see you as',
    this.onPage = false,
  });

  static final _random = Random.secure();

  @override
  Widget build(BuildContext context) {
    final skin = context.skin, store = StoreScope.of(context);
    final profile = store.profile;
    final own = value == null;
    final now = value ?? (localId: '', name: profile.name, face: profile.face);
    final saved = !own && store.identityChats.containsKey(now);
    // A photo is known to those who have it, so another name starts without.
    final face = now.face.contains('|') ? randomFace(_random) : now.face;

    Future<void> name() async {
      final v = await askText(
        context,
        'Name for a new identity',
        initial: now.name,
        max: maxName,
      );
      if (v == null || cleanName(v) == now.name) return;
      onChanged((localId: newId(), name: cleanName(v), face: face));
    }

    Future<void> picture() async {
      final v = await pickFace(context, face, drawn: true);
      if (v != null) onChanged((localId: newId(), name: now.name, face: v));
    }

    void roll() {
      Haptics.play(Haptic.tick);
      onChanged(store.randomIdentity(_random, current: value));
    }

    Future<void> chooseSaved() async {
      final chosen = await showModalBottomSheet<SeenAs>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        builder: (context) {
          final aliases = StoreScope.of(context).identityChats.entries
              .where((entry) => entry.key.localId.isNotEmpty);
          return SafeArea(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.only(bottom: 12),
              children: [
                Text(
                  'Choose an identity',
                  textAlign: TextAlign.center,
                  style: skin.kit.heading(skin, 22).copyWith(color: skin.ink),
                ),
                const SizedBox(height: 8),
                if (aliases.isEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
                    child: Text(
                      'No other identities yet. Tap the dice or the pencil to create one for your next invite.',
                      style: skin.rowNote,
                      textAlign: TextAlign.center,
                    ),
                  ),
                for (final entry in aliases)
                  ListTile(
                    leading: skin.kit.picture(
                      context,
                      Person(entry.key.face, entry.key.name),
                      42,
                    ),
                    title: Text(entry.key.name, style: skin.rowTitle),
                    subtitle: Text(
                      entry.value.isEmpty
                          ? 'Pending invitation'
                          : entry.value.map((c) => c.title).join(', '),
                      style: skin.rowNote,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: entry.key == value
                        ? Icon(Icons.check_circle, color: skin.accent)
                        : null,
                    onTap: () => Navigator.pop(context, entry.key),
                  ),
              ],
            ),
          );
        },
      );
      if (chosen != null &&
          context.mounted &&
          store.identityChats.containsKey(chosen)) {
        onChanged(chosen);
      }
    }

    Widget choice(
      String label,
      IconData icon,
      VoidCallback onTap, {
      bool selected = false,
      required String hint,
      required int flex,
    }) {
      final color = selected ? skin.accent : skin.ink;
      return Expanded(
        flex: flex,
        child: Semantics(
          button: true,
          selected: selected,
          child: Tooltip(
            message: hint,
            child: Material(
              color: selected
                  ? skin.accent.withValues(alpha: .13)
                  : Colors.transparent,
              borderRadius: skin.round(14),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 9,
                    horizontal: 2,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, color: color, size: 22),
                      const SizedBox(height: 4),
                      Text(
                        label,
                        textAlign: TextAlign.center,
                        style: skin.rowNote.copyWith(
                          fontSize: 13,
                          color: color,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                        ),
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

    return Material(
      color: onPage ? skin.card : skin.page,
      shape: skin.kit.edge(skin, 22, raised: false),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
        child: Column(
          children: [
            Text(title, style: skin.rowNote, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Semantics(
                  button: true,
                  label: 'Change the picture for this link',
                  excludeSemantics: true,
                  child: GestureDetector(
                    onTap: picture,
                    child: skin.kit.picture(
                      context,
                      Person(now.face, now.name),
                      48,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Semantics(
                    button: true,
                    label: '${now.name}. Change the name for this link',
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: name,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(now.name, style: skin.rowTitle),
                            ),
                            const SizedBox(width: 6),
                            CuteIcon(Cute.edit, size: 16, color: skin.muted),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                choice(
                  'Default',
                  Icons.person_outline_rounded,
                  () => onChanged(null),
                  flex: 24,
                  selected: own,
                  hint: own
                      ? 'Using your default name and picture'
                      : 'Back to my own name',
                ),
                choice(
                  'My identity',
                  Icons.switch_account_outlined,
                  chooseSaved,
                  flex: 32,
                  selected: saved,
                  hint: 'Choose an existing identity',
                ),
                choice(
                  'New random identity',
                  Icons.casino_rounded,
                  roll,
                  flex: 44,
                  hint: 'Surprise name and picture',
                ),
              ],
            ),
            if (!own && !saved)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'New identity',
                  textAlign: TextAlign.center,
                  style: skin.rowNote,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

typedef SeenAsChoice = ({SeenAs? as, Invite? invite});

/// Asks once more before something goes to somebody new. Null for no.
Future<SeenAsChoice?> askSeenAs(
  BuildContext context, {
  required String title,
  required String note,
  required String button,
  String card = 'They will see you as',
  bool createLink = false,
}) => showModalBottomSheet<SeenAsChoice>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _Ask(title, note, button, card, createLink),
);

class _Ask extends StatefulWidget {
  final String title, note, button, card;
  final bool createLink;
  const _Ask(this.title, this.note, this.button, this.card, this.createLink);
  @override
  State<_Ask> createState() => _AskState();
}

class _AskState extends State<_Ask> {
  SeenAs? _as;
  var _creating = false, _failed = false;

  Future<void> _confirm() async {
    if (_creating) return;
    Invite? invite;
    if (widget.createLink) {
      setState(() {
        _creating = true;
        _failed = false;
      });
      try {
        final route = ModalRoute.of(context);
        invite = await StoreScope.read(context).newInvite(
          as: _as,
          cancelled: () => !mounted || route?.isCurrent != true,
        );
      } on Exception {
        // Show the same retry action as an offline relay.
      }
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (invite == null) {
        setState(() {
          _creating = false;
          _failed = true;
        });
        return;
      }
    }
    Navigator.pop<SeenAsChoice>(context, (as: _as, invite: invite));
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(
            widget.note,
            textAlign: TextAlign.center,
            style: TextStyle(color: context.skin.muted, fontSize: 15),
          ),
          const SizedBox(height: 16),
          IgnorePointer(
            ignoring: _creating,
            child: SeenAsCard(
              _as,
              (v) => setState(() => _as = v),
              title: widget.card,
            ),
          ),
          const SizedBox(height: 16),
          if (_failed)
            Text(
              StoreScope.of(context).profile.hideAddress && !Road.up
                  ? 'Tor couldn’t connect yet. Try again when it’s connected.'
                  : 'Couldn’t create a link. Check your connection and try again.',
              textAlign: TextAlign.center,
            ),
          if (_creating)
            LinkProgress(
              waitingForTor:
                  StoreScope.of(context).profile.hideAddress && !Road.up,
            )
          else
            BigButton(widget.button, onPressed: _confirm),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(_creating ? 'Cancel' : 'Not now'),
          ),
        ],
      ),
    ),
  );
}

class LinkProgress extends StatelessWidget {
  final bool waitingForTor;
  const LinkProgress({super.key, this.waitingForTor = false});

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: SizedBox(
      height: 54,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              waitingForTor ? 'Connecting through Tor…' : 'Creating link…',
              style: context.skin.rowTitle,
            ),
          ),
        ],
      ),
    ),
  );
}
