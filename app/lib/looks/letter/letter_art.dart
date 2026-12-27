import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

const wine = Color(0xFF6F1730), letterPaper = Color(0xFFFBF1F0);

/// Artwork from assets/looks/letter, handed to [paint] to cut up. Whole
/// pictures of paper only fit one kind of phone, so every piece is placed by
/// itself: edges and folds keep their size, and plain paper fills the rest.
class Art extends StatefulWidget {
  final String name;
  final void Function(Canvas c, Size size, ui.Image art) paint;

  /// What [paint] depends on besides the size.
  final Object? on;
  final Widget? child;
  const Art(this.name, this.paint, {super.key, this.on, this.child});

  @override
  State<Art> createState() => _ArtState();
}

class _ArtState extends State<Art> {
  ImageStream? _stream;
  ImageInfo? _art;
  late final _listener = ImageStreamListener((art, now) {
    void keep() {
      _art?.dispose();
      _art = art;
    }

    now ? keep() : setState(keep);
  });

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final stream = AssetImage('assets/looks/letter/${widget.name}.webp')
        .resolve(createLocalImageConfiguration(context));
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _art?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _ArtPainter(widget.paint, widget.on, _art?.image),
    child: widget.child,
  );
}

class _ArtPainter extends CustomPainter {
  final void Function(Canvas c, Size size, ui.Image art) draw;
  final Object? on;
  final ui.Image? art;
  const _ArtPainter(this.draw, this.on, this.art);

