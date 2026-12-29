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

/// The name and picture somebody new gets: yours, or others for them alone.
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
    final identities = store.identityChats;
    final own = value == null;
    final now = value ?? (localId: '', name: profile.name, face: profile.face);
    // A photo is known to those who have it, so another name starts without.
    final face = now.face.contains('|') ? randomFace(_random) : now.face;

    Future<void> name() async {
      final v = await askText(
        context,
        'Name for this link',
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

    return Material(
      color: onPage ? skin.card : skin.page,
      shape: skin.kit.edge(skin, 22, raised: false),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: skin.rowNote),
            if (!own && !identities.containsKey(now))
              Text(
                'New identity',
                style: skin.rowNote.copyWith(color: skin.accent),
              ),
            if (identities.keys.any((i) => i.localId.isNotEmpty))
              TextButton.icon(
                icon: const Icon(Icons.switch_account_outlined, size: 18),
                label: const Text('Use a saved identity'),
                onPressed: () async {
                  final chosen = await showModalBottomSheet<SeenAs>(
                    context: context,
                    showDragHandle: true,
                    useSafeArea: true,
                    builder: (context) => SafeArea(
                      child: ListView(
                        shrinkWrap: true,
                        children: [
                          for (final entry in StoreScope.of(
                            context,
                          ).identityChats.entries)
                            if (entry.key.localId.isNotEmpty)
                              ListTile(
                                leading: skin.kit.picture(
                                  context,
                                  Person(entry.key.face, entry.key.name),
                                  36,
                                ),
                                title: Text(entry.key.name),
                                subtitle: Text(
                                  entry.value.isEmpty
                                      ? 'Pending invitation'
                                      : entry.value
                                            .map((c) => c.title)
                                            .join(', '),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onTap: () => Navigator.pop(context, entry.key),
                              ),
                        ],
                      ),
                    ),
                  );
                  if (chosen != null &&
                      context.mounted &&
                      store.identityChats.containsKey(chosen)) {
                    onChanged(chosen);
                  }
                },
              ),
            const SizedBox(height: 8),
            Row(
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
                      50,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(
                    button: true,
                    label: '${now.name}. Change the name for this link',
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: name,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(
                          children: [
                            Flexible(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  now.name,
                                  maxLines: 1,
                                  style: skin.rowTitle,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            CuteIcon(Cute.edit, size: 16, color: skin.muted),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                if (!own)
                  IconButton(
                    tooltip: 'Back to my own name',
                    onPressed: () => onChanged(null),
                    icon: Icon(Icons.undo_rounded, color: skin.muted),
                  ),
                IconButton(
                  tooltip: 'Surprise name and picture',
                  onPressed: roll,
                  icon: Icon(
                    Icons.casino_rounded,
                    size: 28,
                    color: skin.accent,
                  ),
                ),
              ],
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
