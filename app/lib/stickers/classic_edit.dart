import 'sticker_data.dart';

/// What somebody changed about a built-in pack. Old messages still need its
/// artwork, so its stickers are put away and never erased.
class ClassicEdit {
  String? name;
  List<String> order;
  final Set<String> removed;
  ClassicEdit({this.name, List<String>? order, Set<String>? removed})
    : order = order ?? [],
      removed = removed ?? {};

  factory ClassicEdit.fromJson(Map<String, dynamic> j) => ClassicEdit(
    name: j['n'],
    order: List<String>.from(j['o'] ?? []),
    removed: Set<String>.from(j['r'] ?? []),
  );
  Map<String, dynamic> toJson() => {
    'n': ?name,
    'o': order,
    'r': removed.toList(),
  };

  /// Stickers this edit has never seen go last.
  List<Sticker> of(StickerPack pack) {
    final byId = {for (final s in pack.stickers) s.id: s};
    return [
      for (final id in {...order.where(byId.containsKey), ...byId.keys})
        if (!removed.contains(id)) byId[id]!,
    ];
  }
}
