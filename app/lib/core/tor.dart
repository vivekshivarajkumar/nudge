import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:ffi/ffi.dart';

/// The Tor part of the app, see tor/src/lib.rs. It opens a tunnel on this
/// phone that leads into Tor and nowhere else.
class Tor {
  /// Tests set another one.
  static String library = 'libnudge_tor.so';

  static DynamicLibrary _open() => DynamicLibrary.open(library);

  /// False on an iPhone, and in builds without it.
  /// Tests may change it.
  static bool here = () {
    try {
      return _open().providesSymbol('nudge_tor_start');
    } catch (_) {
      return false;
    }
  }();

  /// Where the tunnel is, or 0. Tor itself takes a little longer.
  static Future<int> start(String folder, String password) {
    final library = Tor.library;
    return Isolate.run(() {
      Tor.library = library;
      final run = _open()
          .lookupFunction<
            Uint16 Function(Pointer<Utf8>, Pointer<Utf8>),
            int Function(Pointer<Utf8>, Pointer<Utf8>)
          >('nudge_tor_start');
      return using(
        (a) => run(
          folder.toNativeUtf8(allocator: a),
          password.toNativeUtf8(allocator: a),
        ),
      );
    });
  }

  static Future<void> stop(String folder) {
    final library = Tor.library;
    return Isolate.run(() {
      Tor.library = library;
      _open().lookupFunction<Void Function(), void Function()>(
        'nudge_tor_stop',
      )();
      // Which way it went into Tor is nobody's business any more.
      final d = Directory(folder);
      if (d.existsSync()) d.deleteSync(recursive: true);
    });
  }

  /// From 0 to 100, and -1 when it is off.
  static int get ready => _open()
      .lookupFunction<Int32 Function(), int Function()>('nudge_tor_ready')();
}
