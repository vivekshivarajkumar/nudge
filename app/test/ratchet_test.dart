// The post-quantum double ratchet, without a server.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/ratchet.dart';
import 'package:sodium/sodium_sumo.dart';

final na = SodiumSumoInit.init() as SodiumSumo;
Account phone() => Account.fromSeed(na, na.randombytes.buf(32));

/// One side of a chat. Like the app, it reads its state from disk every time.
class Side {
  final Account me;
  final String peer;
  String saved;
  Side(this.me, this.peer, Ratchet r) : saved = jsonEncode(r.toJson());
  Ratchet get ratchet => Ratchet.load(me, peer, jsonDecode(saved));
  Map get state => jsonDecode(saved);

  Uint8List say(String text) {
    final r = ratchet, packet = r.close(utf8.encode(text));
    saved = jsonEncode(r.toJson());
    return packet;
  }

  String? hear(Uint8List packet) {
    final r = ratchet, plain = r.open(packet);
    if (plain == null) return null;
    saved = jsonEncode(r.toJson());
    return utf8.decode(plain);
  }

  /// Somebody copies everything this phone has.
  Side robbed() => Side(me, peer, ratchet);
}

final secret = Uint8List.fromList(List.filled(16, 7));
Uint8List print_(({Uint8List public, Uint8List secret}) i) =>
    Ratchet.fingerprint(i.public);

(Side, Side) meet([Account? x, Account? y]) {
  final a = x ?? phone(), b = y ?? phone();
  final invitation = Ratchet.invitation(b);
  final ra = Ratchet.answer(
    a,
    b.id,
    invitation.public,
    print: print_(invitation),
    secret: secret,
  )!;
  final got = Ratchet.accept(
    b,
    invitation,
    ra.close(utf8.encode('hi')),
    secret: secret,
  )!;
  expect(utf8.decode(got.plain), 'hi');
  return (Side(a, b.id, ra), Side(b, a.id, got.ratchet));
}

