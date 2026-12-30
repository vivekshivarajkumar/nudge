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
import 'edit_identity.dart';

/// Preview what the other person will see. The choices are local to this phone.
class SeenAsCard extends StatefulWidget {
  final SeenAs? value;
  final ValueChanged<SeenAs?> onChanged;
  final String title;

  /// On a page. A sheet has the colour of a card itself.
  final bool onPage;
  const SeenAsCard(
    this.value,
    this.onChanged, {
    super.key,
    this.title = 'They’ll see you as',
    this.onPage = false,
  });

  @override
  State<SeenAsCard> createState() => _SeenAsCardState();
}

class _SeenAsCardState extends State<SeenAsCard> {
  static final _random = Random.secure();
  bool _open = false;
  String? _rolledId;

  void _select(SeenAs? person, {bool rolled = false}) {
    setState(() {
      _open = false;
      _rolledId = rolled ? person?.localId : null;
    });
    widget.onChanged(person);
  }

  Future<void> _edit(SeenAs person) async {
    final updated = await editIdentity(context, person);
    if (updated != null && mounted) {
      _select(updated.localId.isEmpty ? null : updated);
    }
  }

  void _roll() {
    Haptics.play(Haptic.tick);
    final store = StoreScope.read(context);
    _select(store.randomIdentity(_random, current: widget.value), rolled: true);
  }

  // Unsaved choices start a new identity for this invitation.
  // Never carry a personal photo over to a new identity.
  String _drawing(SeenAs person) =>
      person.face.contains('|') ? randomFace(_random) : person.face;

  Future<void> _name(SeenAs now) async {
    final v = await askText(
      context,
      'Name for a new identity',
      initial: now.name,
      max: maxName,
    );
    if (!mounted || v == null || cleanName(v) == now.name) return;
    _select((localId: newId(), name: cleanName(v), face: _drawing(now)));
  }

  Future<void> _picture(SeenAs now) async {
    final v = await pickFace(context, _drawing(now), drawn: true);
    if (!mounted || v == null) return;
    _select((localId: newId(), name: now.name, face: v));
  }

  Widget _preview(SeenAs now) {
    final skin = context.skin;
    final saved = StoreScope.read(context).identityChats.containsKey(now);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(14, 5, 7, 5),
      child: Row(
        children: [
          Semantics(
            button: true,
            label: 'Change the picture for this link',
            excludeSemantics: true,
            child: GestureDetector(
              onTap: () => saved ? _edit(now) : _picture(now),
              child: skin.kit.picture(context, Person(now.face, now.name), 42),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Semantics(
              button: true,
              label: '${now.name}. Change the name for this link',
              excludeSemantics: true,
              child: InkWell(
                onTap: () => saved ? _edit(now) : _name(now),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    now.name,
                    style: skin.rowTitle.copyWith(fontSize: 17),
                  ),
                ),
              ),
            ),
          ),
          if (saved)
            TextButton(onPressed: () => _edit(now), child: const Text('Edit')),
          if (_rolledId == now.localId)
            IconButton(
              tooltip: 'Roll again',
              onPressed: _roll,
              icon: Icon(Icons.casino_rounded, color: skin.accent),
            ),
          IconButton(
            tooltip: 'Choose identity',
            onPressed: () {
              FocusScope.of(context).unfocus();
              setState(() => _open = true);
            },
            icon: Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: skin.accent.withValues(alpha: .10),
              ),
              child: saved
                  ? Icon(Icons.expand_more_rounded, color: skin.accent)
                  : CuteIcon(Cute.edit, size: 18, color: skin.accent),
            ),
          ),
        ],
      ),
    );
  }

  Widget _choices(Store store, SeenAs profile, SeenAs now) {
    final skin = context.skin;
    final chats = store.identityChats;
    // Keep the current choice on top even before a new name has been used.
    final others = [
      if (now.localId.isNotEmpty) profile,
      for (final p in chats.keys)
        if (p.localId.isNotEmpty && p.localId != now.localId) p,
    ];
    final names = <String>{}, duplicates = <String>{};
    for (final p in [now, ...others]) {
      if (!names.add(p.name)) duplicates.add(p.name);
    }

    Widget row(SeenAs person, {bool selected = false}) {
      final uses = chats[person];
      // Only show contact names when needed to tell namesakes apart.
      final String? detail;
      if (person.localId.isEmpty) {
        detail = duplicates.contains(person.name) ? 'Default' : null;
      } else if (uses != null && uses.isEmpty) {
        detail = 'Pending invitation';
      } else if (duplicates.contains(person.name)) {
        detail = uses == null
            ? 'New identity'
            : uses.map((c) => c.title).join(', ');
      } else {
        detail = null;
      }
      return Semantics(
        selected: selected,
        button: true,
        child: InkWell(
          onTap: () {
            if (selected) {
              setState(() => _open = false);
            } else {
              _select(person.localId.isEmpty ? null : person);
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                skin.kit.picture(context, Person(person.face, person.name), 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        person.name,
                        style: skin.rowTitle.copyWith(fontSize: 17),
                      ),
                      if (detail != null)
                        Text(
                          detail,
                          style: skin.rowNote,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
                if (selected && (uses != null || person.localId.isEmpty))
                  IconButton(
                    tooltip: 'Edit identity',
                    icon: Icon(Icons.edit_outlined, color: skin.accent),
                    onPressed: () => _edit(person),
                  ),
                if (selected)
                  Icon(Icons.check_circle_rounded, color: skin.accent),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        row(now, selected: true),
        if (others.isNotEmpty)
          ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: min(232.0, MediaQuery.sizeOf(context).height * .25),
            ),
            child: ListView.builder(
              primary: false,
              shrinkWrap: true,
              padding: EdgeInsets.zero,
              itemCount: others.length,
              itemBuilder: (_, i) => row(others[i]),
            ),
          ),
        const SizedBox(height: 3),
        Divider(
          height: 1,
          indent: 16,
          endIndent: 16,
          color: skin.ink.withValues(alpha: .08),
        ),
        InkWell(
          onTap: _roll,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
            child: Row(
              children: [
                Container(
                  height: 42,
                  width: 42,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: skin.accent.withValues(alpha: .1),
                  ),
                  child: Icon(
                    Icons.casino_rounded,
                    color: skin.accent,
                    size: 23,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'New random identity',
                    style: skin.rowTitle.copyWith(
                      fontSize: 16,
                      color: skin.accent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin, store = StoreScope.of(context);
    final profile = (
      localId: '',
      name: store.profile.name,
      face: store.profile.face,
    );
    final now = widget.value ?? profile;
    return Material(
      color: widget.onPage ? skin.card : skin.page,
      shape: skin.kit.edge(skin, 22, raised: false),
      clipBehavior: Clip.antiAlias,
      child: AnimatedSize(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Text(
                  widget.title,
                  style: skin.rowNote.copyWith(fontSize: 14),
                ),
              ),
              const SizedBox(height: 4),
              if (_open) _choices(store, profile, now) else _preview(now),
            ],
          ),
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
  String card = 'They’ll see you as',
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
