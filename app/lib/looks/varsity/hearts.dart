import 'dart:math';

import 'package:flutter/material.dart';

import '../line_icons.dart';
import 'felt.dart';
import 'stitches.dart';

/// A shape cut out of felt, about 1 in each direction, and the seam inside it.
class _Cut {
  final Path shape;
  late final List<Path> stitches;
  late final Path seam;
  _Cut(this.shape, Path line, double pitch) {
    stitches = stitch(line, pitch);
    seam = joined(stitches);
  }

  /// Its [back] has the colours changed around. The edge goes [out] so far.
  void paint(Canvas c, Felt felt, {bool back = false, double out = .3}) {
    c.drawPath(shape, _pen(felt.out, out * 2));
    c.drawPath(shape, Paint()..color = back ? felt.out : felt.top);
    final seen = back && felt.top != felt.out ? felt.top : felt.edge;
    c.drawPath(seam, _pen(seen, .13));
  }
}

Paint _pen(Color color, double width) => Paint()
  ..color = color
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeJoin = StrokeJoin.round;

Path _star(double r) {
  final p = Path();
  for (var i = 0; i < 10; i++) {
    final a = i * pi / 5 - pi / 2, far = i.isEven ? r : r * .5;
    i == 0
        ? p.moveTo(cos(a) * far, sin(a) * far)
        : p.lineTo(cos(a) * far, sin(a) * far);
  }
  return p..close();
}

final _heart = _Cut(
  lineHeart(const Rect.fromLTRB(-1, -.94, 1, .98)),
  lineHeart(const Rect.fromLTRB(-.76, -.7, .76, .68)),
  .34,
);
final _five = _Cut(_star(1.1), _star(.72), .3);
final _pennant = _Cut(
  Path()..addPolygon(const [
    Offset(-1.3, -.8),
    Offset(1.7, 0),
    Offset(-1.3, .8),
  ], true),
  // Only across, where it hangs from its stick.
  Path()
    ..moveTo(-.85, -.6)
    ..lineTo(-.85, .6),
  .4,
);

/// The big patch, with twice as many stitches.
final _patch = _Cut(
  _heart.shape,
  lineHeart(const Rect.fromLTRB(-.8, -.74, .8, .74)),
  .2,
);

/// One small heart in one colour: a ring of felt with the top inside it.
void feltHeart(Canvas c, Offset at, double r, Color color) {
  c.drawPath(
    lineHeart(Rect.fromCircle(center: at, radius: r * .9)),
    _pen(color, r * .2),
  );
  c.drawPath(
    lineHeart(Rect.fromCircle(center: at, radius: r * .56)),
    Paint()..color = color,
  );
}

double _part(double t, double from, double to) =>
    ((t - from) / (to - from)).clamp(0.0, 1.0);

