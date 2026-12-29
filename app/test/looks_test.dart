// What every look must do. A look joins these tests by being in allLooks, and
// a part that LookKit gains must be written by every look before this builds.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/chats/chats_screen.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/core/theme.dart';
import 'package:nudge/looks/all_looks.dart';
import 'package:nudge/looks/look_chooser.dart';
import 'package:nudge/looks/look_kit.dart';
import 'package:nudge/widgets/cute_icons.dart';

import 'look_screens.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
  return x > y ? x / y : y / x;
}

/// Only these looks, to run the tests in parts: --dart-define=LOOK=matrix
const _look = String.fromEnvironment('LOOK');
final _looks = allLooks.where(
  (k) => _look == '' || k.id == _look || k.family == _look,
);

Iterable<File> _dart(String folder) =>
    Directory(folder)
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'));

void main() {
  setUpAll(loadLettering);

  test('every look is listed once, next to the others of its group', () {
    expect(allLooks.map((k) => k.id).toSet().length, allLooks.length);
    expect(allLooks.map((k) => k.name).toSet().length, allLooks.length);
    expect(allLooks.first.id, 'bubble', reason: 'stands in for unknown ones');
    final order = [for (final k in allLooks) k.group.index];
    expect(order, [...order]..sort());
    final folders = Directory('lib/looks')
        .listSync()
        .whereType<Directory>()
        .map((d) => d.path.split('/').last);
    expect(folders.toSet(), allLooks.map((k) => k.family).toSet());
    expect(
      [for (final k in allLooks) (k.family, k.flipped)],
      [
        for (final k in allLooks.where((k) => !k.flipped)) ...[
          (k.family, false),
          (k.family, true),
        ],
      ],
      reason: 'every look is followed by its opposite',
    );
  });

  test('new screens are tried on every look, or say why not', () {
    final known = {
      for (final s in lookScreens.values) ...s.$1,
      ...oneLook.keys,
    };
    final screen = RegExp(
      r'^class ([A-Z]\w*(?:Screen|Page|People)) ',
      multiLine: true,
    );
    final found = {
      for (final f in _dart('lib'))
        for (final m in screen.allMatches(f.readAsStringSync())) m[1]!,
    };
    expect(
      found.difference(known),
      isEmpty,
      reason: 'add them to lookScreens or oneLook in test/look_screens.dart',
    );
    expect(known.difference(found), isEmpty, reason: 'these are gone');
  });

  test('screens leave white and corners to the look', () {
    // These have their own background, so white is right there.
    const own = {
      'chat_themes.dart', 'theme_art.dart', 'kylo_cover.dart', //
      'kylo_invite.dart', 'scan_friend.dart', 'verify_contact.dart',
      'friend_page.dart', 'reactions.dart', 'log_out.dart', 'chats_screen.dart',
      'profile_screen.dart', 'group_page.dart', 'group_code.dart',
    };
    final fixed = RegExp(
      r'BorderRadius\.circular\(|StadiumBorder\(|sheetCorners',
    );
    final white = RegExp(r'Colors\.white\b');
    for (final f in [
      File('lib/home.dart'),
      File('lib/widgets/common.dart'),
      File('lib/widgets/update_bar.dart'),
      File('lib/stickers/packs_screen.dart'),
      File('lib/stickers/sticker_tray.dart'),
      ..._dart('lib/chats'),
      ..._dart('lib/voice'),
      ..._dart('lib/profile'),
    ]) {
      final name = f.path.split('/').last, text = f.readAsStringSync();
      expect(fixed.hasMatch(text), isFalse, reason: '$name: use skin.round');
      if (own.contains(name)) continue;
      expect(
        white.hasMatch(text),
        isFalse,
        reason: '$name: use skin.onStrong or skin.onBackdrop',
      );
    }
  });

  test('looks are saved, and older phones keep their colour', () {
    final p = Profile(name: 'Lini', look: 6, style: 'matrix');
    expect(Profile.fromJson(p.toJson()).style, 'matrix');
    final old = Profile.fromJson(p.toJson()..remove('k'));
    expect(old.style, 'bubble');
    expect(looks[old.look].name, 'Valentine');
    expect(kitById('from the future').id, 'bubble');
  });

  test('three looks to choose from, dark or light by a setting', () {
    for (final dark in [false, true]) {
      final three = looksFor(dark: dark);
      expect(three.map((k) => k.group), LookGroup.values);
      for (final k in three) {
        expect(k.skin(dusk).isLight, !dark, reason: k.id);
        expect(lookOf(k.family, dark: dark), k);
        // An id from before the setting counts as its family.
        expect(lookOf('${k.family}-flip', dark: dark), k);
      }
      expect(lookOf('from the future', dark: dark).family, 'bubble');
    }
    // Saved, and null follows the phone.
    final p = Profile(name: 'Lini', style: 'oldpc', shade: 'dark');
    expect(Profile.fromJson(p.toJson()).shade, 'dark');
    expect(Profile.fromJson((p..shade = null).toJson()).shade, isNull);
    // Phones from before the setting stay as they looked.
    for (final (was, style, shade) in const [
      ('bubble', 'bubble', 'light'),
      ('bubble-flip', 'bubble', 'dark'),
      ('matrix', 'matrix', 'dark'),
      ('matrix-flip', 'matrix', 'light'),
      ('oldpc-flip', 'oldpc', 'dark'),
    ]) {
      final old = Profile.fromJson(
        p.toJson()
          ..remove('sh')
          ..['k'] = was,
      );
      expect((old.style, old.shade), (style, shade), reason: was);
    }
  });

  testWidgets('dark or light comes from Profile, or from the phone', (t) async {
    final s = (await t.runAsync(() => lookStore(allLooks.first)))!;
    final phone = Store.phoneDark;
    addTearDown(() => Store.phoneDark = phone);
    expect(s.kit.id, 'bubble');
    s.saveProfile((p) => p.shade = 'dark');
    expect(s.kit.id, 'bubble-flip');
    // Dark Bubble keeps the colour, and has all of them.
    s.saveProfile((p) => p.look = looks.indexOf(shownLooks[1]));
    expect(s.kit.colours, shownLooks);
    expect(s.skin.colour, shownLooks[1]);
    expect(s.skin.isLight, isFalse);
    expect(s.skin.strong, shownLooks[1].strong);
    s.saveProfile((p) => p.shade = null);
    expect(s.kit.id, 'bubble');
    Store.phoneDark = () => true;
    expect(s.kit.id, 'bubble-flip');
    s.saveProfile((p) => p.shade = 'light');
    expect(s.kit.id, 'bubble');
    s.saveProfile((p) => p.style = 'matrix');
    expect(s.kit.id, 'matrix-flip');
    s.saveProfile((p) => p.shade = 'dark');
    expect(s.kit.id, 'matrix');
    s.dispose();
  });

  testWidgets('Profile asks for light, dark or as the phone is', (t) async {
    phone(t, ratio: 1);
    final s = (await t.runAsync(() => lookStore(allLooks.first)))!;
    await t.pumpWidget(lookApp(s));
    await settle(t);
    await t.tap(find.text('Profile'));
    await settle(t);
    await t.scrollUntilVisible(find.text('Light or dark'), 200);
    await settle(t);
    // The row says what is chosen.
    expect(find.text('Light'), findsOneWidget);
    for (final (choice, shade, id) in const [
      ('Dark', 'dark', 'bubble-flip'),
      ('Follow the phone', null, 'bubble'),
      ('Light', 'light', 'bubble'),
    ]) {
      await t.tap(find.text('Light or dark'));
      await settle(t);
      await t.tap(find.text(choice).last);
      await settle(t);
      expect(s.profile.shade, shade);
      expect(s.kit.id, id);
      expect(find.text(choice), findsOneWidget, reason: 'the sheet closed');
      expect(t.takeException(), isNull);
    }
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });

  for (final kit in _looks) {
    group(kit.id, () {
      test('everything on it can be read', () {
        final colours = kit.colours.isEmpty ? [dusk] : kit.colours;
        for (final colour in colours) {
          final s = kit.skin(colour);
          // Bubble's older colours were made before this check.
          final note = kit.family == 'bubble' ? 4.3 : 4.5;
          void reads(String what, Color text, Color under, double least) =>
              expect(
                contrast(text, under),
                greaterThanOrEqualTo(least),
                reason: '${kit.id} ${colour.name}: $what',
              );
          expect(s.kit.id, kit.id, reason: 'a skin must carry its look');
          final other = allLooks.firstWhere(
            (k) => k.family == kit.family && k.flipped != kit.flipped,
          );
          expect(
            s.isLight,
            isNot(other.skin(dusk).isLight),
            reason: 'one of a pair is light and the other dark',
          );
          reads('text on the page', s.ink, s.page, 7);
          reads('text on a card', s.ink, s.card, 7);
          reads('notes on the page', s.muted, s.page, note);
          reads('notes on a card', s.muted, s.card, note);
          reads('links on the page', s.accent, s.page, note);
          reads('links on a card', s.accent, s.card, note);
          reads('buttons and own messages', s.onStrong, s.strong, 4.5);
          reads('seen', s.seen, s.strong, 3);
          final least = kit.family == 'bubble' ? 2.3 : 4.5;
          for (final b in s.backdrop) {
            reads('the header', s.onBackdrop, b, least);
          }
        }
      });

      testWidgets('hearts and switches are its own', (t) async {
        Future<Set<int>> ink(void Function(Canvas c, Size s) paint, Size s) => t
            .runAsync(() async {
              final recorder = ui.PictureRecorder();
              paint(Canvas(recorder), s);
              final image = await recorder.endRecording().toImage(
                s.width.round(),
                s.height.round(),
              );
              final bytes = (await image.toByteData())!;
              return {
                for (var i = 0; i < bytes.lengthInBytes; i += 4)
                  if (bytes.getUint8(i + 3) > 60) i,
              };
            })
            .then((v) => v!);
        const square = Size.square(180), chat = Size(390, 600);
        for (final (what, paint, size) in [
          ('burst', kit.burst, square),
          ('shower', kit.shower, chat),
        ]) {
          for (final t in [0.0, 1.0]) {
            expect(
              await ink((c, s) => paint(c, s, t), size),
              isEmpty,
              reason: '$what at $t leaves something behind',
            );
          }
          final early = await ink((c, s) => paint(c, s, .3), size);
          final late = await ink((c, s) => paint(c, s, .6), size);
          expect(early.length, greaterThan(300), reason: what);
          expect(late.length, greaterThan(300), reason: what);
          expect(late, isNot(early), reason: '$what stands still');
        }
        final small = await ink(
          (c, s) =>
              kit.heart(c, const Offset(10, 10), 6, const Color(0xFFFF0000)),
          const Size.square(20),
        );
        expect(small.length, inInclusiveRange(40, 200));
      });

      test('a name keeps its letters', () {
        for (final name in const ['Asha', 'asha', 'АSHA 1l', 'ரவி']) {
          expect(kit.rowName(name), contains(name));
        }
      });

      testWidgets('every icon comes out, plain and chosen', (t) async {
        await t.runAsync(() async {
          for (final icon in Cute.values) {
            for (final filled in [false, true]) {
              final recorder = ui.PictureRecorder();
              kit.icon(
                Canvas(recorder),
                icon,
                const Color(0xFF000000),
                const Color(0xFF000000),
                filled,
              );
              final image = await recorder.endRecording().toImage(24, 24);
              final bytes = (await image.toByteData())!;
              var inked = 0;
              for (var i = 3; i < bytes.lengthInBytes; i += 4) {
                if (bytes.getUint8(i) > 60) inked++;
              }
              expect(inked, greaterThan(12), reason: '$icon filled: $filled');
            }
          }
        });
      });

      testWidgets('the mark shows hidden news and opens the lock', (t) async {
        phone(t);
        final s = (await t.runAsync(() => lookStore(kit)))!;
        Future<Uint8List> look(MarkMood mood) async {
          final key = GlobalKey();
          await t.pumpWidget(
            StoreScope(
              store: s,
              child: MaterialApp(
                theme: buildTheme(s.skin),
                home: Center(
                  child: RepaintBoundary(
                    key: key,
                    child: Builder(builder: (c) => kit.mark(c, mood, 40)),
                  ),
                ),
              ),
            ),
          );
          await t.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 60)),
          );
          await t.pump();
          final box = t.renderObject(find.byKey(key)) as dynamic;
          return (await t.runAsync(() async {
            final ui.Image image = await box.toImage();
            return (await image.toByteData())!.buffer.asUint8List();
          }))!;
        }

        final calm = await look(const MarkMood());
        expect(
          await look(const MarkMood(waiting: true, step: 1)),
          isNot(equals(calm)),
          reason: 'hidden news must be visible',
        );
        await t.pumpWidget(lookApp(s));
        await settle(t);
        final mark = find.byTooltip(Brand.name);
        expect(t.getSize(mark).shortestSide, greaterThanOrEqualTo(48));
        await t.tap(mark);
        await settle(t);
        expect(find.textContaining('Set a pattern'), findsOneWidget);
        await t.pumpWidget(const SizedBox());
        await t.pump(const Duration(seconds: 6));
      });

      for (final MapEntry(key: name, value: screen) in lookScreens.entries) {
        testWidgets('$name fits, also small and with large letters', (t) async {
          for (final (size, text) in const [
            (Size(390, 844), 1.0),
            (Size(320, 640), 1.0),
            (Size(360, 740), 1.3),
          ]) {
            phone(t, size: size, ratio: 1);
            final s = (await t.runAsync(() => lookStore(kit)))!;
            await t.pumpWidget(lookApp(s, text: text));
            await settle(t);
            await screen.$2(t, s);
            expect(t.takeException(), isNull, reason: '$name $size x$text');
            expectNoStrayText(t, name);
            await t.pumpWidget(const SizedBox());
            await t.pump(const Duration(seconds: 6));
          }
        });
      }
    });
  }

  testWidgets('swipe to a look and tap it; going back changes nothing', (
    t,
  ) async {
    phone(t, ratio: 1);
    final s = (await t.runAsync(() => lookStore(allLooks.first)))!;
    await t.pumpWidget(lookApp(s));
    await settle(t);

    // Pulling the list down shows them, as does a tap on the header.
    await t.drag(find.byType(ChatsScreen), const Offset(0, 320));
    await settle(t);
    expect(find.byType(LookChooser), findsOneWidget);
    if (allLooks.length > 1) {
      await t.fling(find.byType(LookChooser), const Offset(-200, 0), 900);
      await settle(t);
      // Its name is under the card, and among the three above it.
      expect(find.text(LookGroup.hacker.label), findsNWidgets(2));
      expect(find.text('Hacker light'), findsNothing);
    }
    await t.binding.handlePopRoute();
    await settle(t, 1600);
    expect(find.byType(LookChooser), findsNothing);
    expect(s.kit.id, allLooks.first.id);

    // A colour of Bubble, from the button before "New group", then the last
    // look.
    expect(
      t.getCenter(find.byTooltip('Colours')).dx,
      lessThan(t.getCenter(find.byTooltip('New group')).dx),
    );
    await t.tap(find.byTooltip('Colours'));
    await settle(t);
    await t.tap(find.bySemanticsLabel(shownLooks[1].name));
    await settle(t);
    expect(s.look, shownLooks[1]);
    await t.tap(find.byTooltip('Close colours'));
    await settle(t);
    await t.tap(find.text('Chats').last);
    await settle(t);
    expect(find.byType(LookChooser), findsOneWidget);
    await t.tapAt(const Offset(195, 400));
    await settle(t, 1600);
    expect(find.byType(LookChooser), findsNothing);
    expect(s.look, shownLooks[1]);

    await t.tap(find.byIcon(Icons.expand_more_rounded));
    await settle(t);
    await t.tap(find.text(allLooks.last.group.label).first);
    await settle(t, 1600);
    await t.tapAt(const Offset(195, 400));
    await settle(t, 1600);
    expect(s.kit.group, allLooks.last.group);
    expect(s.look, shownLooks[1], reason: 'Bubble keeps its colour');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  });
}
