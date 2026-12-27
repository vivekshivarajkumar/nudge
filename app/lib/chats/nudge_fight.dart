import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../looks/look_kit.dart';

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
      child: CustomPaint(
        size: Size.infinite,
        painter: _Hearts(context.skin.kit, _time),
      ),
    ),
  );
}

class _Hearts extends CustomPainter {
  final LookKit kit;
  final Animation<double> time;
  _Hearts(this.kit, this.time) : super(repaint: time);

  @override
  void paint(Canvas c, Size size) => kit.shower(c, size, time.value);

  @override
  bool shouldRepaint(_Hearts old) => old.kit != kit;
}
