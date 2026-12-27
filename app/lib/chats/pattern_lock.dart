import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/vault.dart';
import '../looks/bubble/bubble.dart';
import '../widgets/common.dart' show toast;

/// Shown behind the chat card, which slides away when the mascot is tapped.
class PatternLock extends StatefulWidget {
  /// Room it needs above the lowered card.
  static double height(Store store) => store.fingerReady ? 418 : 350;
  final VoidCallback onClose;

  /// Only asks who you are and opens nothing.
  final bool check;

  /// Gets the key after a [check], and has to wipe it.
  final void Function(Uint8List key)? onKey;

  /// Offers the fingerprint too, when it is switched on.
  final bool finger;
  const PatternLock({
    super.key,
    required this.onClose,
    this.check = false,
    this.onKey,
    this.finger = true,
  });
  @override
  State<PatternLock> createState() => _PatternLockState();
}

/// Asks for the pattern or a finger, and opens nothing by itself. Without a
/// pattern yet, it lets you set one.
Future<bool> askWho(
  BuildContext context, {
  bool finger = true,
  void Function(Uint8List key)? onKey,
}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      // The lock is drawn in onBackdrop, which only Bubble can read on strong.
      backgroundColor: context.skin.kit is BubbleKit
          ? context.skin.strong
          : context.skin.backdrop.last,
      enableDrag: false, // drawing downwards must not close it
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: PatternLock(
                  check: true,
                  finger: finger,
                  onKey: onKey,
                  onClose: () => Navigator.pop(sheet, true),
                ),
              ),
            ],
          ),
        ),
      ),
    ) ??
    false;

class _PatternLockState extends State<PatternLock> {
  static const _side = 276.0, _cell = _side / 3;
  final _dots = <int>[];
  List<int>? _first;
  Offset? _finger;
  String? _error;
  var _drawing = false, _busy = false;

  /// Seconds to wait after too many wrong patterns.
  var _wait = 0;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _lookAtClock();
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _lookAtClock() async {
    final left = await StoreScope.read(context).tries.left();
    if (!mounted) return;
    setState(() => _wait = left);
    _clock?.cancel();
    if (left > 0) _clock = Timer(const Duration(seconds: 1), _lookAtClock);
  }

  Offset _centre(int i) => Offset((i % 3 + .5) * _cell, (i ~/ 3 + .5) * _cell);

  void _touch(Offset p) {
    for (var i = 0; i < 9; i++) {
      if (_dots.contains(i) || (_centre(i) - p).distance > 27) continue;
      if (_dots.isNotEmpty) {
        // Dragging straight across a dot picks it up too.
        final last = _dots.last;
        final dx = last % 3 + i % 3, dy = last ~/ 3 + i ~/ 3;
        if (dx.isEven && dy.isEven) {
          final mid = dy ~/ 2 * 3 + dx ~/ 2;
          if (!_dots.contains(mid)) _dots.add(mid);
        }
      }
      _dots.add(i);
      Haptics.play(Haptic.tick);
    }
    setState(() => _finger = p);
  }

  Future<void> _done() async {
    if (!_drawing) return;
    final store = StoreScope.read(context);
    final drawn = List.of(_dots);
    String? error;
    if (drawn.length < 4) {
      error = 'Connect at least 4 dots';
    } else if (store.hasPattern) {
      if (await _slowly(() => _right(store, drawn))) return;
      error = 'Wrong pattern, try again';
    } else if (_first == null) {
      _first = drawn;
    } else if (_first!.join() == drawn.join()) {
      final saved = await _slowly(() async {
        await store.setPattern(drawn, open: !widget.check);
        return true;
      });
      if (saved) return;
      _first = null;
      error = 'Could not save it, try again';
    } else {
      _first = null;
      error = 'Patterns did not match, start again';
    }
    if (!mounted) return;
    if (error != null) Haptics.play(Haptic.nudge);
    _lookAtClock();
    setState(() {
      _error = error;
      _dots.clear();
      _finger = null;
      _drawing = false;
    });
  }

