import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// The Android side: see AppEngine.kt. Every call does nothing on iPhone.
class Phone {
  static const _channel = MethodChannel('nudge/android');

  /// Tests may change it.
  static bool android = Platform.isAndroid;

  static Future<T?> _ask<T>(String method, [Object? args]) async {
    if (!android) return null;
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Keeps receiving while the app is closed.
  static Future<void> stayConnected(bool on) => _ask('stayConnected', on);

  /// False when Android may cut the connection to save battery.
  static Future<bool> get batteryFree async =>
      await _ask<bool>('batteryFree') ?? true;
  static Future<void> askBatteryFree() => _ask('askBatteryFree');

  /// Leads every web page to this port on the phone, or directly again with
  /// null. False when Android's web view is too old for it.
  static Future<bool> pagesThrough(int? port) async =>
      await _ask<bool>('pagesThrough', port) ?? false;

  /// Takes from a page what would tell a website the address past a proxy.
  static Future<bool> quietPage(int view) async =>
      await _ask<bool>('quietPage', view) ?? false;

  static Future<void> haptic(String kind) => _ask('haptic', kind);

  /// `ok`, `empty` when no finger was added to the phone, else `none`.
  static Future<String> get fingerprint async =>
      await _ask<String>('fingerprint') ?? 'none';

  /// Shows Android's own box: `ok`, `cancel`, `locked` or `changed`. A finger
  /// locks [seal] away, or gets [open] out again.
  static Future<(String, Uint8List?)> askFingerprint({
    Uint8List? seal,
    Uint8List? open,
  }) async {
    final got = await _ask<Map>('askFingerprint', {'seal': seal, 'open': open});
    final data = got?['data'] as Uint8List?;
    // What Android sends is read-only, and a key has to be wiped after use.
    return (
      got?['answer'] as String? ?? 'cancel',
      data == null ? null : Uint8List.fromList(data),
    );
  }

  /// Milliseconds since the phone was switched on. Nobody can set that clock.
  static Future<int> get uptime async =>
      await _ask<int>('uptime') ?? DateTime.now().millisecondsSinceEpoch;

  /// How often the phone was started, and the milliseconds since.
  static Future<(int, int)> get clock async =>
      switch (await _ask<List>('clock')) {
        [final int boot, final int up] => (boot, up),
        _ => (0, DateTime.now().millisecondsSinceEpoch),
      };

  /// What this app has used so far, by Android's own count, and how the phone
  /// is right now.
  static Future<Map<String, Object?>?> get power async =>
      (await _ask<Map>('power'))?.cast<String, Object?>();

  /// The kind of phone and the version of the app.
  static Future<Map<String, Object?>?> get about async =>
      (await _ask<Map>('about'))?.cast<String, Object?>();

  /// Copies without showing the words in Android's preview.
  static Future<void> copySecret(String text) => android
      ? _ask('copySecret', text)
      : Clipboard.setData(ClipboardData(text: text));

  /// Where the app keeps its files.
  static Future<String> get filesDir async =>
      await _ask<String>('filesDir') ??
      '${(await getApplicationSupportDirectory()).path}/sealed';

  /// `ok`, or `ask` while Android asks for the microphone, `no` when it is
  /// switched off for good, and null when it is in use.
  static Future<String?> recordStart() => _ask<String>('recordStart');
  static Future<int> recordLevel() async => await _ask<int>('recordLevel') ?? 0;
  static Future<String?> recordStop() => _ask<String>('recordStop');
  static Future<void> recordCancel() => _ask('recordCancel');

  /// Lets the user choose pictures or pack files. Null when nothing was.
  static Future<List<(String, List<Uint8List>)>?> pickStickers() =>
      _stickers('pickStickers');

  /// What another app just shared.
  static Future<List<(String, List<Uint8List>)>?> takeStickers() =>
      _stickers('takeStickers');

  /// Packs with their names, then single pictures together under no name.
  /// The phone hands over one file at a time: all at once was too much for it.
  static Future<List<(String, List<Uint8List>)>?> _stickers(String how) async {
    final count = await _ask<int>(how);
    if (count == null) return null;
    final packs = <(String, List<Uint8List>)>[], single = <Uint8List>[];
    for (var i = 0; i < count; i++) {
      final m = await _ask<Map<Object?, Object?>>('readStickers', i);
      if (m == null) continue;
      final name = m['name'] as String;
      final files = (m['files'] as List).cast<Uint8List>();
      name.isEmpty ? single.addAll(files) : packs.add((name, files));
    }
    return [...packs, if (single.isNotEmpty) ('', single)];
  }

  static Future<bool> protectMedia(bool active) async =>
      await _ask<bool>('protectMedia', active) ?? false;
  static Future<List?> videoInfo(Uint8List bytes) =>
      _ask<List>('videoInfo', bytes);
  static Future<int?> startVideo(Uint8List bytes, {required bool limited}) =>
      _ask<int>('startVideo', {'bytes': bytes, 'limited': limited});
  static Future<List?> videoControl(
    int id,
    String action, [
    int position = 0,
  ]) => _ask<List>('videoControl', {
    'id': id,
    'action': action,
    'position': position,
  });

  static Future<String> galleryAccess(String mode) async =>
      await _ask<String>('galleryAccess', mode) ?? 'denied';
  static Future<List?> galleryPage(int offset) =>
      _ask<List>('galleryPage', offset);
  static Future<Uint8List?> galleryThumb(int id, bool video) =>
      _ask<Uint8List>('galleryThumb', {'id': id, 'video': video});
  static Future<Object?> galleryPick(int id, bool video) =>
      _ask<Object>('galleryPick', {'id': id, 'video': video});
  static Future<Object?> chatCamera() => _ask<Object>('chatCamera');
  static Future<void> appSettings() => _ask('appSettings');

  /// One file, false when it could not be read, null when none was chosen.
  static Future<Object?> pickDocument() => _ask<Object>('pickDocument');
  static Future<bool?> saveDocument(String name, Uint8List bytes) =>
      _ask<bool>('saveDocument', {'name': name, 'bytes': bytes});

  static Future<Uint8List?> pickPhoto() => _ask<Uint8List>('pickPhoto');

  static Future<Uint8List?> jpeg(ui.Image image) async {
    final pixels = await image.toByteData();
    if (pixels == null) return null;
    return _ask<Uint8List>('jpeg', {
      'pixels': pixels.buffer.asUint8List(),
      'width': image.width,
      'height': image.height,
    });
  }

  static Future<int?> get versionCode => _ask<int>('versionCode');
  static Future<String?> get updatesDir => _ask<String>('updatesDir');
  static Future<bool> get canInstall async =>
      await _ask<bool>('canInstall') ?? false;
  static Future<void> askInstall() => _ask('askInstall');
  static Future<void> install(String apk) => _ask('install', apk);
}
