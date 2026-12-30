import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/faces/creature.dart';
import 'package:nudge/faces/face.dart';
import 'package:nudge/faces/face_picker.dart';

void main() {
  test('all five-digit avatar combinations round trip and have contrast', () {
    final bases = <String>{};
    for (var i = 0; i < 100000; i++) {
      final id = 'mix-${i.toString().padLeft(5, '0')}';
      final creature = Creature.parse(id);
      if (creature == null) continue;
      expect(creature.id, id);
      expect(faceColors.any(creature.standsOutOn), isTrue);
      bases.add(creature.id);
    }
    expect(bases, hasLength(33600));
  });

  test('picker batches spread colours and accessories evenly', () {
    final rng = Random(42);
    for (var i = 0; i < 50; i++) {
      final batch = Creature.choices(rng).toList();
      expect(batch.map((c) => c.coat).toSet(), hasLength(10));
      expect(batch.map((c) => c.top).toSet(), hasLength(10));
    }
  });

  testWidgets('shuffle changes layers, keeps contrast, and saves the preview', (
    t,
  ) async {
    String? saved;
    await t.pumpWidget(
      MaterialApp(
        theme: buildTheme(Skin.light),
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              saved = await pickFace(context, 'orb-mint~7');
            },
            child: const Text('Pick'),
          ),
        ),
      ),
    );
    await t.tap(find.text('Pick'));
    await t.pumpAndSettle();
    String preview() => t
        .widget<Face>(find.byWidgetPredicate((w) => w is Face && w.size == 116))
        .id;
    var previous = preview();
    final colours = <int>{};
    for (var i = 0; i < 10; i++) {
      await t.tap(find.byTooltip('Random picture'));
      await t.pumpAndSettle();
      final id = preview();
      final (c, bg) = creatureOf(id)!;
      expect(c.standsOutOn(bg), isTrue);
      expect(id.split('~').last, isNot(previous.split('~').last));
      expect(colours.add(c.coat), isTrue);
      previous = id;
    }
    await t.tap(find.text('Use this picture'));
    await t.pumpAndSettle();
    expect(saved, previous);
  });
}
