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
    lost.change(lost.members[c]!, Role.admin); // the others never got this
    final right = group(a);
    expect(lost.take(a, wire(right.list())), isFalse);
    expect(lost.take(b, wire(right.list(settle: true))), isFalse);
    expect(lost.take(a, wire(right.list(settle: true))), isTrue);
    expect(lost.stamp, right.stamp);
  });

  test('a list that is behind undoes nothing, also when it settles', () {
    final fresh = Uint8List.fromList(List.filled(16, 7));
    final newer = group(b);
    newer.change(newer.members[c]!, Role.gone);
    newer.rekey(fresh);
    final phone = group(d)..take(b, wire(newer.list()));
    // 1 is what phones up to 2.1.0 send.
    for (final x in [null, 1, 2]) {
      for (final g in [newer, phone]) {
        g.take(a, {...wire(group(a).list()), 'x': ?x});
        expect(g.members[c]!.isIn, isFalse);
        expect(g.key, fresh);
      }
    }
    // Neither does it give a power back.
    final less = group(b);
    less.change(less.members[c]!, Role.admin);
    less.change(less.members[c]!, Role.member);
    final behind = group(a);
    behind.change(behind.members[c]!, Role.admin);
    phone
      ..members[c] = Member(c, at: 2, rev: 3)
      ..take(a, wire(behind.list(settle: true)));
    expect(phone.members[c]!.role, Role.member);
    // The one who is behind learns it from the other admin.
    final keeper = group(a)..take(b, wire(newer.list()));
    expect(keeper.stamp, newer.stamp);
  });

  test('being out is final, whatever number a list has', () {
    final one = group(a), two = group(b);
    one.change(one.members[c]!, Role.gone);
    for (final role in [Role.admin, Role.member, Role.admin]) {
      two.change(two.members[c]!, role);
    }
    final (first, second) = (wire(one.list()), wire(two.list()));
    one.take(b, second);
    two.take(a, first);
    expect(one.members[c]!.isIn, isFalse);
    expect(two.stamp, one.stamp);
  });

  test('in any order, at random, phones agree in the end', () {
    final random = Random(7);
    var differ = 0, agreed = 0;
    for (var round = 0; round < 1000; round++) {
      final phones = {
        for (final id in [a, b, c, d]) id: group(id),
      };
      final mail = <(String, Map<String, dynamic>)>[];
      final removed = <String>{};
      for (var i = 0; i < 6; i++) {
        final by = phones[random.nextBool() ? a : b]!;
        final who = by.members[[b, c, d][random.nextInt(3)]]!;
        if (!by.isAdmin || !who.isIn || who.id == by.me) continue;
        by.change(who, Role.values[random.nextInt(3)]);
        if (!who.isIn) {
          removed.add(who.id);
          by.rekey(Uint8List.fromList(List.filled(16, random.nextInt(256))));
        }
        mail.add((by.me, wire(by.list())));
        // Some of it arrives in between.
        final (from, list) = mail[random.nextInt(mail.length)];
        phones[ids[random.nextInt(4)]]!.take(from, list);
      }
      // Some never comes: a phone was off for too long.
      for (final g in phones.values) {
        for (final (from, list) in [...mail]..shuffle(random)) {
          if (random.nextInt(4) > 0) g.take(from, list);
        }
      }
      final out = {
        for (final g in phones.values)
          g.me: {
            for (final m in g.members.values)
              if (!m.isIn) m.id,
          },
      };
      // Admins tell each other and everybody else, then the longest settles.
      final keeper = phones[a]!;
      for (var i = 0; i < 3; i++) {
        for (final by in phones.values) {
          for (final g in phones.values) {
            if (by != g && by.isAdmin) g.take(by.me, wire(by.list()));
          }
        }
      }
      for (final g in phones.values) {
        if (g != keeper) g.take(a, wire(keeper.list(settle: true)));
        for (final id in out[g.me]!) {
          expect(g.members[id]!.isIn, isFalse, reason: 'round $round');
        }
        if (!g.isIn || !keeper.members[g.me]!.isIn) continue;
        if (g.stamp == keeper.stamp) continue;
        differ++;
        // Only when an admin lost that role at the same moment as they
        // removed somebody. The removal is never undone.
        expect(keeper.members[b]!.role, isNot(Role.admin));
      }
      agreed += phones.length;
    }
    expect(differ / agreed, lessThan(.04));
  });

  test('two admins cannot take the role from each other', () {
    final random = Random(11);
    Member admin(Group g, String id) => g.members[id]!..role = Role.admin;
    for (var round = 0; round < 2000; round++) {
      // Everybody is an admin, and some came at the same moment.
      final at = {for (final id in ids.take(4)) id: random.nextInt(3)};
      final phones = {
        for (final id in [a, b, c, d]) id: group(id),
      };
      for (final g in phones.values) {
        for (final id in [a, b, c, d]) {
          g.members[id] = Member(id, name: 'x', role: Role.admin, at: at[id]!);
          admin(g, id);
        }
      }
      for (final one in phones.values) {
        for (final two in phones.values.where((g) => g != one)) {
          expect(
            one.mayChange(one.members[two.me]!),
            isNot(two.mayChange(two.members[one.me]!)),
            reason: 'one of the two, never both and never none',
          );
        }
      }
      // All of them act at the same moment, and every list gets everywhere.
      final mail = <(String, Map<String, dynamic>)>[];
      for (final g in phones.values) {
        final who = g.people.where(g.mayChange).toList();
        if (who.isEmpty) continue;
        final m = who[random.nextInt(who.length)];
        g.change(m, random.nextBool() ? Role.member : Role.gone);
        mail.add((g.me, wire(g.list())));
      }
      final keeper = phones.values.first.people.first.id;
      for (final g in phones.values) {
        for (final (from, list) in [...mail]..shuffle(random)) {
          g.take(from, list);
        }
      }
      // The first of all is still one, on every phone, so somebody can settle.
      for (final g in phones.values) {
        expect(g.members[keeper]!.role, Role.admin, reason: 'round $round');
      }
    }
  });

  test('the keeper is asked about somebody who may be out', () {
    final g = group(a);
    expect(g.question, isNull);
    g.claims[d] = {c, d, 'nobody'};
    final (who, by) = g.question!;
    expect((who.id, by.single.id), (d, c));
    final again = Group.fromJson(jsonDecode(jsonEncode(g.toJson())));
    expect(again.question!.$1.id, d);
    // Only the keeper, and not once they said no.
    expect((group(b)..claims[d] = {c}).question, isNull);
    expect((again..kept.add(d)).question, isNull);
    // Their own word about themself, or about the keeper, is no question.
    expect((group(a)..claims[d] = {d}).question, isNull);
    expect((group(a)..claims[a] = {c}).question, isNull);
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
