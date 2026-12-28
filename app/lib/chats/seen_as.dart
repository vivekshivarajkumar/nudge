import 'dart:math';

import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/identity.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../faces/face.dart';
import '../faces/face_picker.dart';
import '../looks/look_kit.dart';
import '../text/fun_names.dart';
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
    final skin = context.skin, profile = StoreScope.of(context).profile;
    final own = value == null;
    final now = value ?? (name: profile.name, face: profile.face);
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
      onChanged((name: cleanName(v), face: face));
    }

    Future<void> picture() async {
      final v = await pickFace(context, face, drawn: true);
      if (v != null) onChanged((name: now.name, face: v));
    }

    void roll() {
      Haptics.play(Haptic.tick);
      onChanged((name: funName(_random), face: randomFace(_random)));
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

/// Asks once more before something goes to somebody new. Null for no.
Future<({SeenAs? as})?> askSeenAs(
  BuildContext context, {
  required String title,
  required String note,
  required String button,
  String card = 'They will see you as',
}) => showModalBottomSheet<({SeenAs? as})>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (_) => _Ask(title, note, button, card),
);

class _Ask extends StatefulWidget {
  final String title, note, button, card;
  const _Ask(this.title, this.note, this.button, this.card);
  @override
  State<_Ask> createState() => _AskState();
}

class _AskState extends State<_Ask> {
  SeenAs? _as;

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
          SeenAsCard(_as, (v) => setState(() => _as = v), title: widget.card),
          const SizedBox(height: 16),
          BigButton(
            widget.button,
            onPressed: () => Navigator.pop(context, (as: _as)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Not now'),
          ),
        ],
      ),
    ),
  );
}
