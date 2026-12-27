import 'bubble/bubble.dart';
import 'frontrow/frontrow.dart';
import 'letter/letter.dart';
import 'matrix/matrix.dart';
import 'oldpc/oldpc.dart';
import 'swiss/swiss.dart';
import 'varsity/varsity.dart';
import 'look_kit.dart';

/// Every look there is, in the order of the chooser. A new look is one line
/// here: the tests and the picture tool pick it up from this list.
const allLooks = <LookKit>[
  BubbleKit(),
  LetterKit(),
  SwissKit(),
  MatrixKit(),
  OldPcKit(),
  VarsityKit(),
  FrontRowKit(),
];

/// Bubble for anything unknown, such as a look from a newer version.
LookKit kitById(String id) =>
    allLooks.firstWhere((k) => k.id == id, orElse: () => allLooks.first);
