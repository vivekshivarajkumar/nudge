import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

typedef _Bytes = Pointer<Uint8>;

/// ML-DSA-65, signatures that a quantum computer cannot forge. It is in the
/// same library as Tor, see tor/src/sign.rs, because libsodium has none.
class Dsa {
  static const publicBytes = 1952, signatureBytes = 3309;

  /// On this Mac only for tests, made by tool/build-tor.sh mac.
  static String library = Platform.isAndroid
      ? 'libnudge_tor.so'
      : Platform.environment['NUDGE_LIBRARY'] ??
            'build/tor/target/aarch64-apple-darwin/release/libnudge_tor.dylib';
  static final _in = Platform.isIOS
      ? DynamicLibrary.process()
      : DynamicLibrary.open(library);

  static final _public = _in
      .lookupFunction<
        Int32 Function(_Bytes, _Bytes),
        int Function(_Bytes, _Bytes)
      >('nudge_dsa_public');
  static final _sign = _in
      .lookupFunction<
        Int32 Function(_Bytes, _Bytes, _Bytes, Size, _Bytes),
        int Function(_Bytes, _Bytes, _Bytes, int, _Bytes)
      >('nudge_dsa_sign');
  static final _good = _in
      .lookupFunction<
        Int32 Function(_Bytes, _Bytes, Size, _Bytes),
        int Function(_Bytes, _Bytes, int, _Bytes)
      >('nudge_dsa_good');

  static _Bytes _copy(Arena a, List<int> bytes) =>
      a<Uint8>(bytes.length + 1)..asTypedList(bytes.length).setAll(0, bytes);

  static Uint8List public(Uint8List seed) {
    if (seed.length != 32) throw ArgumentError('Not a seed');
    return using((a) {
      final s = _copy(a, seed), out = a<Uint8>(publicBytes);
      final done = _public(s, out);
      s.asTypedList(32).fillRange(0, 32, 0);
      if (done != 1) throw StateError('No key');
      return Uint8List.fromList(out.asTypedList(publicBytes));
    });
  }

  /// [random] is 32 fresh bytes, or zeros for a signature that is always the
  /// same. Both are in the standard.
  static Uint8List sign(Uint8List seed, Uint8List random, List<int> message) {
    if (seed.length != 32 || random.length != 32) throw ArgumentError();
    return using((a) {
      final s = _copy(a, seed), out = a<Uint8>(signatureBytes);
      final done = _sign(
        s,
        _copy(a, random),
        _copy(a, message),
        message.length,
        out,
      );
      s.asTypedList(32).fillRange(0, 32, 0);
      if (done != 1) throw StateError('Not signed');
      return Uint8List.fromList(out.asTypedList(signatureBytes));
    });
  }

  static bool good(List<int> public, List<int> message, List<int> signature) {
    if (public.length != publicBytes || signature.length != signatureBytes) {
      return false;
    }
    return using(
      (a) =>
          _good(
            _copy(a, public),
            _copy(a, message),
            message.length,
            _copy(a, signature),
          ) ==
          1,
    );
  }
}
