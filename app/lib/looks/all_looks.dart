import 'bubble/bubble.dart';
import 'frontrow/frontrow.dart';
import 'matrix/matrix.dart';
import 'oldpc/oldpc.dart';
import 'swiss/swiss.dart';
import 'varsity/varsity.dart';
import 'look_kit.dart';

/// Every look there is, in the order of the chooser, each followed by its
/// opposite. A new look is two lines here: the tests and the picture tool pick
/// it up from this list.
const allLooks = <LookKit>[
  BubbleKit(),
  BubbleKit(flipped: true),
  SwissKit(),
  SwissKit(flipped: true),
  MatrixKit(),
  MatrixKit(flipped: true),
  OldPcKit(),
  OldPcKit(flipped: true),
  VarsityKit(),
  VarsityKit(flipped: true),
  FrontRowKit(),
  FrontRowKit(flipped: true),
];

/// Bubble for anything unknown, such as a look from a newer version.
LookKit kitById(String id) =>
    allLooks.firstWhere((k) => k.id == id, orElse: () => allLooks.first);
