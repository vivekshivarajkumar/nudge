import 'dart:math';

import 'package:flutter/material.dart';

import '../core/identity.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../looks/look_kit.dart';

typedef IdentityChats = ({SeenAs person, List<Chat> chats});

/// Only include identities in the visible list. Keep two namesakes separate
/// and preserve the list's pinned and recent order within each identity.
Map<String, IdentityChats> chatIdentities(Store store, List<Chat> visible) {
  final groups = <String, IdentityChats>{};
  for (final chat in visible) {
    final person = store.displayedIdentity(chat)?.person;
    if (person == null) continue;
    final group = groups[person.localId] ??= (person: person, chats: <Chat>[]);
    group.chats.add(chat);
  }
  return groups;
}

class IdentityFilter extends StatelessWidget {
  final SeenAs? selected;
  final ValueChanged<String?> onChanged;
  const IdentityFilter({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  static const _all = 'All identities';

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return MenuAnchor(
      consumeOutsideTap: true,
      alignmentOffset: const Offset(-6, 6),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(skin.page),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
        shape: WidgetStatePropertyAll(skin.kit.edge(skin, 22, raised: false)),
        elevation: const WidgetStatePropertyAll(10),
      ),
      // Build the list only while open. Store updates also refresh the menu.
      menuChildren: [Builder(builder: _menu)],
      builder: (context, controller, _) => Semantics(
        button: true,
        expanded: controller.isOpen,
        child: InkWell(
          onTap: controller.isOpen ? controller.close : controller.open,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 25),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    selected?.name ?? _all,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: skin.rowTitle.copyWith(
                      fontSize: 12.5,
                      color: skin.onBackdrop,
                    ),
                  ),
                ),
                const SizedBox(width: 3),
                Icon(
                  controller.isOpen
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 18,
                  color: skin.onBackdrop,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _menu(BuildContext context) {
    final store = StoreScope.of(context), skin = context.skin;
    final visible = store.visibleChats;
    final groups = chatIdentities(store, visible);
    final names = <String, int>{};
    for (final group in groups.values) {
      names.update(group.person.name, (n) => n + 1, ifAbsent: () => 1);
    }

    Widget item(IdentityChats? group) {
      final person = group?.person;
      final active = person?.localId == selected?.localId;
      final label = person?.name ?? _all;
      final note = person?.localId == ''
          ? 'Default'
          : group != null && names[label]! > 1
          ? group.chats.first.title
          : null;
      return Semantics(
        selected: active,
        child: MenuItemButton(
          onPressed: () => onChanged(person?.localId),
          style: MenuItemButton.styleFrom(
            backgroundColor: active ? skin.accent.withValues(alpha: .1) : null,
            shape: skin.pill(30),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          ),
          child: SizedBox(
            width: min(236, MediaQuery.sizeOf(context).width - 76),
            child: Row(
              children: [
                if (person == null)
                  SizedBox(
                    width: 35,
                    child: Icon(
                      Icons.layers_outlined,
                      size: 24,
                      color: skin.accent,
                    ),
                  )
                else
                  skin.kit.picture(
                    context,
                    Person(person.face, person.name),
                    35,
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: skin.rowTitle.copyWith(
                          fontSize: 15,
                          color: active ? skin.accent : skin.ink,
                        ),
                      ),
                      if (note != null)
                        Text(
                          note,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: skin.rowNote.copyWith(fontSize: 12),
                        ),
                    ],
                  ),
                ),
                if (active)
                  Icon(Icons.check_rounded, size: 19, color: skin.accent),
                const SizedBox(width: 10),
                Text(
                  '${group?.chats.length ?? visible.length}',
                  style: skin.rowNote,
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        item(null),
        if (groups[''] case final profile?) item(profile),
        for (final group in groups.values)
          if (group.person.localId.isNotEmpty) item(group),
      ],
    );
  }
}
