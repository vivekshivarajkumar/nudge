// Who may change what in a group, and that every phone ends up the same.
import 'dart:convert';
import 'dart:math';

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/groups.dart';
import 'package:nudge/core/identity.dart';

void main() {
  final ids = [
    for (var i = 1; i < 9; i++) encodeId(List.generate(32, (b) => b * i % 251)),
  ];
  final [a, b, c, d, ...] = ids;

  /// The group as [me] has it: a and b are admins, the others are not.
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

  test('only admins can change anything', () {
    final mine = group(d), theirs = group(c);
    theirs.change(theirs.members[a]!, Role.gone);
    theirs.change(theirs.members[c]!, Role.admin);
    expect(mine.take(c, wire(theirs.list())), isFalse);
    expect(mine.members[a]!.role, Role.admin);
    final admin = group(b)..change(group(b).members[c]!, Role.gone);
    admin.change(admin.members[c]!, Role.gone);
    expect(mine.take(b, wire(admin.list())), isTrue);
    expect(mine.members[c]!.isIn, isFalse);
    // An old list does not bring them back, whoever sends it.
    expect(mine.take(a, wire(group(a).list())), isFalse);
    expect(mine.members[c]!.isIn, isFalse);
    // A stranger, and somebody who is gone.
    expect(mine.take(ids[6], wire(group(a).list())), isFalse);
    expect(mine.take(c, wire(group(a).list())), isFalse);
  });

  test('two changes at the same moment both count', () {
    final one = group(a), two = group(b);
    one.change(one.members[c]!, Role.gone);
    two.change(two.members[d]!, Role.admin);
    two
      ..name = 'Goa'
      ..nameRev += 1;
    final (first, second) = (wire(one.list()), wire(two.list()));
    final x = group(d)
      ..take(a, first)
      ..take(b, second);
    final y = group(d)
      ..take(b, second)
      ..take(a, first);
    one.take(b, second);
    two.take(a, first);
    expect({one.stamp, two.stamp, x.stamp, y.stamp}, hasLength(1));
    expect(x.members[c]!.isIn, isFalse);
    expect(x.members[d]!.role, Role.admin);
    expect(x.name, 'Goa');
  });

  test('whoever comes later does not hear the names of who left', () {
    final admin = group(a);
    admin.change(admin.members[c]!, Role.gone);
    final list = wire(admin.list());
    expect(jsonEncode(list), isNot(contains('P2')));
    // Those who were there keep it, also after a restart.
    final there = group(b);
    expect(there.take(a, list), isTrue);
    expect((there.members[c]!.name, there.members[c]!.isIn), ('P2', false));
    final saved = Group.fromJson(wire(there.toJson()));
    expect(saved.members[c]!.name, 'P2');
    // Somebody new knows that they are out, and nothing brings them back.
    for (final old in [false, true]) {
      final j = wire(admin.list());
      // Phones up to 2.0.1 still say the name.
      if (old) {
        (j['m'] as List).firstWhere((m) => m['id'] == c)['n'] = 'P2';
      }
      final late = Group(me: d, joining: a);
      expect(late.take(a, j), isTrue);
      expect(
        (late.members[c]!.name, late.members[c]!.isIn),
        (newFriend, false),
      );
      late.take(a, wire(group(a).list()));
      expect(late.members[c]!.isIn, isFalse);
      expect(late.stamp, admin.stamp);
    }
  });

  test('removing beats promoting', () {
    final one = group(a), two = group(b);
    one.change(one.members[c]!, Role.gone);
    two.change(two.members[c]!, Role.admin);
    one.take(b, wire(two.list()));
    two.take(a, wire(one.list()));
    expect(one.members[c]!.role, Role.gone);
    expect(two.members[c]!.role, Role.gone);
  });

  test('when the last admin leaves, everybody picks the same next one', () {
    final all = [group(a), group(c), group(d)];
    for (final g in all) {
      g.leave(b);
      expect(g.people.where((m) => m.role == Role.admin), hasLength(1));
      g.leave(a);
      expect(g.keeper!.id, c);
    }
    expect({for (final g in all) g.stamp}, hasLength(1));
    final last = all.last..leave(c);
    expect(last.keeper!.id, d);
    expect(last.leave(d), isTrue);
    expect(last.people, isEmpty);
  });

  test('the longest admin settles a difference, and nobody else', () {
    final lost = group(d);
    lost.change(lost.members[c]!, Role.gone); // the others never got this
    final right = group(a);
    expect(lost.take(b, wire(right.list(exact: true))), isFalse);
    expect(lost.take(a, wire(right.list(exact: true))), isTrue);
    expect(lost.stamp, right.stamp);
  });

  test('in any order, at random, phones agree in the end', () {
    final random = Random(7);
    for (var round = 0; round < 200; round++) {
      final phones = {
        for (final id in [a, b, c, d]) id: group(id),
      };
      final mail = <(String, Map<String, dynamic>)>[];
      for (var i = 0; i < 6; i++) {
        final by = phones[random.nextBool() ? a : b]!;
        if (!by.isAdmin) continue;
        final who = by.members[[b, c, d][random.nextInt(3)]]!;
        by.change(who, Role.values[random.nextInt(3)]);
        mail.add((by.me, wire(by.list())));
        // Some of it arrives in between.
        final (from, list) = mail[random.nextInt(mail.length)];
        phones[ids[random.nextInt(4)]]!.take(from, list);
      }
      final keeper = phones[a]!;
      for (final g in phones.values) {
        for (final (from, list) in [...mail]..shuffle(random)) {
          g.take(from, list);
        }
      }
      for (final g in phones.values) {
        if (g == keeper) continue;
        g.take(a, wire(keeper.list(exact: true)));
        expect(g.stamp, keeper.stamp, reason: 'round $round');
      }
    }
  });

  test('damaged lists change nothing', () {
    final mine = group(d), before = mine.stamp;
    final good = wire(
      (group(a)..change(group(a).members[c]!, Role.gone)).list(),
    );
    for (final bad in <Map<String, dynamic>>[
      {...good, 'n': 5},
      {...good, 'nr': null},
      {...good, 'm': 'x'},
      {
        ...good,
        'm': [
          {...good['m'][0], 'id': 'x'},
        ],
      },
      {
        ...good,
        'm': [
          {...good['m'][0], 'r': 9},
        ],
      },
      {
        ...good,
        'm': [
          {...good['m'][0], 'v': 1 << 60},
        ],
      },
    ]) {
      try {
        mine.take(a, bad);
      } catch (_) {}
      expect(mine.stamp, before);
    }
  });

  test('a message ID belongs to the one who wrote it', () {
    final id = groupMessageId(a);
    expect(id, matches(r'^[0-9a-f]{32}$'));
    expect(wroteIt(a, id), isTrue);
    expect(wroteIt(b, id), isFalse);
    expect(groupMessageId(a), isNot(id));
  });

  test('it is the same after a restart', () {
    final g = group(a)
      ..link = ids[5]
      ..key = Uint8List.fromList(List.filled(16, 9))
      ..outbox.add(Outgoing('x', {'o': 'bye'}, {b, c}));
    final again = Group.fromJson(jsonDecode(jsonEncode(g.toJson())));
    expect(jsonEncode(again.toJson()), jsonEncode(g.toJson()));
    expect(again.stamp, g.stamp);
  });
}
