import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/chats/chat_themes.dart';
import 'package:nudge/emoji/emoji_art.dart';
import 'package:nudge/faces/face.dart';
import 'package:nudge/stickers/sticker_data.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/groups.dart';
import 'package:nudge/core/identity.dart';
import 'package:nudge/core/mailbox.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/transport.dart';

import 'store_kit.dart';

void main() {
  final v = jsonDecode(File('../conformance/vectors.json').readAsStringSync());
  final bytes = Uint8List.fromList(List.generate(96, (i) => i));
  test('the published presentation catalogue matches this client', () {
    final catalogue = {
      'themes': [for (final theme in chatThemes) theme.name],
      'avatars': [
        ...orbFaces.keys,
        for (final e in NudgeEmoji.values) 'heart-${e.name}',
      ],
      'backgrounds': [
        for (final color in faceColors) color.toARGB32().toRadixString(16),
      ],
      'named': nameStickers,
      'stickers': {
        for (final pack in builtInPacks)
          for (final sticker in pack.stickers) sticker.id: sticker.caption,
      },
    };
    final file = File('../conformance/catalogue.json');
    if (Platform.environment['TK_WRITE_CATALOGUE'] == '1') {
      file.writeAsStringSync(
        '${const JsonEncoder.withIndent("  ").convert(catalogue)}\n',
      );
    }
    expect(jsonDecode(file.readAsStringSync()), catalogue);
  });

  test('TK 1.5 public vectors', () {
    final invite = Invite.parse(v['invite'])!;
    expect(invite.group, isTrue);
    final media = v['media'];
    expect(partSize, media['partBytes']);
    expect(Part.most, media['maxParts']);
    expect(DocumentRef.limit, media['maxBytes']);
    expect(mediaLimit % partSize, media['lastPartBytes']);
    expect(
      Part(
        v['groupMessage'],
        v['groupMessage'],
        17,
        Uint8List(partSize),
      ).encode().length,
      media['encodedFullPart'],
    );
    expect(invite.on('localhost').link, v['invite']);
    expect(invite.id, v['id']);
    expect(groupDoor(invite.secret, invite.id), v['groupDoor']);
    expect(groupMessageId(invite.id, '0123456789abcdef'), v['groupMessage']);
    expect(wroteIt(invite.id, v['groupMessage']), isTrue);
    final receipt = Note.decode(invite.id, utf8.encode(v['receipt']))!;
    expect(receipt.kind, NoteKind.seen);
    expect(receipt.body, v['groupMessage']);
    expect(utf8.decode(receipt.encode()), v['receipt']);
    expect(DocumentRef.of('test.bin', bytes).toString(), v['document']);
    final doc = DocumentRef.parse(v['document'])!;
    expect(doc.matches(bytes), isTrue);
    expect(doc.matches(Uint8List(96)), isFalse);
    expect(
      DocumentRef.parse(v['document'].replaceFirst('test.bin', '../test.bin')),
      isNull,
    );
    expect(
      DocumentRef.parse(v['document'].replaceFirst(',96,', ',600001,')),
      isNull,
    );
  });

  test('prior versions never enter the conversation', () {
    expect(Invite.parse(v['invite'].replaceFirst('15.', '')), isNull);
    for (final version in [1, 14, 16, null]) {
      Uint8List payload(String k) => utf8.encode(
        jsonEncode({
          'v': version,
          'id': k == 'part' ? '${v["groupMessage"]}-0' : v['groupMessage'],
          'k': k,
          'b': 'YQ==',
          'f': v['groupMessage'],
          'i': 0,
          't': 0,
          'o': 'bye',
        }),
      );
      expect(Envelope.decode('', payload('text')), isNull);
      expect(Note.decode('', payload('seen')), isNull);
      expect(Part.decode('', payload('part')), isNull);
      expect(groupWords(payload('group')), isNull);
    }
    expect(Note.decode('', utf8.encode('proof1\nabc')), isNull);
  });

  test(
    'all combinations of defaults, sparse overrides and hidden chat stubs',
    () {
      expect(Profile().activity, isEmpty);
      expect(Profile().defaultHours, 24);
      for (var mask = 0; mask < 32; mask++) {
        final p = Profile();
        for (final f in Activity.values) {
          p.setDefault(f, mask & (1 << f.index) != 0);
        }
        final saved = Profile.fromJson(p.toJson());
        expect(saved.activity, p.activity);
        final one = Chat('one', 'One', ''), two = Chat('two', 'Two', '');
        for (final f in Activity.values) {
          final def = p.activity.contains(f);
          for (final option in [
            Preference.enabled,
            Preference.disabled,
            Preference.inherit,
          ]) {
            one.choose(f, option);
            for (final c in [
              Chat.fromJson(one.toJson()),
              Chat.outside(one.outside()),
            ]) {
              expect(c.choice(f), option);
              expect(
                c.shares(f, saved),
                option == Preference.inherit
                    ? def
                    : option == Preference.enabled,
              );
            }
            expect(two.shares(f, saved), def);
          }
          expect(one.outside().containsKey('privacy'), isFalse);
        }
      }
    },
  );

  test('only the 32 most recent handoffs survive a restart', () {
    final g = Group(me: cardNo(1).id, name: 'Test');
    for (var rev = 2; rev <= 34; rev++) {
      g.remember({'rev': rev, 'prev': rev == 2 ? 0 : rev - 1});
    }
    final restored = Group.fromJson(jsonDecode(jsonEncode(g.toJson())));
    expect(restored.transfers.length, 32);
    expect(restored.transfers.first['prev'], 2);
    expect(restored.transfers.last['rev'], 34);
    expect(restored.term, 0);
  });

  test('roster, owner and comparison codes have one consistent boundary', () {
    final cards = List.generate(33, (i) => cardNo(i + 1));
    final g = Group(
      me: cards.first.id,
      name: 'Test',
      members: {
        for (final (i, card) in cards.indexed)
          card.id: Member(
            card.id,
            at: i,
            card: card,
            role: i == 0 ? Role.owner : Role.member,
          ),
      },
    );
    final join = Group(me: cards[1].id, joining: 'link');
    expect(join.take('link', g.list()), isFalse);
    expect(join.members, isEmpty);
    g.members.remove(cards.last.id);
    expect(join.take('link', g.list()), isTrue);
    expect(join.full, isTrue);
    final code = g.scanCode;
    g.change(g.owner!, Role.member);
    g.change(g.members[cards[1].id]!, Role.owner);
    expect(g.compare(code)!.same, isFalse);
    expect(g.everybody, isNot(join.everybody));
  });
}
