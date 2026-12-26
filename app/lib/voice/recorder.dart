import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';

import '../core/haptics.dart';
import '../core/phone.dart';
import 'voice.dart';

/// Hold to talk and let go to send, or tap once and talk hands-free.
class Recorder extends ChangeNotifier with WidgetsBindingObserver {
  /// The sound, its length and its loudness on the way.
  final void Function(List<int> bytes, Duration length, List<int> wave) onDone;
  final ValueChanged<String> onProblem;
  Recorder({required this.onDone, required this.onProblem}) {
    WidgetsBinding.instance.addObserver(this);
  }

  static const _tap = Duration(milliseconds: 350);
  static const cancelAt = -90.0;

  final levels = <double>[];
  final _clock = Stopwatch();
  Timer? _ticks;
  var _on = false, _held = false, _starting = false, _gone = false;

  bool get on => _on;

  /// Recording without a finger on the button.
  bool get handsFree => _on && !_held;
  Duration get length => _clock.elapsed;

  /// How far the finger has moved to the left, zero or less.
  double slide = 0;

  Future<void> down() async {
    if (_on || _starting) return;
    _held = _starting = true;
    slide = 0;
    levels.clear();
    final said = await Phone.recordStart();
    _starting = false;
    if (said != 'ok') {
      _held = false;
      if (_gone || said == 'ask') return;
      return onProblem(
        said == 'no'
            ? 'Turn on the microphone for Nudge in Android settings'
            : 'The microphone is busy',
      );
    }
    if (_gone) return Phone.recordCancel();
    Haptics.play(Haptic.tick);
    _on = true;
    _clock
      ..reset()
      ..start();
    _ticks = Timer.periodic(const Duration(milliseconds: 70), (_) async {
      final loud = await Phone.recordLevel();
      if (!_on) return;
      // Ears hear steps in loudness, not in pressure.
      levels.add(sqrt(loud / 32767).clamp(0, 1).toDouble());
      notifyListeners();
      if (_clock.elapsed >= Voice.longest) finish();
    });
    notifyListeners();
  }

  void move(double dx) {
    if (!_on || !_held) return;
    slide = min(0, dx);
    slide < cancelAt ? cancel() : notifyListeners();
  }

  void up() {
    final held = _held;
    _held = false;
    if (!_on || !held) return;
    // A short press leaves it running, hands-free.
    _clock.elapsed < _tap ? notifyListeners() : finish();
  }

  Future<void> finish() async {
    if (!_on) return;
    final length = _clock.elapsed, wave = Voice.waveOf(levels);
    _stop();
    final path = await Phone.recordStop();
    if (path == null) {
      if (!_gone) onProblem('That was not recorded. Try again');
      return;
    }
    final file = File(path);
    final bytes = await file.readAsBytes();
    await file.delete(); // it lives on encrypted
    if (length.inMilliseconds >= 400 && !_gone) onDone(bytes, length, wave);
  }

  void cancel() {
    if (!_on) return;
    _stop();
    Haptics.play(Haptic.tap);
    Phone.recordCancel();
  }

  void _stop() {
    _on = _held = false;
    _ticks?.cancel();
    _clock.stop();
    if (!_gone) notifyListeners();
  }

  /// Never listens while the app is out of sight.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) cancel();
  }

  @override
  void dispose() {
    _gone = true;
    cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
