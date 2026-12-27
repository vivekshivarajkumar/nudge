import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/emoji/emoji_art.dart';
import 'package:nudge/emoji/emoji_view.dart';
import 'package:nudge/voice/recorder.dart';
import 'package:nudge/voice/voice_widgets.dart';

void main() => testWidgets('recording shows the Love reaction, not the old '
    'heart', (t) async {
  final r = Recorder(onDone: (_, _, _) {}, onProblem: (_) {});
  addTearDown(r.dispose);
  await t.pumpWidget(
    MaterialApp(
      theme: buildTheme(Skin.of(looks.first, dark: false)),
      home: Scaffold(body: SizedBox(height: 48, child: RecordBar(r))),
    ),
  );
  final heart = t.widget<EmojiView>(find.byType(EmojiView));
  expect(heart.kylo, isTrue);
  // The phone's own red heart would be drawn for anything else.
  expect(NudgeEmoji.of(heart.emoji), NudgeEmoji.love);
  await t.pumpWidget(const SizedBox());
});
