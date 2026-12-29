import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/crypto.dart';
import 'package:nudge/core/models.dart';
import 'package:nudge/core/ratchet.dart';
import 'package:nudge/core/transport.dart';
import 'package:sodium/sodium_sumo.dart';

void main() {
  test(
    'Python and Dart exchange a sealed opening, check, text and receipt',
    () async {
      final na = SodiumSumoInit.init() as SodiumSumo;
      final a = Account.fromSeed(na, na.randombytes.buf(32));
      final b = Account.fromSeed(na, Uint8List.fromList(List.filled(32, 9)));
      final python = await Process.start('python3', [
        '../conformance/peer.py',
        Platform.environment['TK_SODIUM'] ??
            'build/native_assets/macos/libsodium.dylib',
      ]);
      addTearDown(() => python.kill());
      python.stderr.transform(utf8.decoder).listen(printOnFailure);
      final lines = StreamIterator(
        python.stdout.transform(utf8.decoder).transform(const LineSplitter()),
      );
      Future<Uint8List> exchange(List<int> bytes) async {
        python.stdin.writeln(base64Encode(bytes));
        expect(await lines.moveNext(), isTrue);
        return base64Decode(lines.current);
      }

      final offer = await exchange(b.card.bytes);
      final r = Ratchet.answer(
        a,
        b.card,
        offer,
        print: hashOf(offer.sublist(0, 1216)),
        secret: Uint8List.fromList(List.generate(16, (i) => i)),
      )!;
      Future<Uint8List> send(Message m) async {
        final sealed = a.sealFor(
          b.card,
          r.close([...Uint8List(16), ...Envelope.encode(m, 'A', '')]),
        );
        final reply = await exchange(sealed);
        return r.open(a.unseal(reply)!)!.sublist(16);
      }

      expect(await send(Message(MsgKind.hello, '24', mine: true)), isEmpty);
      final m = Message(MsgKind.text, 'hello 🌿', mine: true);
      final note = Note.decode(b.id, await send(m))!;
      expect((note.kind, note.body), (NoteKind.seen, m.id));
      expect(await python.exitCode, 0);
    },
    skip: !Platform.isMacOS && !Platform.environment.containsKey('TK_SODIUM'),
  );
}
