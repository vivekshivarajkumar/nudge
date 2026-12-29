// IDs, signatures and the post-quantum double ratchet, without a server.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/dsa.dart';
import 'package:nudge/core/files.dart';
import 'package:nudge/core/ratchet.dart';
import 'package:nudge/core/transport.dart';
import 'package:sodium/sodium_sumo.dart';

import 'store_kit.dart';

final na = SodiumSumoInit.init() as SodiumSumo;
Account phone() => Account.fromSeed(na, na.randombytes.buf(32));

/// One side of a chat. Like the app, it reads its state from disk every time.
class Side {
  final Account me;
  final IdCard peer;
  String saved;
  Side(this.me, this.peer, Ratchet r) : saved = jsonEncode(r.toJson());
  Ratchet get ratchet => Ratchet.load(me, peer.id, jsonDecode(saved));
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
typedef Pair = ({Uint8List public, Uint8List secret});
Uint8List print_(Pair i) => Ratchet.fingerprint(i.public);
Uint8List offer(Account of, Pair i, [Uint8List? key]) =>
    Ratchet.offered(of, i.public, key ?? secret);

/// [a] has started, and [b] has not answered.
(Side, Side) begin([Account? x, Account? y]) {
  final a = x ?? phone(), b = y ?? phone();
  final invitation = Ratchet.invitation(b);
  final ra = Ratchet.answer(
    a,
    b.card,
    offer(b, invitation),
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
  expect(got.card.id, a.id);
  return (Side(a, b.card, ra), Side(b, a.card, got.ratchet));
}

/// Both know who the other one is.
(Side, Side) meet([Account? x, Account? y]) {
  final (a, b) = begin(x, y);
  expect(a.hear(b.say('')), '');
  expect(b.hear(a.say('')), '');
  expect((a.ratchet.certain, b.ratchet.certain), (true, true));
  return (a, b);
}

void main() {
  test('talks in both directions, in any language', () {
    final (a, b) = begin();
    expect(a.ratchet.opening, isTrue);
    expect(b.hear(a.say('வணக்கம்')), 'வணக்கம்');
    expect(a.hear(b.say('')), '');
    expect(a.ratchet.opening, isFalse);
    expect(b.hear(a.say('')), '');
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
    final (a, b) = begin();
    // The opening packet, the check, the turn, and one more.
    for (final (from, to) in [(a, b), (b, a), (a, b), (b, a)]) {
      final text = to.ratchet.opening ? '' : 'once';
      final packet = from.say(text), before = to.saved;
      for (var i = 0; i < packet.length; i += 5) {
        expect(to.hear(Uint8List.fromList(packet)..[i] ^= 1), isNull);
      }
      for (final n in [0, 1, 2, 1200, packet.length - 160]) {
        expect(to.hear(Uint8List.sublistView(packet, 0, n)), isNull);
      }
      expect(from.hear(packet), isNull); // sent back to its writer
      expect(to.saved, before);
      expect(to.hear(packet), text);
      expect(to.hear(packet), isNull);
    }
    final (c, _) = meet();
    expect(b.hear(c.say('stranger')), isNull);
  });

  test('an invitation needs the link it is from', () {
    final a = phone(), b = phone(), c = phone();
    final invitation = Ratchet.invitation(b), other = Ratchet.invitation(b);
    final wrong = Uint8List.fromList(List.filled(16, 8));
    Ratchet? answer(Pair i, Uint8List print, Uint8List secret) =>
        Ratchet.answer(a, b.card, offer(b, i), print: print, secret: secret);
    final ok = answer(invitation, print_(invitation), secret)!;
    // The server put another key into the mailbox, to listen in.
    expect(answer(other, print_(invitation), secret), isNull);
    final packet = ok.close([1]);
    // Not even the card of whoever starts can be read without the secret key.
    expect(latin1.decode(packet), isNot(contains(latin1.decode(a.card.ed))));
    bool opens(Account me, Pair with_, Uint8List packet, Uint8List secret) =>
        Ratchet.accept(me, with_, packet, secret: secret) != null;
    expect(opens(c, invitation, packet, secret), isFalse);
    expect(opens(b, other, packet, secret), isFalse);
    expect(opens(b, invitation, packet, wrong), isFalse);
    // Somebody changes who it says it is from.
    final forged = Uint8List.fromList(packet)
      ..[2 + Account.kemAnswerBytes] ^= 1;
    expect(opens(b, invitation, forged, secret), isFalse);
    final got = Ratchet.accept(b, invitation, packet, secret: secret)!;
    expect(got.card.id, a.id);
  });

  test('the server hands on the card and cannot read or change it', () {
    final a = phone(), b = phone(), c = phone();
    final i = Ratchet.invitation(b), got = offer(b, i);
    expect(got, hasLength(Ratchet.offerBytes));
    expect(Ratchet.offerBytes, 1328); // as the server has it
    expect(Ratchet.cardIn(a, b.id, got, secret)!.bytes, b.card.bytes);
    expect(latin1.decode(got), isNot(contains(latin1.decode(b.card.ed))));
    final wrong = Uint8List.fromList(List.filled(16, 8));
    expect(Ratchet.cardIn(a, b.id, got, wrong), isNull);
    expect(Ratchet.cardIn(a, c.id, got, secret), isNull);
    for (final n in [Account.kemPublicBytes, 1300, 1327]) {
      final bad = Uint8List.fromList(got)..[n] ^= 1;
      expect(Ratchet.cardIn(a, b.id, bad, secret), isNull);
    }
    // Whoever has the link can lock another card, but not one with this ID.
    final his = c.lockOnce(c.card.bytes, Uint8List(32), Uint8List(0));
    expect(
      Ratchet.cardIn(
        a,
        b.id,
        Uint8List.fromList([...i.public, ...his]),
        secret,
      ),
      isNull,
    );
  });

  group('an ID', () {
    test('stands for all three keys', () {
      final a = phone(), b = phone();
      expect(a.id, matches(r'^[0-9a-f]{72}$'));
      expect(IdCard.behind(a.id, a.card.bytes), isNotNull);
      for (final at in [0, 31, 32, 63, 64, 95]) {
        final other = Uint8List.fromList(a.card.bytes)..[at] ^= 1;
        expect(IdCard.behind(a.id, other), isNull);
      }
      expect(isId(a.id), isTrue);
      final last = a.id.endsWith('0') ? '1' : '0';
      expect(isId('${a.id.substring(0, 71)}$last'), isFalse);
      expect(isId(a.id.toUpperCase()), isFalse);
      expect(IdCard.read('${a.card}')!.id, a.id);
      expect((IdCard.read('x'), IdCard.read(7)), (null, null));
      expect(hashOf(a.checkKey), a.card.xw);
      expect(b.id, isNot(a.id));
    });

    test('is the same again from the same seed', () {
      final seed = na.randombytes.buf(32);
      expect(Account.fromSeed(na, seed).id, Account.fromSeed(na, seed).id);
    });

    test('signs in with both keys, in the length the server wants', () {
      final a = phone(), nonce = na.randombytes.buf(32);
      final x = a.signIn('chat.test', nonce);
      expect(x, hasLength(32 + 1952 + 32 + 64 + 3309));
      expect(x.sublist(0, 32), a.card.ed);
      expect(hashOf(x.sublist(32, 32 + 1952)), a.card.ml);
      expect(x.sublist(1984, 2016), a.card.xw);
      final said = Uint8List.fromList([
        ...utf8.encode('nudge-auth-v15\nchat.test\n${a.id}\n'),
        ...nonce,
      ]);
      expect(Dsa.good(x.sublist(32, 1984), said, x.sublist(2080)), isTrue);
      expect(
        Dsa.good(x.sublist(32, 1984), [...said, 0], x.sublist(2080)),
        isFalse,
      );
    });

    test(
      'a group handoff binds both signatures, sender, revision and successor',
      () {
        final a = phone(), b = phone();
        final proof = a.groupDecision(2, b.id);
        expect(b.validDecision(a.card, 2, b.id, proof), isTrue);
        expect(b.validDecision(a.card, 3, b.id, proof), isFalse);
        expect(b.validDecision(a.card, 2, a.id, proof), isFalse);
        expect(b.validDecision(b.card, 2, b.id, proof), isFalse);
        expect(b.validDecision(a.card, 0, '', proof), isFalse);
        for (final index in [0, 64, 64 + Dsa.publicBytes]) {
          final bytes = base64Decode(proof);
          bytes[index] ^= 1;
          expect(
            b.validDecision(a.card, 2, b.id, base64Encode(bytes)),
            isFalse,
          );
        }
      },
    );

    test('the code in person needs both halves', () {
      final a = phone(), b = phone(), eve = phone();
      final code = b.contactCode(a.id), proof = b.contactProof(a.id);
      expect(proof, hasLength(1952 + 3309));
      expect(a.matchesContact(b.card, code, null), Seen.waiting);
      final known = a.checkProof(b.card, proof)!;
      expect(a.matchesContact(b.card, code, known), Seen.right);
      // For somebody else, from somebody else, or the other way round.
      for (final (who, whose) in [(b, eve.id), (eve, a.id), (a, b.id)]) {
        expect(
          a.matchesContact(b.card, who.contactCode(whose), known),
          Seen.wrong,
        );
        expect(a.checkProof(b.card, who.contactProof(whose)), isNull);
      }
      expect(eve.checkProof(b.card, proof), isNull);
      // Somebody broke Ed25519: the first half is good, and the hash in the
      // code is about a signature with another ML-DSA key.
      final forged = eve.contactProof(a.id);
      final half = base64Url.decode(code.split(':').last).sublist(0, 64);
      final bad =
          'nudge-verify-v2:${base64UrlEncode([...half, ...hashOf(forged.sublist(1952))])}';
      expect(a.matchesContact(b.card, bad, null), Seen.waiting);
      expect(a.checkProof(b.card, forged), isNull);
      expect(a.matchesContact(b.card, bad, known), Seen.wrong);
      for (final x in ['', 'x', 'nudge-verify-v2:', '${code}A', 'A$code']) {
        expect(a.matchesContact(b.card, x, known), Seen.wrong);
      }
    });
  });

  test('whoever gets a message could have made it up', () {
    // So nobody can prove to others what was written: there is no signature,
    // and both sides have the same keys.
    final a = phone(), b = phone();
    expect(a.between(b.card), b.between(a.card));
    expect(a.between(b.card), isNot(a.between(phone().card)));
  });

  group('who starts', () {
    test('is certain after one answer each, over restarts', () {
      final (a, b) = begin();
      expect(b.ratchet.start, a.ratchet.start);
      expect((a.ratchet.startedHere, b.ratchet.startedHere), (true, false));
      expect((b.ratchet.doubt, b.ratchet.owes), (true, true));
      // Before that nothing is told to somebody who may be another one.
      expect(() => b.say('x' * 17), throwsStateError);
      // More of the first packets, before and after the answer.
      expect(b.hear(a.say('two')), 'two');
      final late = a.say('late');
      final lost = b.say(''), check = b.say('');
      expect(b.ratchet.owes, isFalse);
      // As long as all the others.
      expect(b.me.sealFor(b.peer, check), hasLength(4096));
      expect((Ratchet.isNameless(check), Ratchet.isCheck(check)), (true, true));
      expect(b.ratchet.doubt, isTrue);
      expect(a.ratchet.fits(check), isTrue);
      expect(a.hear(check), '');
      expect((a.ratchet.certain, a.ratchet.owes), (true, true));
      expect(a.hear(lost), '');
      final turn = a.say('');
      expect(a.ratchet.owes, isFalse);
      expect(b.hear(turn), '');
      expect(b.ratchet.certain, isTrue);
      expect(b.hear(late), 'late');
      for (var i = 0; i < 4; i++) {
        final x = b.say('b$i');
        expect(x[1], 0, reason: 'only the first answer has a check');
        expect(a.hear(x), 'b$i');
        expect(b.hear(a.say('a$i')), 'a$i');
      }
    });

    test('nobody else gets past it, not even with a quantum computer', () {
      // [eve] has worked out the Ed25519 key of [a], and starts as [a].
      final a = phone(), b = phone(), eve = phone();
      final i = Ratchet.invitation(b);
      Ratchet starts(Account as) => Ratchet.answer(
        as,
        b.card,
        offer(b, i),
        print: print_(i),
        secret: secret,
      )!;
      // With a key of her own for the check it is not the ID of [a].
      expect(
        Ratchet.accept(
          b,
          i,
          starts(Thief(a, eve.checkKey)).close(const []),
          secret: secret,
        ),
        isNull,
      );
      // With the real one she cannot answer.
      final hers = starts(Thief(a, a.checkKey, opens: eve));
      final got = Ratchet.accept(
        b,
        i,
        hers.close(utf8.encode('I am a')),
        secret: secret,
      )!.ratchet;
      final check = got.close(const []);
      expect(hers.open(check), isNull);
      expect(got.open(hers.close(utf8.encode('still me'))), isNotNull);
      expect(got.doubt, isTrue);
    });

    test('an answer without a check is not from whoever was asked', () {
      final (a, b) = begin();
      final packet = b.say('');
      expect(
        a.hear(Uint8List.fromList(packet)..[1] = 0),
        isNull,
        reason: 'the front is covered',
      );
      expect(a.ratchet.opening, isTrue);
    });
  });

  test('what was heard is remembered until something goes back', () {
    final (a, b) = meet();
    expect((a.ratchet.heard, b.ratchet.heard), (null, null));
    b.hear(a.say(''));
    expect(b.ratchet.heard, isNull, reason: 'empty ones need no answer');
    b.hear(a.say('x' * 17));
    expect(b.ratchet.heard, isNotNull);
    final state = b.ratchet..schedule(const Duration(minutes: 41));
    final due = state.due;
    expect(due, state.heard! + const Duration(minutes: 41).inMilliseconds);
    b.saved = jsonEncode(state.toJson());
    b.hear(a.say('y' * 17));
    expect((b.ratchet..schedule(const Duration(hours: 2))).due, due);
    b.say('');
    expect(b.ratchet.heard, isNull);
    expect(b.ratchet.due, isNull);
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
    final (a, b) = begin();
    int sealed(Uint8List packet) => a.me.sealFor(a.peer, packet).length;
    // The first packets carry a name as well, and are no longer for it.
    for (final first in [true, false]) {
      expect(a.ratchet.opening, first);
      final around = Ratchet.overhead + 48 + (first ? 112 + 1216 : 0);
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
      expect(
        sealed(
          a.say('x' * (16 + (first ? Ratchet.roomAtFirst : Ratchet.room))),
        ),
        4096,
      );
      a.hear(b.say(''));
      b.hear(a.say(''));
    }
  });

  test('the longest text that can be written fits every packet', () {
    // Room for the door key, and for what goes around a text.
    final least = Ratchet.lengths.last - Ratchet.overhead - 112 - 1216;
    expect(36000 + 16 + 4096, lessThan(least - 49));
    expect(fitsPacket('अ' * 4000), isTrue);
    expect(fitsPacket('अ' * 12001), isFalse);
    expect(fitsPacket('👨‍👩‍👧‍👦' * 4000), isFalse);
  });

  test('what is too long is refused, and costs nothing', () {
    final (a, b) = begin();
    for (final first in [true, false]) {
      final most = Ratchet.lengths.last - Ratchet.overhead - 49;
      final before = a.state;
      expect(() => a.say('x' * (most + 1)), throwsArgumentError);
      expect(a.state, before);
      final longest = 'x' * (first ? most - 112 - 1216 : most);
      expect(b.hear(a.say(longest)), longest);
      a.hear(b.say(''));
      b.hear(a.say(''));
    }
  });

  test('all pieces of a file are equally long, and come back whole', () {
    final (a, _) = meet();
    final file = '0123456789abcdef' * 2;
    final long = <int>{};
    for (final n in [1, 700, partSize - 1, partSize]) {
      final piece = Part(file, file, 17, Uint8List(n)..[0] = 7).encode();
      long.add(a.ratchet.close([...Uint8List(16), ...piece]).length);
      expect(Part.decode('', piece)!.bytes, Uint8List(n)..[0] = 7);
    }
    expect(long, hasLength(1));
    expect(Part.most, 19);
    expect(Part.fits(18, 31200), isTrue);
    expect(Part.fits(18, 31201), isFalse);
    expect(Part.fits(19, 1), isFalse);
    expect(Part(file, file, 17, Uint8List(partSize)).encode().length, 42251);
    expect(
      () => Part(file, file, 18, Uint8List(31201)).encode(),
      throwsFormatException,
    );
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
    final file = 'a' * 32;
    final packet = a.say(
      utf8.decode(Part(file, file, 17, Uint8List(partSize)).encode()),
    );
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
