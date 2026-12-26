import 'dart:math';

import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/store.dart';
import '../emoji/emoji_art.dart';

/// How many nudges each of the two has to send.
const nudgesEach = 3;
const _pause = Duration(minutes: 2);

/// Whether the newest nudge is the one that ends a nudge fight: both have sent
/// [nudgesEach] without a long pause. Then the count starts again. Both phones
/// have the same nudges, so both come to the same answer.
bool endsNudgeFight(Chat c) {
  if (c.last?.kind != MsgKind.nudge) return false;
  final round = <Message>[];
  for (final m in c.messages.reversed.where((m) => m.kind == MsgKind.nudge)) {
    if (round.isNotEmpty && round.last.at.difference(m.at) > _pause) break;
    round.add(m);
  }
  var me = 0, them = 0;
  var ends = false;
  for (final m in round.reversed) {
    m.mine ? me++ : them++;
    ends = me >= nudgesEach && them >= nudgesEach;
    if (ends) me = them = 0;
  }
  return ends;
}

/// Lies over the messages. Hearts burst out over them when a nudge fight ends;
/// the chat stays visible and usable underneath.
class NudgeFightHearts extends StatefulWidget {
  const NudgeFightHearts({super.key});
  @override
  State<NudgeFightHearts> createState() => _NudgeFightHeartsState();
}

class _NudgeFightHeartsState extends State<NudgeFightHearts>
    with SingleTickerProviderStateMixin {
  late final _fights = StoreScope.read(context).nudgeFights;
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3200),
  );

  @override
  void initState() {
    super.initState();
    _fights.addListener(_burst);
  }

  void _burst() {
    if (mounted && !MediaQuery.disableAnimationsOf(context)) {
      _time.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _fights.removeListener(_burst);
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ClipRect(
      child: CustomPaint(size: Size.infinite, painter: _Hearts(_time)),
    ),
  );
}

class _Hearts extends CustomPainter {
  final Animation<double> time;
  _Hearts(this.time) : super(repaint: time);

  static const _colors = [
    Color(0xFFFF4D6D),
    Color(0xFFFF7EB0),
    Color(0xFFE0123F),
    Color(0xFFFFA3BC),
    Color(0xFFFF8A5C),
  ];
  static const _faces = [NudgeEmoji.love, NudgeEmoji.laugh, NudgeEmoji.wow];

  @override
  void paint(Canvas c, Size size) {
    if (time.value == 0 || time.value == 1) return;
    final from = Offset(size.width / 2, size.height * .62);
    final r = Random(11);
    // Three bursts, one quickly after the other.
    for (var i = 0; i < 90; i++) {
      final angle = r.nextDouble() * 2 * pi, speed = .25 + r.nextDouble() * .75;
      final big = r.nextDouble(), spin = r.nextDouble() - .5;
      final t = ((time.value - i % 3 * .1) / .8).clamp(0.0, 1.0);
      if (t == 0 || t == 1) continue;
      final out = Curves.easeOutQuart.transform(t) * speed;
      final at =
          from +
          Offset(
            cos(angle) * size.width * .62 * out +
                sin(t * 7 + i) * 9 * t, // they sway while they fall
            sin(angle) * size.height * .6 * out -
                size.height * .16 * sin(t * pi) +
                size.height * .34 * t * t,
          );
      final grow = min(1.0, t * 9);
      final fade = t < .7 ? 1.0 : (1 - t) / .3;
      c.save();
      c.translate(at.dx, at.dy);
      c.rotate(spin * (1 + t * 2));
      if (i % 9 == 0) {
        final side = (34 + big * 26) * grow;
        c.saveLayer(
          Rect.fromCircle(center: Offset.zero, radius: side),
          Paint()..color = Color.fromRGBO(0, 0, 0, fade),
        );
        c.scale(max(.01, side / 100));
        c.translate(-50, -50);
        paintEmoji(c, _faces[i ~/ 9 % _faces.length], t);
        c.restore();
      } else {
        paintHeart(
          c,
          Offset.zero,
          (6 + big * 13) * grow,
          _colors[i % _colors.length].withValues(alpha: fade),
        );
      }
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_Hearts old) => false;
}