/// A heart is slapped on, a needle sews it down, and small ones pop off.
void feltBurst(Canvas c, Size size, double t, Wool wool) {
  if (t == 0 || t == 1) return;
  const big = 34.0, landed = .14, sewn = .48;
  c.save();
  c.translate(size.width / 2, size.height / 2);

  // Off they go, from behind the patch: up, and down again.
  final fly = _part(t, sewn - .04, 1);
  if (fly > 0 && fly < 1) {
    for (var i = 0; i < 12; i++) {
      final a = -pi / 2 + (i - 5.5) * .47, far = 64.0 + i * 5 % 3 * 9;
      final out = Curves.easeOutCubic.transform(fly);
      c.save();
      c.translate(cos(a) * far * out, sin(a) * far * out + 22 * fly * fly);
      c.rotate((i.isEven ? 1 : -1) * (.3 + fly * 1.6));
      c.scale((7.5 + i % 3 * 1.8) * min(1, fly * 6) * (1 - _part(fly, .72, 1)));
      (i.isEven ? _heart : _five).paint(c, wool.bits[i % wool.bits.length]);
      c.restore();
    }
  }

  // It comes down big, gets flat, and springs back.
  final fall = Curves.easeIn.transform(_part(t, 0, landed));
  final after = _part(t, landed, landed + .2);
  final flat = t < landed ? 0.0 : cos(after * 3 * pi) * (1 - after) * .16;
  final jump = sin(_part(t, sewn - .04, sewn + .12) * pi) * .14;
  final gone = Curves.easeInBack.transform(_part(t, .84, .99));
  final scale = big * (1 + (1 - fall) * .9 + jump) * (1 - gone);

  // Fluff that the slap knocks out of the cloth.
  if (after > 0 && after < 1) {
    for (var i = 0; i < 14; i++) {
      final a = i * pi / 7 + .2, from = 46 + 20 * after;
      final way = Offset(cos(a), sin(a) * .92);
      c.drawLine(
        way * from,
        way * (from + 8 * (1 - after)),
        _pen(wool.fluff, 2.4)..strokeCap = StrokeCap.round,
      );
    }
  }
  if (scale > .5) {
    c.rotate(-.42 + .3 * fall + gone * .5);
    // Its shadow is further away while it is still in the air.
    final high = 3 + 22 * (1 - fall);
    c.save();
    c.translate(high * .5, high);
    c.scale(scale * (1 + flat), scale * (1 - flat));
    c.drawPath(_heart.shape, _pen(const Color(0x30000000), .52));
    c.drawPath(_heart.shape, Paint()..color = const Color(0x30000000));
    c.restore();
    c.scale(scale * (1 + flat), scale * (1 - flat));
    c.drawPath(_heart.shape, _pen(wool.heart.out, .56));
    c.drawPath(_heart.shape, _pen(wool.heart.edge, .28));
    c.drawPath(_heart.shape, Paint()..color = wool.heart.top);
    _sew(c, _part(t, landed + .05, sewn));
  }
  c.restore();
}

/// Stitch by stitch around the patch, with the needle in front.
void _sew(Canvas c, double done) {
  final all = _patch.stitches, thread = _pen(gold, .085);
  if (done == 1) {
    c.drawPath(_patch.seam, thread);
    return;
  }
  if (done == 0) return;
  final at = done * all.length;
  for (var i = 0; i < at.floor(); i++) {
    c.drawPath(all[i], thread);
  }
  final m = all[at.floor()].computeMetrics().first;
  final tip = m.getTangentForOffset(m.length * (at % 1))!;
  c.save();
  c.translate(tip.position.dx, tip.position.dy);
  // It dips into the cloth and comes up again with every stitch.
  c.rotate(-tip.angle - .5 * sin(at % 1 * pi));
  c.drawLine(Offset.zero, const Offset(.2, 0), thread);
  const needle = [Offset(.18, 0), Offset(.86, 0)];
  for (final (color, width) in [(navy, .16), (const Color(0xFFE6EAF2), .08)]) {
    c.drawLine(
      needle[0],
      needle[1],
      _pen(color, width)..strokeCap = StrokeCap.round,
    );
  }
  c.restore();
}

/// One piece thrown into the stadium.
class _Thrown {
  final _Cut cut;
  final int colour;
  final bool left;
  final double start, far, up, size, turn, flip, phase;
  _Thrown(int i, Random r)
    : cut = switch (i % 5) {
        0 || 2 => _heart,
        1 || 3 => _five,
        _ => _pennant,
      },
      colour = i ~/ 2,
      left = i.isEven,
      // Three shots, a moment after each other.
      start = i % 3 * .085 + r.nextDouble() * .05,
      // Spread evenly: by chance alone they would come in clumps.
      far = .05 + i * .618 % 1 * .9,
      up = .35 + i * .7549 % 1 * .72,
      size = (i % 5 == 4 ? 7 : 8) + r.nextDouble() * 6.5,
      turn = r.nextDouble() * 5 - 2.5,
      flip = 2.5 + r.nextDouble() * 3.5,
      phase = r.nextDouble() * 6;
}