  Future<bool> _right(Store store, List<int> drawn) async {
    if (!widget.check) return store.unlock(drawn);
    final key = await store.checkPattern(drawn);
    if (key == null) return false;
    widget.onKey == null ? Vault.wipe(key) : widget.onKey!(key);
    return true;
  }

  /// Checking takes a moment, on purpose. Closes when it went well.
  Future<bool> _slowly(Future<bool> Function() work) async {
    setState(() {
      _busy = true;
      _drawing = false;
      _finger = null;
    });
    var ok = false;
    try {
      ok = await work();
    } catch (_) {
      // Nothing was opened or changed.
    }
    if (!mounted) return ok;
    setState(() => _busy = false);
    if (ok) {
      final store = StoreScope.read(context);
      if (store.fingerAsleep && store.hasPattern) {
        store.fingerAsleep = false;
        toast(context, 'Switch Fingerprint on again in Profile');
      }
      widget.onClose();
    }
    return ok;
  }

  Future<void> _byFinger() async {
    final problem = widget.check
        ? await StoreScope.read(context).checkFinger()
        : await StoreScope.read(context).unlockByFinger();
    if (!mounted) return;
    if (problem == null) return widget.onClose();
    setState(() => _error = problem.isEmpty ? null : problem);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final waiting = _wait > 0;
    final title = waiting
        ? 'Too many tries. Wait ${_wait ~/ 60}:'
              '${'${_wait % 60}'.padLeft(2, '0')}'
        : _busy
        ? 'Checking…'
        : _error ??
              (_drawing
                  ? 'Release when done'
                  : store.hasPattern
                  ? 'Draw your pattern'
                  : _first == null
                  ? 'Set a pattern for hidden chats and packs'
                  : 'Draw it once more to confirm');
    // No box of its own: it sits on the coloured page behind the chat card.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: Text(
            title,
            key: ValueKey(waiting ? 'wait' : title),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: context.skin.onBackdrop,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 10),
        GestureDetector(
          onPanDown: (d) {
            if (_busy || waiting) return;
            _dots.clear();
            _error = null;
            _drawing = true;
            _touch(d.localPosition);
          },
          onPanUpdate: (d) {
            if (_drawing) _touch(d.localPosition);
          },
          onPanEnd: (_) => _done(),
          onPanCancel: _done,
          child: Semantics(
            label: 'Pattern lock, nine dots',
            child: CustomPaint(
              size: const Size.square(_side),
              painter: _PatternPainter(
                [for (final d in _dots) _centre(d)],
                _finger,
                [for (var i = 0; i < 9; i++) _centre(i)],
                context.skin.onBackdrop,
              ),
            ),
          ),
        ),
        if (widget.finger && store.fingerReady)
          IconButton(
            tooltip: 'Use fingerprint',
            onPressed: _busy ? null : _byFinger,
            style: IconButton.styleFrom(
              backgroundColor: context.skin.onBackdrop.withValues(alpha: .2),
              fixedSize: const Size.square(60),
            ),
            icon: Icon(
              Icons.fingerprint_rounded,
              color: context.skin.onBackdrop,
              size: 38,
            ),
          ),
      ],
    );
  }
}

class _PatternPainter extends CustomPainter {
  final List<Offset> on, all;
  final Offset? finger;
  final Color ink;
  _PatternPainter(this.on, this.finger, this.all, this.ink);

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = ink.withValues(alpha: .7)
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (var i = 1; i < on.length; i++) {
      canvas.drawLine(on[i - 1], on[i], line);
    }
    if (on.isNotEmpty && finger != null) {
      canvas.drawLine(on.last, finger!, line);
    }
    for (final o in all) {
      final hit = on.contains(o);
      if (hit) {
        canvas.drawCircle(o, 25, Paint()..color = ink.withValues(alpha: .2));
      }
      canvas.drawCircle(
        o,
        hit ? 12 : 9,
        Paint()..color = hit ? ink : ink.withValues(alpha: .6),
      );
    }
  }

  @override
  bool shouldRepaint(_PatternPainter old) => true;
}
