// A keeper who missed a removal must not undo it with an exact list.
// Found with the ProVerif work in proverif/README.md. 'x': 1 is how phones up
// to 2.1.0 send one.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/groups.dart';

void main() {
  final ids = [
    for (var i = 1; i < 9; i++) encodeId(List.generate(32, (b) => b * i % 251)),
  ];
  final [a, b, c, d, ...] = ids;

  /// a has been an admin longest, so a is the keeper. b is an admin too.
  Group group(String me) => Group(
    me: me,
    name: 'Trip',
    key: Uint8List(16),
    members: {
      for (final (i, id) in [a, b, c, d].indexed)
        id: Member(
          id,
          name: 'P$i',
          at: i,
          role: i < 2 ? Role.admin : Role.member,
        ),
    },
  );
  Map<String, dynamic> wire(Map<String, dynamic> list) =>
      jsonDecode(jsonEncode(list));

  test('a keeper who missed a removal does not bring the member back', () {
    // b removes c and replaces the secret, which c knows.
    final admin = group(b);
    admin.change(admin.members[c]!, Role.gone);
    admin.rekey(Uint8List.fromList(List.filled(16, 7)));
    final removal = wire(admin.list());

    // d gets the removal. The relay drops the copy for the keeper a.
    final member = group(d);
    expect(member.take(b, removal), isTrue);
    expect(member.members[c]!.isIn, isFalse);
    final secret = member.key;

    final keeper = group(a);
    expect(keeper.keeper!.id, a);

    // Stamps differ, so after a minute a sends its exact list to d.
    member.take(a, {...wire(keeper.list()), 'x': 1});

    expect(member.members[c]!.isIn, isFalse, reason: 'c was removed');
    expect(member.key, secret, reason: 'c knows the old secret');
  });

  test('the admin who removed somebody is not undone either', () {
    final admin = group(b);
    admin.change(admin.members[c]!, Role.gone);
    admin.rekey(Uint8List.fromList(List.filled(16, 7)));
    final secret = admin.key;

    admin.take(a, {...wire(group(a).list()), 'x': 1});

    expect(admin.members[c]!.isIn, isFalse);
    expect(admin.key, secret);
  });
}
