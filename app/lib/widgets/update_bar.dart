import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/updates.dart';

/// An inline offer above the tabs. Downloads continue if it is dismissed.
class UpdateBar extends StatelessWidget {
  final Updates updates;
  const UpdateBar(this.updates, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: updates,
    builder: (context, _) {
      final offer = updates.offer;
      if (offer == null || updates.hidden) return const SizedBox.shrink();
      final skin = context.skin;
      final part = updates.part;
      final ready = updates.ready != null;
      final error = updates.problem;
      final title = part != null
          ? 'Downloading ${(100 * part).floor()}%'
          : ready
          ? 'Nudge ${offer.version} is ready'
          : 'Nudge ${offer.version} is here';
      final note = error ?? (ready ? '' : offer.notes.trim());
      final action = FilledButton(
        onPressed: ready ? updates.install : updates.download,
        style: FilledButton.styleFrom(
          backgroundColor: skin.strong,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
        child: Text(
          ready
              ? 'Install'
              : error == null
              ? 'Update'
              : 'Retry',
        ),
      );
      return Container(
        margin: const EdgeInsets.fromLTRB(16, 6, 16, 10),
        padding: const EdgeInsets.fromLTRB(16, 8, 2, 8),
        decoration: BoxDecoration(
          color: skin.card,
          border: Border.all(color: skin.ink.withValues(alpha: .09)),
          borderRadius: BorderRadius.circular(18),
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final stack =
                box.maxWidth < 285 ||
                MediaQuery.textScalerOf(context).scale(15) > 18;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            style: TextStyle(
                              color: skin.ink,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          if (part != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: LinearProgressIndicator(
                                value: part,
                                color: skin.accent,
                                backgroundColor: skin.ink.withValues(alpha: .1),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            )
                          else if (note.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Text(
                                note,
                                maxLines: error == null ? 2 : 4,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: skin.muted,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (!stack && part == null) ...[
                      const SizedBox(width: 10),
                      action,
                    ],
                    IconButton(
                      tooltip: 'Not now',
                      onPressed: updates.hide,
                      icon: Icon(
                        Icons.close_rounded,
                        size: 19,
                        color: skin.muted,
                      ),
                    ),
                  ],
                ),
                if (stack && part == null) action,
              ],
            );
          },
        ),
      );
    },
  );
}
