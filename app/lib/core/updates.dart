import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'chat_server.dart';
import 'crypto.dart';
import 'phone.dart';

/// A newer APK, announced and signed by whoever holds the release key.
class Update {
  final int code, size;
  final String version, notes, sha256;
  const Update(this.code, this.version, this.notes, this.size, this.sha256);
}

/// Updates the app without a store. The server is not trusted: an update
/// counts only when signed with the release key, and Android then checks that
/// the APK has the same signature as the installed app.
class Updates extends ChangeNotifier {
  final Account account;
  final Uri server;
  final String releaseKey;
  Updates(this.account, this.server, this.releaseKey);

  /// Set with --dart-define=UPDATE_KEY=<public key>. Null when not set.
  /// They come from Nudge's own server, whichever one the chats use.
  static Updates? fromBuild(Account account) {
    final chat = ChatServer.main?.socket;
    const key = String.fromEnvironment('UPDATE_KEY');
    if (key.isEmpty || chat == null) return null;
    return Updates(
      account,
      chat.replace(scheme: chat.scheme == 'wss' ? 'https' : 'http', path: '/'),
      key,
    );
  }

  static const _maxSize = 200 << 20;

  /// The newer version, if there is one.
  Update? offer;

  /// How much is downloaded, while it is downloading.
  double? part;

  /// Checked and waiting for a tap on Install.
  File? ready;
  String? problem;

  /// Put away with the cross, until the next version or a manual check.
  var hidden = false;
  var _allowing = false;
  DateTime? _checked;

  /// The app can stay open for days, so it looks again now and then.
  Future<void> lookSometimes() async {
    final last = _checked;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(hours: 3)) {
      return;
    }
    await look();
  }

  /// True for a verified update, null if no verified result is available.
  Future<bool?> look({bool asked = false}) async {
    if (asked && hidden && offer != null) {
      hidden = false;
      notifyListeners();
    }
    if (part != null) return true;
    final mine = await Phone.versionCode;
    final raw = await _get(server.resolve('update/latest'), 64 << 10);
    if (part != null) return true;
    final u = raw == null ? null : read(utf8.decode(raw, allowMalformed: true));
    // Keep the last verified offer available if the latest check failed.
    if (mine == null || u == null) return offer == null ? null : true;
    _checked = DateTime.now();
    final newer = u.code > mine;
    if (!newer || u.code != offer?.code) {
      offer = newer ? u : null;
      ready = null;
      problem = null;
      hidden = false;
    }
    if (asked) hidden = false;
    notifyListeners();
    return newer;
  }

  void hide() {
    hidden = true;
    notifyListeners();
  }

  /// Runs beside the chats. Nothing opens or closes when it is done.
  Future<void> download() async {
    final u = offer;
    if (u == null || part != null) return;
    part = 0;
    problem = null;
    notifyListeners();
    try {
      ready = await _fetch(u);
    } on Object {
      problem = 'The download stopped. Check your connection.';
    }
    part = null;
    notifyListeners();
  }

  /// Opens Android's installer. Only ever after a tap.
  Future<void> install() async {
    final file = ready;
    if (file == null) return;
    if (!file.existsSync()) {
      ready = null; // Android cleared the cache.
      return download();
    }
    if (await Phone.canInstall) return Phone.install(file.path);
    _allowing = true;
    problem = 'Allow Nudge to install apps, then come back.';
    notifyListeners();
    await Phone.askInstall();
  }

  /// Back from Android's settings: carry on where they left off.
  Future<void> cameBack() async {
    if (_allowing) {
      _allowing = false;
      if (await Phone.canInstall) {
        problem = null;
        notifyListeners();
        return install();
      }
    }
    await lookSometimes();
  }

  /// Null unless the release key signed exactly this text.
  Update? read(String answer) {
    try {
      final j = jsonDecode(answer) as Map<String, dynamic>;
      final text = j['manifest'] as String;
      final ok = account.verify(
        base64Decode(j['sig'] as String),
        utf8.encode('nudge-update-v1\n$text'),
        releaseKey,
      );
      if (!ok) return null;
      final m = jsonDecode(text) as Map<String, dynamic>;
      final u = Update(
        m['code'],
        m['version'],
        m['notes'],
        m['size'],
        m['sha256'],
      );
      return u.size > 0 && u.size <= _maxSize ? u : null;
    } on Object {
      return null; // Anything malformed is simply not an update.
    }
  }

  /// The checked APK, downloaded now or earlier.
  Future<File> _fetch(Update u) async {
    final dir = Directory((await Phone.updatesDir)!);
    final file = File('${dir.path}/nudge-${u.code}.apk');
    if (file.existsSync() && await _matches(file, u)) return file;
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(
        server.resolve('update/apk/${u.code}'),
      );
      final answer = await request.close();
      if (answer.statusCode != 200) throw const HttpException('not available');
      final out = file.openWrite();
      var got = 0;
      try {
        await for (final bytes in answer.timeout(const Duration(seconds: 30))) {
          got += bytes.length;
          if (got > u.size) throw const HttpException('wrong size');
          out.add(bytes);
          final now = got / u.size;
          if (now - part! >= .01) {
            part = now;
            notifyListeners();
          }
        }
      } finally {
        await out.close();
      }
      if (!await _matches(file, u)) {
        file.deleteSync();
        throw const HttpException('damaged download');
      }
    } finally {
      client.close(force: true);
    }
    return file;
  }

  Future<bool> _matches(File file, Update u) async =>
      file.lengthSync() == u.size &&
      '${await sha256.bind(file.openRead()).first}' == u.sha256;

  Future<Uint8List?> _get(Uri uri, int max) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final answer = await (await client.getUrl(uri)).close();
      if (answer.statusCode != 200) return null;
      final all = BytesBuilder();
      await for (final part in answer.timeout(const Duration(seconds: 10))) {
        all.add(part);
        if (all.length > max) return null;
      }
      return all.takeBytes();
    } on Exception {
      return null; // Offline. It will ask again next time.
    } finally {
      client.close(force: true);
    }
  }
}
