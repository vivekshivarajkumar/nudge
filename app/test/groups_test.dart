// Who may change what in a group, and that every phone ends up the same.
import 'dart:convert';
import 'dart:math';

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/groups.dart';
import 'package:nudge/core/identity.dart';

import 'store_kit.dart';

void main() {
  final cards = [for (var i = 1; i < 9; i++) cardNo(i)];
  final ids = [for (final c in cards) c.id];
  final [a, b, c, d, ...] = ids;

  /// The group as [me] has it: a owns it, the others are not.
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
          role: i == 0 ? Role.owner : Role.member,
        ),
    },
  );
  Map<String, dynamic> wire(Map<String, dynamic> list) =>
      jsonDecode(jsonEncode(list));

  void remove(Group g, String id) {
    g.change(g.members[id]!, Role.gone);
    g.rekey(Uint8List(16)..[0] = 7);
    g.revision++;
  }

  test('only the owner can publish a new snapshot', () {
    final mine = group(d), theirs = group(a);
    remove(theirs, c);
    for (final sender in [b, c, d, ids.last]) {
      expect(mine.take(sender, wire(theirs.list())), isFalse);
    }
    expect(mine.take(a, wire(theirs.list())), isTrue);
    expect(mine.members[c]!.isIn, isFalse);
    expect(mine.take(a, wire(group(a).list())), isFalse);
    expect(mine.members[c]!.isIn, isFalse);
  });

  test('leaving never elects another owner', () {
    final g = group(b);
    expect(g.leave(a), isTrue);
    expect(g.owner, isNull);
    expect(g.isIn, isTrue);
    expect(g.mayChange(g.members[c]!), isFalse);
    expect(g.take(a, {...group(a).list(), 'rev': 2}), isFalse);
    expect(g.leave(b), isTrue);
    expect(Group.fromJson(wire(g.toJson())).owner, isNull);
  });

  test('delayed and duplicated snapshots converge after restart', () {
    final rng = Random(15);
    for (var i = 0; i < 1000; i++) {
      final g = group(a);
      final messages = [wire(g.list())];
      g
        ..name = 'Changed'
        ..nameRev = 2
        ..revision = 2;
      messages.add(wire(g.list()));
      remove(g, c);
      messages.add(wire(g.list()));
      g
        ..life = 168
        ..lifeRev = 2
        ..revision = 4;
      messages.add(wire(g.list()));
      var receiver = group(d);
      for (final update in [...messages, ...messages]..shuffle(rng)) {
        receiver.take(a, update);
        if (rng.nextBool()) receiver = Group.fromJson(wire(receiver.toJson()));
      }
      expect(receiver.stamp, g.stamp, reason: 'round $i');
      expect(receiver.members[c]!.isIn, isFalse);
    }
  });

  test('multiple owners, omitted recipient, duplicates and rollback fail atomically', () {
    final g = group(b), initial = g.stamp, right = group(a)..revision = 2;
    for (final edit in <void Function(List)>[
      (m) => m[1]['r'] = Role.owner.index,
      (m) => m[0]['r'] = Role.member.index,
      (m) => m.removeAt(1),
      (m) => m.add(m.last),
      (m) => m[1].remove('p'),
      (m) => m.removeLast(),
    ]) {
      final bad = wire(right.list());
      edit(bad['m']);
      expect(g.take(a, bad), isFalse);
      expect(g.stamp, initial);
    }
  });

  test('whoever comes later does not hear the names of who left', () {
    final admin = group(a);
    remove(admin, c);
    final list = wire(admin.list());
    expect(jsonEncode(list), isNot(contains('P2')));
    // Those who were there keep it, also after a restart.
    final there = group(b);
    expect(there.take(a, list), isTrue);
    expect((there.members[c]!.name, there.members[c]!.isIn), ('P2', false));
    final saved = Group.fromJson(wire(there.toJson()));
    expect(saved.members[c]!.name, 'P2');
    // Somebody new knows that they are out, and nothing brings them back.
    for (final said in [false, true]) {
      final j = wire(admin.list());
      // Somebody may have a changed app that says the name.
      if (said) {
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

  test('damaged lists change nothing', () {
    final mine = group(d), before = mine.stamp;
    final good = wire((group(a)..revision = 2).list());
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