final _thrown = () {
  final r = Random(7);
  return [for (var i = 0; i < 66; i++) _Thrown(i, r)];
}();

/// Shot out of both lower corners, turning over and over as it comes down.
void feltShower(Canvas c, Size size, double t, Wool wool) {
  if (t == 0 || t == 1) return;
  final w = size.width, h = size.height;
  for (final p in _thrown) {
    final u = _part(t, p.start, p.start + .78);
    if (u == 0 || u == 1) continue;
    // Fast at first, then the air stops it and it sinks.
    final out = 1 - pow(1 - u, 4.5).toDouble();
    final x = -14 + w * p.far * out + sin(u * 9 + p.phase) * 10 * u;
    final y = h * (.98 - p.up * out + (p.up + .12) * pow(u, 2.7));
    if (y > h + 24) continue;
    final over = cos(p.phase + u * p.flip * 2 * pi);
    c.save();
    c.translate(p.left ? x : w - x, y);
    c.rotate((p.left ? 1 : -1) * (p.turn * u - .5));
    final s = p.size * min(1.0, .4 + u * 5);
    // Never quite a line, or it would blink.
    c.scale(s * (over.abs() < .12 ? .12 : over), s);
    p.cut.paint(c, wool.bits[p.colour % wool.bits.length], back: over < 0);
    c.restore();
  }
}

/// A thread sews a small seam while they type, and is pulled out again.
class FeltTyping extends CustomPainter {
  final Animation<double> clock;
  final Color thread, needle;
  FeltTyping(this.clock, this.thread, this.needle) : super(repaint: clock);

  @override
  void paint(Canvas c, Size size) {
    const count = 3, pitch = 9.0;
    final at = clock.value * 2 * count, sewing = at < count;
    final y = size.height / 2;
    final pen = _pen(thread, 3)..strokeCap = StrokeCap.round;
    for (var i = 0; i < count; i++) {
      // Sewn from the left, and gone from the left.
      final a = sewing ? 0.0 : (at - count - i).clamp(0.0, 1.0);
      final b = sewing ? (at - i).clamp(0.0, 1.0) : 1.0;
      if (b - a < .05) continue;
      final x = 3 + i * pitch;
      c.drawLine(Offset(x + 4 * a, y), Offset(x + 4 * b, y), pen);
    }
    if (!sewing) return;
    final tip = Offset(
      3 + (at.floor() + at % 1 * .8) * pitch,
      y - 3.5 * sin(at % 1 * pi),
    );
    c.drawLine(
      tip,
      tip + const Offset(7, -5),
      _pen(needle, 1.8)..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(FeltTyping old) =>
      old.thread != thread || old.needle != needle;
}

/// A patch that slides along a strip of felt. [on] goes from 0 to 1.
class FeltToggle extends CustomPainter {
  final double on;
  final Wool wool;
  const FeltToggle(this.on, this.wool);

  @override
  void paint(Canvas c, Size size) {
    Color mix(Color off, Color to) => Color.lerp(off, to, on)!;
    final strip = (Offset.zero & size).deflate(1);
    SewnBorder(
      seam: mix(wool.faint, cream.withValues(alpha: .75)),
      inset: 3,
      side: BorderSide(color: mix(wool.muted, wool.rim), width: 1.5),
    ).paintOn(c, strip, mix(wool.page, wool.strong));
    final patch = Rect.fromLTWH(6 + 20 * on, 6, 20, 20);
    c.drawRRect(
      RRect.fromRectAndRadius(patch, const Radius.circular(6)),
      Paint()..color = mix(wool.muted, cream),
    );
    if (on < .5) return;
    c.save();
    c.translate(patch.center.dx, patch.center.dy);
    c.scale(5.6 * (on * 2 - 1));
    c.drawPath(_five.shape, Paint()..color = navy);
    c.restore();
  }

  @override
  bool shouldRepaint(FeltToggle old) => old.on != on || old.wool != wool;
}
