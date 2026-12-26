import 'package:flutter/material.dart';

import '../core/haptics.dart';
import '../widgets/heart_reveal.dart';

import 'package:flutter/services.dart';

import '../core/store.dart';

/// Shown behind the chat card, which slides away when the heart is tapped.
class PatternLock extends StatefulWidget {
  /// Room it needs above the lowered card.
  static double height(Store store) =>
      store.profile.fingerprint && store.hasPattern ? 418 : 350;
  final VoidCallback onClose;

  /// Only asks who you are and opens nothing.
  final bool check;
  const PatternLock({super.key, required this.onClose, this.check = false});
  @override
  State<PatternLock> createState() => _PatternLockState();
}

class _PatternLockState extends State<PatternLock> {
  static const _side = 276.0, _cell = _side / 3;
  final _dots = <int>[];
  List<int>? _first;
  Offset? _finger;
  String? _error;
  var _drawing = false;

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

  void _done() {
    if (!_drawing) return;
    final store = StoreScope.read(context);
    final drawn = List.of(_dots);
    String? error;
    if (drawn.length < 4) {
      error = 'Connect at least 4 dots';
    } else if (store.hasPattern) {
      if (widget.check ? store.isPattern(drawn) : store.unlock(drawn)) {
        return widget.onClose();
      }
      error = 'Wrong pattern, try again';
    } else if (_first == null) {
      _first = drawn;
    } else if (_first!.join() == drawn.join()) {
      store.setPattern(drawn);
      return widget.onClose();
    } else {
      _first = null;
      error = 'Patterns did not match, start again';
    }
    if (error != null) Haptics.play(Haptic.nudge);
    setState(() {
      _error = error;
      _dots.clear();
      _finger = null;
      _drawing = false;
    });
  }

  Future<void> _byFinger() async {
    final problem = await StoreScope.read(context).unlockByFinger();
    if (!mounted) return;
    if (problem == null) return widget.onClose();
    setState(() => _error = problem.isEmpty ? null : problem);
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final title =
        _error ??
        (_drawing
            ? 'Release when done'
            : store.hasPattern
            ? 'Draw your pattern'
            : _first == null
            ? 'Set a pattern for hidden chats'
            : 'Draw it once more to confirm');
    // No box of its own: it sits on the coloured page behind the chat card.
    return Column(
      children: [
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          child: Text(
            title,
            key: ValueKey(title),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: 10),
        GestureDetector(
          onPanDown: (d) {
            _dots.clear();
            _error = null;
            _drawing = true;
            _touch(d.localPosition);
          },
          onPanUpdate: (d) => _touch(d.localPosition),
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
              ),
            ),
          ),
        ),
        if (!widget.check && store.profile.fingerprint && store.hasPattern)
          IconButton(
            tooltip: 'Use fingerprint',
            onPressed: _byFinger,
            style: IconButton.styleFrom(
              backgroundColor: const Color(0x33FFFFFF),
              fixedSize: const Size.square(60),
            ),
            icon: const Icon(
              Icons.fingerprint_rounded,
              color: Colors.white,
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
  _PatternPainter(this.on, this.finger, this.all);

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..color = const Color(0xB3FFFFFF)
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
        canvas.drawCircle(o, 25, Paint()..color = const Color(0x33FFFFFF));
      }
      canvas.drawPath(
        heartPath(o, hit ? 13 : 10),
        Paint()..color = hit ? Colors.white : const Color(0x99FFFFFF),
      );
    }
  }

  @override
  bool shouldRepaint(_PatternPainter old) => true;
}