  @override
  void paint(Canvas canvas, Size size) {
    if (art case final art?) draw(canvas, size, art);
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.art != art || old.on != on;
}

/// One piece of [art], which has two pixels to a point.
void cut(Canvas c, ui.Image art, Rect from, Rect to) => c.drawImageRect(
  art,
  Rect.fromLTRB(from.left * 2, from.top * 2, from.right * 2, from.bottom * 2),
  to,
  // Pieces that touch must not show a line between them.
  Paint()
    ..filterQuality = FilterQuality.medium
    ..isAntiAlias = false,
);

/// Fills [to] with [from], from the left and from the top down, or from the
/// bottom up. Every second piece is mirrored, so that no seam shows. Paper is
/// never stretched this way, and its folds stay between the chats.
void tile(
  Canvas c,
  ui.Image art,
  Rect from,
  Rect to, {
  double scale = 1,
  bool up = false,
}) {
  final w = from.width * scale, h = from.height * scale;
  c.save();
  c.clipRect(to, doAntiAlias: false);
  for (var n = 0; n * h < to.height; n++) {
    for (var m = 0; m * w < to.width; m++) {
      final x = to.left + m * w;
      final y = up ? to.bottom - (n + 1) * h : to.top + n * h;
      c.save();
      c.translate(m.isOdd ? x + w : x, n.isOdd ? y + h : y);
      c.scale(m.isOdd ? -1 : 1, n.isOdd ? -1 : 1);
      cut(c, art, from, Rect.fromLTWH(0, 0, w, h));
      c.restore();
    }
  }
  c.restore();
}

/// The printed inside of the envelope, "letter-page".
void paintLiner(Canvas c, Size size, ui.Image art) => tile(
  c,
  art,
  const Rect.fromLTWH(0, 0, 390, 844),
  Offset.zero & size,
  scale: size.width / 390,
);

/// The letter with its torn edge and folds, "letter-sheet".
void paintSheet(Canvas c, Size size, ui.Image art) =>
    tile(c, art, const Rect.fromLTWH(0, 0, 390, 740), Offset.zero & size);

/// How far down the point of the pocket is in "letter-pocket".
const pocketPoint = 52.0;

/// The front of the envelope. Only plain paper is made longer.
void paintPocket(Canvas c, Size size, ui.Image art) {
  const edge = 72.0;
  cut(
    c,
    art,
    const Rect.fromLTRB(0, 0, 390, edge),
    Rect.fromLTWH(0, 0, size.width, edge),
  );
  cut(
    c,
    art,
    const Rect.fromLTRB(0, edge, 390, 150),
    Rect.fromLTRB(0, edge, size.width, size.height),
  );
}

/// The paper of a chat, "letter-chat", with the [strip] to write on below.
void paintChatPaper(Canvas c, Size size, ui.Image art, double strip) {
  // The torn edge of the strip is 774 down, its plain paper starts at 800.
  final plain = size.height - strip + 26;
  tile(
    c,
    art,
    const Rect.fromLTRB(0, 172, 390, 800),
    Rect.fromLTRB(0, 0, size.width, plain),
    up: true,
  );
  tile(
    c,
    art,
    const Rect.fromLTRB(0, 800, 390, 844),
    Rect.fromLTRB(0, plain, size.width, max(plain, size.height)),
  );
}

/// The burgundy paper of the pocket, all over [r].
void paintWine(Canvas c, ui.Image art, Rect r) =>
    tile(c, art, const Rect.fromLTRB(0, 62, 390, 148), r);

/// Under the edge of the flap: its point.
const flapPoint = 40.0;

/// The closed flap over a chat: straight down to [edge], then to a point. With
/// [over] only what hangs over the messages, and its shadow.
void paintFlap(
  Canvas c,
  Size size,
  ui.Image art,
  double edge, {
  required bool over,
}) {
  final w = size.width, x = w / 2;
  const slope = 14 * 14 / 195;
  Path flap(double up) => Path()
    ..moveTo(-4, -20)
    ..lineTo(-4, edge - up)
    ..lineTo(x - 14, edge + flapPoint - slope * 2 - up)
    ..quadraticBezierTo(
      x,
      edge + flapPoint + slope - up,
      x + 14,
      edge + flapPoint - slope * 2 - up,
    )
    ..lineTo(w + 4, edge - up)
    ..lineTo(w + 4, -20)
    ..close();
  final shape = flap(0);
  c.save();
  if (over) {
    c.clipRect(Rect.fromLTRB(0, edge, w, size.height), doAntiAlias: false);
    for (final (y, blur, dark) in const [(7.0, 6.0, .34), (1.5, 1.2, .26)]) {
      c.drawPath(
        shape.shift(Offset(1, y)),
        Paint()
          ..color = const Color(0xFF2A0711).withValues(alpha: dark)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
      );
    }
  }
  c.save();
  c.clipPath(shape);
  paintWine(c, art, Rect.fromLTRB(0, 0, w, edge + flapPoint + 4));
  c.restore();
  final pen = Paint()..style = PaintingStyle.stroke;
  c.drawPath(
    flap(.6),
    pen
      ..color = const Color(0x66330712)
      ..strokeWidth = 1.2,
  );
  c.drawPath(
    flap(5.5),
    pen
      ..color = const Color(0xFFA8475F)
      ..strokeWidth = .9,
  );
  c.restore();
}

/// The top of a friend's page: the back of an envelope, stamped by a post
/// office that is different for every [seed].
void paintCover(Canvas c, Size size, ui.Image art, String seed) {
  final w = size.width, h = size.height, x = w / 2;
  paintWine(c, art, Offset.zero & size);
  final light = Paint()
    ..color = const Color(0xFFA8475F)
    ..style = PaintingStyle.stroke
    ..strokeWidth = .9;
  // The three folded sides, then the flap over them.
  final sides = Path()
    ..moveTo(0, h)
    ..lineTo(x, h * .42)
    ..lineTo(w, h);
  c.drawPath(
    sides.shift(const Offset(0, 1.5)),
    Paint()
      ..color = const Color(0x77330712)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5,
  );
  c.drawPath(sides, light);

  final r = Random(
    seed.codeUnits.fold<int>(11, (a, b) => (a * 31 + b) & 0xffffff),
  );
  final right = r.nextBool();
  c.save();
  c.translate(right ? w * .84 : w * .17, h * (.66 + r.nextDouble() * .1));
  c.rotate((r.nextDouble() - .5) * .7);
  paintPostmark(c, 26, const Color(0x66FFE3E0), right: !right);
  c.restore();

  final flap = Path()
    ..moveTo(-4, -4)
    ..lineTo(x - 12, h * .5 - 6)
    ..quadraticBezierTo(x, h * .5 + 2, x + 12, h * .5 - 6)
    ..lineTo(w + 4, -4)
    ..close();
  c.drawPath(
    flap.shift(const Offset(0, 4)),
    Paint()
      ..color = const Color(0x88240510)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
  );
  c.save();
  c.clipPath(flap);
  paintWine(c, art, Offset.zero & size);
  c.drawColor(const Color(0x24C23A5E), BlendMode.srcOver);
  c.restore();
  c.drawPath(flap.shift(const Offset(0, -5)), light);
}

/// Two rings with the waves that cancel a stamp, around the origin.
void paintPostmark(Canvas c, double r, Color ink, {bool right = false}) {
  final pen = Paint()
    ..color = ink
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = r / 10;
  c.drawCircle(Offset.zero, r, pen);
  c.drawCircle(Offset.zero, r * .7, pen);
  // The date in the middle.
  c.drawLine(Offset(-r * .4, -r * .14), Offset(r * .4, -r * .14), pen);
  c.drawLine(Offset(-r * .25, r * .16), Offset(r * .25, r * .16), pen);
  final waves = Path(), side = right ? 1 : -1;
  for (var i = 0; i < 4; i++) {
    waves.moveTo(side * r * 1.12, r * (-.55 + i * .36));
    for (var n = 0; n < 4; n++) {
      waves.relativeQuadraticBezierTo(
        side * r * .2,
        r * (n.isEven ? -.2 : .2),
        side * r * .4,
        0,
      );
    }
  }
  c.drawPath(waves, pen);
}

final _jitter = () {
  final r = Random(5);
  return List.generate(256, (_) => r.nextDouble());
}();

/// [r] with the slightly uneven edge of paper torn along a ruler. The same
/// size always gives the same edge.
Path deckle(Rect r) {
  final path = Path();
  final x = max(2, (r.width / 6).round()), y = max(2, (r.height / 6).round());
  var i = (r.width * 7 + r.height).round();
  // Long waves with short ones on them.
  double off() => (_jitter[i ~/ 3 % 256] + _jitter[i++ % 256]) * .65;
  path.moveTo(r.left + off(), r.top + off());
  for (var n = 1; n <= x; n++) {
    path.lineTo(r.left + r.width * n / x - (n == x ? off() : 0), r.top + off());
  }
  for (var n = 1; n < y; n++) {
    path.lineTo(r.right - off(), r.top + r.height * n / y);
  }
  for (var n = x; n >= 0; n--) {
    path.lineTo(
      r.left +
          r.width * n / x +
          (n == x
              ? -off()
              : n == 0
              ? off()
              : 0),
      r.bottom - off(),
    );
  }
  for (var n = y - 1; n > 0; n--) {
    path.lineTo(r.left + off(), r.top + r.height * n / y);
  }
  return path..close();
}

/// Three thin edges look like a soft shadow, and cost next to nothing.
void paperShadow(Canvas c, Path paper) {
  for (final (y, dark) in const [(3.6, .05), (2.3, .08), (1.1, .13)]) {
    c.drawPath(
      paper.shift(Offset(.3, y)),
      Paint()..color = const Color(0xFF50141F).withValues(alpha: dark),
    );
  }
}

/// Buttons are torn slips too.
class DeckleBorder extends OutlinedBorder {
  const DeckleBorder({super.side});

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => deckle(rect);
  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => deckle(rect);
  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}
  @override
  ShapeBorder scale(double t) => this;
  @override
  OutlinedBorder copyWith({BorderSide? side}) => this;
}
