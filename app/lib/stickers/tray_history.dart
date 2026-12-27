import '../core/models.dart';

import 'package:flutter/widgets.dart' show StringCharacters;

import '../emoji/emoji_art.dart';
import 'emoji_page.dart' show isOnlyEmoji;
import 'added.dart';
import 'sticker_data.dart';

enum RecentKind { emoji, sticker }

typedef RecentItem = (RecentKind, String);

/// Stored inside the sealed account state. Never keep chat or sender IDs.
class TrayHistory {
  final items = <RecentItem>[];
  final _uses = <String>[];
  final placed = <String>{};

  void restore(Map<String, dynamic>? data, List<String> oldEmoji) {
    if (data == null) {
      for (final e in oldEmoji.reversed) {
        remember(RecentKind.emoji, e);
      }
      return;
    }
    for (final pair in data['items'] as List) {
      final kind = RecentKind.values.asNameMap()[pair[0]];
      if (kind != null) items.add((kind, pair[1] as String));
    }
    _uses.addAll((data['uses'] as List).cast<String>());
    placed.addAll((data['placed'] as List).cast<String>());
  }

  Map<String, dynamic> toJson() => {
    'items': [
      for (final (kind, body) in items) [kind.name, body],
    ],
    'uses': _uses,
    'placed': placed.toList(),
  };

  void remember(RecentKind kind, String body) {
    final entry = (kind, body);
    items.remove(entry);
    items.insert(0, entry);
    if (items.length > 40) items.removeLast();
  }

  void sent(Message m, List<AddedPack> installed) {
    if (m.kind == MsgKind.text) {
      for (final e in m.body.characters) {
        if (isOnlyEmoji(e)) {
          remember(RecentKind.emoji, NudgeEmoji.of(e)?.usual ?? e);
        }
      }
      return;
    }
    if (m.kind != MsgKind.added &&
        m.kind != MsgKind.sticker &&
        m.kind != MsgKind.named) {
      return;
    }
    final body = m.body;
    AddedPack? holding(String body) =>
        installed.where((p) => p.stickers.contains(body)).firstOrNull;
    String? pack;
    if (m.kind == MsgKind.added) {
      final local = holding(body);
      if (local == null) return;
      if (!local.loose) pack = local.key;
    } else {
      final id = namedOf(body)?.$1 ?? body;
      if (!isSticker(id)) return;
      // A merged pack may have built-in ones as well.
      pack =
          holding(id)?.key ??
          builtInPacks
              .where((p) => p.stickers.any((s) => s.id == id))
              .firstOrNull
              ?.stickers
              .first
              .id;
    }
    remember(RecentKind.sticker, body);
    if (pack == null) return;
    _uses.insert(0, pack);
    if (_uses.length > 80) _uses.removeLast();
  }

  /// A sticker with a name on it goes along with the plain one.
  void forget(Iterable<String> bodies) {
    final gone = bodies.toSet();
    items.removeWhere(
      (item) =>
          item.$1 == RecentKind.sticker &&
          (gone.contains(item.$2) || gone.contains(namedOf(item.$2)?.$1)),
    );
  }

  void forgetPack(String id) {
    placed.remove(id);
    _uses.removeWhere((key) => key == id);
  }

  void mergePacks(Set<String> ids, String into) {
    for (final (i, id) in _uses.indexed) {
      if (ids.contains(id)) _uses[i] = into;
    }
    placed.add(into);
  }

  Map<String, int> scores() {
    final counts = <String, int>{};
    for (final id in _uses) {
      counts[id] = (counts[id] ?? 0) + 1;
    }
    return counts;
  }

  // Keep favorites first and leave manually placed tabs in their slots.
  List<String> ranked(
    List<String> ids,
    Set<String> stars,
    Map<String, int> counts,
  ) {
    final rest = ids.where((id) => !stars.contains(id)).toList();
    final position = {for (final (i, id) in rest.indexed) id: i};
    final movable = rest.where((id) => !placed.contains(id)).toList()
      ..sort((a, b) {
        final diff = (counts[b] ?? 0).compareTo(counts[a] ?? 0);
        return diff != 0 ? diff : position[a]!.compareTo(position[b]!);
      });
    var i = 0;
    return [
      ...ids.where(stars.contains),
      for (final id in rest) placed.contains(id) ? id : movable[i++],
    ];
  }
}
