// A former owner who missed a removal must not undo it with a stale list.
// Found with the ProVerif work in proverif/README.md.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/groups.dart';

import 'store_kit.dart';

void main() {
  final cards = [for (var i = 1; i < 9; i++) cardNo(i)];
  final ids = [for (final c in cards) c.id];
  final [a, b, c, d, ...] = ids;

  /// b is the new owner.
  Group group(String me) => Group(
    me: me,
    name: 'Trip',
    key: Uint8List(16),
    members: {
      for (final (i, id) in [a, b, c, d].indexed)
        id: Member(
          id,
          card: cards[i],
          print: Uint8List(32),
          name: 'P$i',
          at: i,
          role: i == 1 ? Role.owner : Role.member,
        ),
    },
  );
  Map<String, dynamic> wire(Map<String, dynamic> list) =>
      jsonDecode(jsonEncode(list));

  test(
    'a former owner who missed a removal does not bring the member back',
    () {
      // b removes c and replaces the secret, which c knows.
      final admin = group(b);
      admin.change(admin.members[c]!, Role.gone);
      admin.revision++;
      admin.rekey(Uint8List.fromList(List.filled(16, 7)));
      final removal = wire(admin.list());

      // d gets the removal. The relay drops the copy for the former owner a.
      final member = group(d);
      expect(member.take(b, removal), isTrue);
      expect(member.members[c]!.isIn, isFalse);
      final secret = member.key;

      final stale = group(a)..revision = 100;
      stale.members[a]!.role = Role.owner;
      stale.members[b]!.role = Role.member;

      // Stamps differ, so after a minute a sends its exact list to d.
      member.take(a, {...wire(stale.list()), 'x': 1});

      expect(member.members[c]!.isIn, isFalse, reason: 'c was removed');
      expect(member.key, secret, reason: 'c knows the old secret');
    },
  );

  test('the owner who removed somebody is not undone either', () {
    final admin = group(b);
    admin.change(admin.members[c]!, Role.gone);
    admin.revision++;
    admin.rekey(Uint8List.fromList(List.filled(16, 7)));
    final secret = admin.key;

    admin.take(a, {...wire(group(a).list()), 'x': 1});

    expect(admin.members[c]!.isIn, isFalse);
    expect(admin.key, secret);
  });
}
