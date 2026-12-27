// The second lock around every message, without a server.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/olm.dart';
import 'package:nudge/core/quantum.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sodium/sodium_sumo.dart';
import 'package:vodozemac/vodozemac.dart' as olm;

final na = SodiumSumoInit.init() as SodiumSumo;

/// One side of a chat. Like the app, it reads its state from disk every time.
class Side {
  final Account me;
  final String peer;
  final SharedPreferences prefs;
  Side(this.me, this.peer, this.prefs);
  OlmChannel get open => OlmChannel(me, peer, prefs);

  Future<Uint8List> say(String text) async {
    final c = open, frame = c.encrypt(text);
    await c.save();
    return frame;
  }

  Future<({Uint8List? reply, String? text})?> hear(Uint8List frame) async {
    final c = open, got = c.receive(frame, live: false);
    if (got != null) await c.save();
    return got;
  }

  Future<({int epoch, Uint8List public, bool isNew})?> offer() async {
    final c = open, o = c.quantum.offer();
    await c.save();
    return o;
  }

  Future<bool> take(({int epoch, Uint8List public, bool isNew}) o) async {
    final c = open, needs = c.quantum.take(o.epoch, o.public);
    await c.save();
    return needs;
  }

  int get epoch => open.quantum.epoch;
  Map get saved => jsonDecode(me.openLocal(prefs.getString(open.slot)!));
}

void main() {
  late Side low, high;
  setUpAll(
    () => olm.init(
      libraryPath: '${Directory.current.path}/build/olm-host/debug/',
    ),
  );
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    QuantumLock.renewAfter = 100;
    final prefs = await SharedPreferences.getInstance();
    final two = [
      for (var i = 0; i < 2; i++) Account.fromSeed(na, na.randombytes.buf(32)),
    ]..sort((a, b) => a.id.compareTo(b.id));
    low = Side(two[0], two[1].id, prefs);
    high = Side(two[1], two[0].id, prefs);
  });

  /// Connects the two, with the second lock or like an app from before it.
  Future<List<Uint8List>> meet({bool lock = true}) async {
    if (lock) expect(await low.take((await high.offer())!), isTrue);
    final c = high.open, offer = c.begin();
    await c.save();
    final pre = (await low.hear(offer))!.reply!;
    final ack = (await high.hear(pre))!.reply!;
    expect((await low.hear(ack))!.text, '');
    return [pre, ack];
  }

  test('the very first packet has both locks, in both directions', () async {
    final frames = await meet();
    expect(frames.map((f) => f.first), everyElement(QuantumLock.version));
    expect((low.epoch, high.epoch), (1, 1));
    final there = await low.say('வணக்கம்'), back = await high.say('hi');
    expect((await high.hear(there))!.text, 'வணக்கம்');
    expect((await low.hear(back))!.text, 'hi');
    // The answer is only sent until the other side is known to have it.
    expect(frames.first.length - there.length, greaterThan(1000));
  });

  test(
    'both sides use the same secret, and a different one each way',
    () async {
      await meet();
      final a = low.saved['quantum']['keys']['1'];
      final b = high.saved['quantum']['keys']['1'];
      expect(a[0], b[1]);
      expect(a[1], b[0]);
      expect(a[0], isNot(a[1]));
    },
  );

  test('changed, repeated and foreign packets are dropped', () async {
    await meet();
    final frame = await low.say('once');
    for (var i = 0; i < frame.length; i += 7) {
      expect(await high.hear(Uint8List.fromList(frame)..[i] ^= 1), isNull);
    }
    for (final n in [0, 1, 5, 6, 20]) {
      expect(await high.hear(Uint8List.sublistView(frame, 0, n)), isNull);
    }
    expect((await high.hear(frame))!.text, 'once');
    expect(await high.hear(frame), isNull);
    // Wrapped setup frames are not accepted either.
    final odd = low.open.quantum.close(Uint8List.fromList([0x82, 2]));
    expect(await high.hear(odd), isNull);
  });

  test('a chat from before it upgrades by itself', () async {
    final frames = await meet(lock: false);
    expect(frames.map((f) => f.first), everyElement(0x82));
    expect(low.saved.containsKey('quantum'), isFalse);
    final late = await high.say('sent before the upgrade');
    final offer = (await high.offer())!;
    expect((await high.offer())!.public, offer.public, reason: 'the same one');
    expect(await low.take(offer), isTrue);
    expect((await low.hear(late))!.text, 'sent before the upgrade');
    // The answer is lost twice. It comes along with every message until then.
    await low.say('lost');
    await low.say('lost too');
    expect((await high.hear(await low.say('third')))!.text, 'third');
    expect(high.epoch, 1);
    expect((await low.hear(await high.say('ok')))!.text, 'ok');
    expect(await low.take(offer), isFalse, reason: 'an old offer sent again');
    expect(low.epoch, 1);
  });

  test('an app from before it is never sent locked packets', () async {
    await meet(lock: false);
    await high.offer(); // which the old app ignores
    final frame = await high.say('plain Olm');
    expect(frame.first, 0x82);
    expect((await low.hear(frame))!.text, 'plain Olm');
  });

  test('the secret is renewed and old ones are thrown away', () async {
    QuantumLock.renewAfter = 4;
    await meet();
    final seen = <String>{};
    for (var epoch = 2; epoch < 6; epoch++) {
      while (await high.offer() == null) {
        expect((await low.hear(await high.say('x')))!.text, 'x');
      }
      final crossing = await high.say('crossing');
      expect(await low.take((await high.offer())!), isTrue);
      final first = await low.say('new');
      expect((await low.hear(crossing))!.text, 'crossing');
      expect((await high.hear(first))!.text, 'new');
      expect((await low.hear(await high.say('y')))!.text, 'y');
      expect((low.epoch, high.epoch), (epoch, epoch));
      for (final s in [low, high]) {
        final q = s.saved['quantum'];
        expect((q['keys'] as Map).keys, ['${epoch - 1}', '$epoch']);
        expect(q.containsKey('offer') || q.containsKey('answer'), isFalse);
      }
      expect(seen.add(low.saved['quantum']['keys']['$epoch'][0]), isTrue);
    }
  });

  test('hellos survive the trip and nonsense does not', () {
    final door = na.randombytes.buf(16);
    final public = na.randombytes.buf(Account.kemPublicBytes);
    final all = Hello(
      asks: true,
      asksKey: true,
      door: (turn: 70000, door: door),
      key: (epoch: 3, public: public),
    ).encode();
    final back = Hello.decode(all)!;
    expect(back.asksKey, isTrue);
    expect((back.asks, back.door!.turn, back.key!.epoch), (true, 70000, 3));
    expect(back.door!.door, door);
    expect(back.key!.public, public);
    for (var n = 0; n < all.length; n++) {
      expect(Hello.decode(all.sublist(0, n)), isNull);
    }
    expect(Hello.decode(Uint8List.fromList([...all, 0])), isNull);
    expect(Hello.decode(utf8.encode('{"v":1}')), isNull);
  });
}
