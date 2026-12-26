import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';

enum Tone { bell, sent, nudge }

/// Original sounds, synthesised by tool/make_sounds.py.
class Sounds {
  bool enabled = true;
  final _players = <Tone, AudioPlayer>{};

  /// The last one asked for while sounds were on.
  @visibleForTesting
  Tone? last;

  Future<void> play(Tone tone) async {
    if (!enabled) return;
    last = tone;
    try {
      final p = _players.putIfAbsent(tone, AudioPlayer.new);
      await p.stop();
      await p.play(AssetSource('sounds/${tone.name}.wav'));
    } catch (_) {
      // A missing audio device must never break sending a message.
    }
  }
}