void main() {
  test('talks in both directions, in any language', () {
    final (a, b) = meet();
    expect(a.ratchet.opening, isTrue);
    expect(b.hear(a.say('வணக்கம்')), 'வணக்கம்');
    expect(a.hear(b.say('')), '');
    expect(a.ratchet.opening, isFalse);
    for (var i = 0; i < 20; i++) {
      expect(b.hear(a.say('a$i')), 'a$i');
      expect(a.hear(b.say('b$i')), 'b$i');
    }
  });

  test('keys change on every turn, and only then', () {
    final (a, b) = meet();
    a.hear(b.say('x'));
    var root = '';
    for (var i = 0; i < 5; i++) {
      final first = a.say('1');
      expect(a.state['root'], isNot(root));
      root = a.state['root'];
      final second = a.say('2');
      expect(a.state['root'], root);
      b
        ..hear(first)
        ..hear(second);
      a.hear(b.say('back'));
      expect(a.state['root'], isNot(root));
    }
  });

  test('both write at the same time, again and again', () {
    final (a, b) = meet();
    for (var i = 0; i < 20; i++) {
      final x = [a.say('a'), a.say('aa')], y = [b.say('b'), b.say('bb')];
      expect(x.map(b.hear), ['a', 'aa']);
      expect(y.map(a.hear), ['b', 'bb']);
    }
  });

  test('changed, cut, repeated and foreign packets change nothing', () {
    final (a, b) = meet();
    for (final (from, to) in [(a, b), (b, a), (a, b)]) {
      final packet = from.say('once'), before = to.saved;
      for (var i = 0; i < packet.length; i += 5) {
        expect(to.hear(Uint8List.fromList(packet)..[i] ^= 1), isNull);
      }
      for (final n in [0, 1, 2, 1200, packet.length - 160]) {
        expect(to.hear(Uint8List.sublistView(packet, 0, n)), isNull);
      }
      expect(from.hear(packet), isNull); // sent back to its writer
      expect(to.saved, before);
      expect(to.hear(packet), 'once');
      expect(to.hear(packet), isNull);
    }
    final (c, _) = meet();
    expect(b.hear(c.say('stranger')), isNull);
  });

  test('an invitation needs the link it is from', () {
    final a = phone(), b = phone(), c = phone();
    final invitation = Ratchet.invitation(b), other = Ratchet.invitation(b);
    final wrong = Uint8List.fromList(List.filled(16, 8));
    Ratchet? answer(Uint8List key, Uint8List print, Uint8List secret) =>
        Ratchet.answer(a, b.id, key, print: print, secret: secret);
    final ok = answer(invitation.public, print_(invitation), secret)!;
    // The server put another key into the mailbox, to listen in.
    expect(answer(other.public, print_(invitation), secret), isNull);
    final packet = ok.close([1]);
    // Not even the ID of whoever starts can be read without the secret key.
    expect(
      latin1.decode(packet),
      isNot(contains(latin1.decode(keyFromId(a.id)!))),
    );
    bool opens(
      Account me,
      ({Uint8List public, Uint8List secret}) with_,
      Uint8List packet,
      Uint8List secret,
    ) => Ratchet.accept(me, with_, packet, secret: secret) != null;
    expect(opens(c, invitation, packet, secret), isFalse);
    expect(opens(b, other, packet, secret), isFalse);
    expect(opens(b, invitation, packet, wrong), isFalse);
    // Somebody changes who it says it is from.
    final forged = Uint8List.fromList(packet)
      ..[2 + Account.kemAnswerBytes] ^= 1;
    expect(opens(b, invitation, forged, secret), isFalse);
    final got = Ratchet.accept(b, invitation, packet, secret: secret)!;
    expect(got.peer, a.id);
  });

  test('whoever gets a message could have made it up', () {
    // So nobody can prove to others what was written: there is no signature,
    // and both sides have the same keys.
    final a = phone(), b = phone();
    expect(a.between(b.id), b.between(a.id));
    expect(a.between(b.id), isNot(a.between(phone().id)));
  });

  test('nothing in a packet is the same twice, and lengths say little', () {
    final (a, b) = meet();
    a.hear(b.say('x'));
    final x = a.say('ok'), y = a.say('a longer message, but not very long');
    expect(x.length, y.length);
    var same = 0;
    for (var i = 2; i < x.length; i++) {
      if (x[i] == y[i]) same++;
    }
    expect(same, lessThan(40)); // about 10 by chance
  });

  test('every packet has one of four lengths', () {
    final day = Ratchet.together;
    addTearDown(() => Ratchet.together = day);
    Ratchet.together = DateTime(2000);
    final (a, b) = meet();
    int sealed(Uint8List packet) => a.me.sealFor(a.peer, packet).length;
    // The first packets carry a name as well, and are no longer for it.
    for (final first in [true, false]) {
      expect(a.ratchet.opening, first);
      final around = Ratchet.overhead + 48 + (first ? 48 : 0);
      for (final (i, length) in Ratchet.lengths.indexed) {
        for (final n in [length - around - 1, length - around]) {
          if (n > Ratchet.lengths.last - around - 1) continue;
          final packet = a.say('x' * n);
          final fits = n < length - around ? length : Ratchet.lengths[i + 1];
          expect(sealed(packet), fits, reason: '$n');
          expect(b.hear(packet), 'x' * n);
        }
      }
      expect(sealed(a.say('')), 4096);
      a.hear(b.say('now I know you'));
    }
  });

  test('a friend with 2.0.0 gets what it can read, until they update', () {
    final (a, b) = meet();
    // As 2.0.0 fills them: up to the next multiple of 160.
    bool readable(Uint8List p, int more) =>
        (p.length - Ratchet.overhead - more) % 160 == 0;
    expect(a.ratchet.knowsLengths, isFalse);
    expect(readable(a.say('hello'), 48), isTrue);
    // [b] has seen that [a] is new, and says so with its first word.
    expect(b.ratchet.knowsLengths, isTrue);
    final word = b.say('hi');
    expect(readable(word, 0), isFalse);
    a.hear(word);
    expect(a.ratchet.knowsLengths, isTrue);
    expect(readable(a.say('good'), 0), isFalse);
  });

  test('all pieces of a file are equally long, and come back whole', () {
    final (a, _) = meet();
    final file = '0123456789abcdef' * 2;
    final long = <int>{};
    for (final n in [1, 700, partSize - 1, partSize]) {
      final piece = Part(file, file, 19, Uint8List(n)..[0] = 7).encode();
      long.add(a.ratchet.close([...Uint8List(16), ...piece]).length);
      expect(Part.decode('', piece)!.bytes, Uint8List(n)..[0] = 7);
    }
    expect(long, hasLength(1));
  });

  test('10,000 random packets: lost, late, repeated, both ways', () {
    final random = Random(7);
    for (var chat = 0; chat < 20; chat++) {
      final (a, b) = meet();
      final ways = {a: <(String, Uint8List)>[], b: <(String, Uint8List)>[]};
      final heard = <String>{};
      for (var i = 0; i < 500; i++) {
        final from = random.nextBool() ? a : b, to = from == a ? b : a;
        final text = '$chat.$i ${'x' * random.nextInt(400)}';
        final way = ways[from]!..add((text, from.say(text)));
        if (random.nextInt(10) == 0) way.removeLast(); // lost
        if (random.nextInt(3) == 0) way.shuffle(random);
        while (way.isNotEmpty && random.nextInt(4) != 0) {
          final (said, packet) = way.removeAt(0);
          expect(to.hear(packet), said);
          expect(heard.add(said), isTrue);
          if (random.nextInt(8) == 0) expect(to.hear(packet), isNull);
        }
      }
      for (final (from, to) in [(a, b), (b, a)]) {
        for (final (said, packet) in ways[from]!) {
          expect(to.hear(packet), said);
        }
      }
    }
  });

  test('thousands of lost typing hearts do not break a chat', () {
    final (a, b) = meet();
    b.hear(a.say('x'));
    final r = a.ratchet;
    for (var i = 0; i < 5000; i++) {
      r.close(const []);
    }
    final a2 = Side(a.me, a.peer, r);
    expect(b.hear(a2.say('still here')), 'still here');
    expect(a2.hear(b.say('good')), 'good');
    expect(b.hear(a2.say('yes')), 'yes');
    expect((b.state['late'] as List).length, Ratchet.mostKept);
  });

  test('the largest piece of a file fits through the server', () {
    final (a, _) = meet();
    // 30000 bytes as text, with its names around it.
    final packet = a.say('x' * (30000 * 4 ~/ 3 + 200));
    final sealed = a.me.sealFor(a.peer, packet);
    expect(base64Encode(sealed).length + 400, lessThan(64 * 1024));
  });

  // What somebody gets who records everything, and robs one phone of all its
  // keys in the middle.
  test('a robbery opens nothing from before, and little after', () {
    const each = 60;

    final (a, b) = meet();
    final toA = <Uint8List>[];
    late Side thief;
    var past = 0, future = 0;
    for (var i = 0; i < each * 2; i++) {
      if (i == each) {
        thief = a.robbed();
        past = toA.where((p) => a.robbed().hear(p) != null).length;
      }
      b.hear(a.say('a$i'));
      final packet = b.say('b$i');
      toA.add(packet);
      a.hear(packet);
      if (i >= each && thief.hear(packet) != null) future++;
    }

    expect(past, 0);
    // Healed as soon as the conversation has gone back and forth once.
    expect(future, lessThanOrEqualTo(1));
  });

  test('speed', () {
    final (a, b) = meet();
    final clock = Stopwatch()..start();
    for (var i = 0; i < 200; i++) {
      b.hear(a.say('there'));
      a.hear(b.say('and back'));
    }
    // ignore: avoid_print
    print('${clock.elapsedMicroseconds / 400000} ms to send, save and open');
  });
}
