import '../core/theme.dart' show dusk;
import 'bubble/bubble.dart';
import 'matrix/matrix.dart';
import 'oldpc/oldpc.dart';
import 'look_kit.dart';

/// Every look there is, in the order of the chooser, each followed by its
/// opposite. A new look is two lines here: the tests and the picture tool pick
/// it up from this list. People choose a family; see [looksFor].
const allLooks = <LookKit>[
  BubbleKit(),
  BubbleKit(flipped: true),
  MatrixKit(),
  MatrixKit(flipped: true),
  OldPcKit(),
  OldPcKit(flipped: true),
];

/// Bubble for anything unknown, such as a look from a newer version.
LookKit kitById(String id) =>
    allLooks.firstWhere((k) => k.id == id, orElse: () => allLooks.first);

/// The looks to choose from: each family once, dark or light. Which of the
/// two it is comes from the Dark mode switch in Profile.
List<LookKit> looksFor({required bool dark}) => [
  for (final k in allLooks)
    if (k.skin(dusk).isLight != dark) k,
];

/// The look of a saved family, dark or light. An id from before, such as
/// `bubble-flip`, counts as its family. Bubble for anything unknown.
LookKit lookOf(String family, {required bool dark}) {
  final all = looksFor(dark: dark), name = family.split('-').first;
  return all.firstWhere((k) => k.family == name, orElse: () => all.first);
}
