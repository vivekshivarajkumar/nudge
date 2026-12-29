import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Tells the kernel to give this app no more UDP, until it is started again.
///
/// Tor only carries TCP. A web page can make calls to other computers with UDP
/// (WebRTC), which go past every proxy and tell the phone's address. Hiding
/// that from its scripts is not enough: a frame made by a script has it again.
/// So the network itself refuses. Nothing else in the app needs UDP: Android
/// looks up names in a process of its own.
class OnlyTcp {
  static bool? _done;
  static var _silent = false;

  /// False when the phone does not let it. Then no page may take Tor.
  static bool get on => (_done ??= _ask()) && _silent;

  /// Whether Android may look up names for this app. A web page can ask for
  /// that early, and Android's web view does it past the proxy, so the network
  /// here would see where somebody goes. Tor looks up names at its other end.
  ///
  /// Android's C library asks the system for a name unless this is set. Then
  /// it asks by itself, which needs a server it does not have, and UDP.
  static void names(bool allowed) {
    if (!Platform.isAndroid) return;
    final libc = DynamicLibrary.process();
    using((a) {
      final key = 'ANDROID_DNS_MODE'.toNativeUtf8(allocator: a);
      if (allowed) {
        libc.lookupFunction<
          Int Function(Pointer<Utf8>),
          int Function(Pointer<Utf8>)
        >('unsetenv')(key);
        _silent = false;
      } else {
        _silent =
            libc.lookupFunction<
              Int Function(Pointer<Utf8>, Pointer<Utf8>, Int),
              int Function(Pointer<Utf8>, Pointer<Utf8>, int)
            >('setenv')(key, 'local'.toNativeUtf8(allocator: a), 1) ==
            0;
      }
    });
  }

  static bool _ask() {
    if (!Platform.isAndroid) return false;
    final (int arch, int socket, int seccomp) = switch (Abi.current()) {
      Abi.androidArm64 => (0xc00000b7, 198, 277),
      Abi.androidArm => (0x40000028, 281, 383),
      _ => (0, 0, 0),
    };
    if (arch == 0) return false;
    // Reads the call as {number, arch, address, arguments of 8 bytes each}.
    const load = 0x20, equal = 0x15, and = 0x54, answer = 0x06;
    const allow = 0x7fff0000, refuse = 0x00050000 | 1; // "not permitted"
    // What to do, where to when it is so, where to when it is not, with what.
    final rules = <(int, int, int, int)>[
      (load, 0, 0, 4),
      (equal, 0, 8, arch), // not ours: allowed
      (load, 0, 0, 0),
      (equal, 0, 6, socket),
      (load, 0, 0, 16), // the family
      (equal, 1, 0, 2), // IPv4
      (equal, 0, 3, 10), // IPv6
      (load, 0, 0, 24), // the kind, without its flags
      (and, 0, 0, 0xf),
      (equal, 1, 0, 2), // datagrams
      (answer, 0, 0, allow),
      (answer, 0, 0, refuse),
    ];
    final libc = DynamicLibrary.process();
    return using((a) {
      final code = a<Uint8>(rules.length * 8);
      final data = code
          .asTypedList(rules.length * 8)
          .buffer
          .asByteData(code.asTypedList(rules.length * 8).offsetInBytes);
      for (final (i, (what, yes, no, value)) in rules.indexed) {
        data
          ..setUint16(i * 8, what, Endian.host)
          ..setUint8(i * 8 + 2, yes)
          ..setUint8(i * 8 + 3, no)
          ..setUint32(i * 8 + 4, value, Endian.host);
      }
      final all = a<_Rules>();
      all.ref
        ..length = rules.length
        ..code = code;
      final prctl = libc
          .lookupFunction<
            Int Function(
              Int,
              UnsignedLong,
              UnsignedLong,
              UnsignedLong,
              UnsignedLong,
            ),
            int Function(int, int, int, int, int)
          >('prctl');
      final call = libc
          .lookupFunction<
            Long Function(
              Long,
              VarArgs<(UnsignedLong, UnsignedLong, Pointer<_Rules>)>,
            ),
            int Function(int, int, int, Pointer<_Rules>)
          >('syscall');
      // No new rights first, or the kernel does not take rules from an app.
      // Then for every thread there is, or for none.
      return prctl(38, 1, 0, 0, 0) == 0 && call(seccomp, 1, 1, all) == 0;
    });
  }
}

final class _Rules extends Struct {
  @UnsignedShort()
  external int length;
  external Pointer<Uint8> code;
}
