import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

import '../core/files.dart';
import 'voice.dart';

/// Plays one voice message at a time.
class VoicePlayer extends ChangeNotifier {
  AudioPlayer? _player;
  String? _id;
  var _playing = false;
  var _at = Duration.zero;

  bool isPlaying(String id) => _playing && _id == id;

  /// How far it is, 0 to 1. Zero for all the others.
  double progress(String id, Duration length) => _id != id
      ? 0
      : (_at.inMilliseconds / length.inMilliseconds.clamp(1, 1 << 30))
            .clamp(0, 1)
            .toDouble();

  /// False when the sound is not on this phone.
  Future<bool> toggle(Files files, String id, Voice v) async {
    if (_id == id) {
      final p = _player!;
      _playing ? await p.pause() : await p.resume();
      _playing = !_playing;
      notifyListeners();
      return true;
    }
    final bytes = await files.read(id, v.parts);
    return bytes != null && await _start(id, bytes);
  }

  /// Starts a sticker's voice from the beginning, or stops it.
  Future<bool> sticker(String id, Uint8List sound) async {
    if (_id != id) return _start(id, sound);
    stop();
    return true;
  }

  Future<bool> _start(String id, Uint8List bytes) async {
    final p = _player ??= _make();
    try {
      await p.stop();
      _id = id;
      _at = Duration.zero;
      _playing = true;
      notifyListeners();
      await p.play(BytesSource(bytes));
    } catch (_) {
      _end();
      return false;
    }
    return true;
  }

  AudioPlayer _make() => AudioPlayer()
    ..onPositionChanged.listen((d) {
      if (!_playing) return;
      _at = d;
      notifyListeners();
    })
    ..onPlayerComplete.listen((_) => _end());

  void _end() {
    _playing = false;
    _at = Duration.zero;
    _id = null;
    notifyListeners();
  }

  void stop() {
    if (_id == null) return;
    _player?.stop();
    _end();
  }
}
