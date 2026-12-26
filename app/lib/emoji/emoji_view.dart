import 'package:flutter/material.dart';

import '../text/mood.dart' show hasPicture;
import 'emoji_art.dart';

/// One emoji: ours when there is one, otherwise the phone's.
class EmojiView extends StatefulWidget {
  final String emoji;
  final double size;
  final bool play, _ours;
  const EmojiView(
    this.emoji, {
    super.key,
    required this.size,
    this.play = false,
  }) : _ours = false;

  /// Our own picture for a usual [emoji].
  const EmojiView.ours(
    this.emoji, {
    super.key,
    required this.size,
    this.play = false,
  }) : _ours = true;
  @override
  State<EmojiView> createState() => _EmojiViewState();
}

class _EmojiViewState extends State<EmojiView>
    with SingleTickerProviderStateMixin {
  late final _time = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  );

  void _run() {
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (widget.play && !still) {
      if (!_time.isAnimating) _time.repeat();
    } else {
      _time.value = 0;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(EmojiView old) {
    super.didUpdateWidget(old);
    if (old.play != widget.play) _run();
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ours = widget._ours
        ? NudgeEmoji.like(widget.emoji)
        : NudgeEmoji.of(widget.emoji);
    if (ours == null) {
      return Text(
        widget.emoji,
        textScaler: TextScaler.noScaling,
        style: TextStyle(fontSize: widget.size * .82, height: 1.2),
      );
    }
    return Semantics(
      label: ours.label,
      child: RepaintBoundary(
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _EmojiPainter(ours, _time),
        ),
      ),
    );
  }
}

class _EmojiPainter extends CustomPainter {
  final NudgeEmoji emoji;
  final Animation<double> time;
  _EmojiPainter(this.emoji, this.time) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    // Room around the heart for hats, tears and hearts that float off.
    canvas.scale(size.width / 116);
    canvas.translate(8, 14);
    paintEmoji(canvas, emoji, time.value);
  }

  @override
  bool shouldRepaint(_EmojiPainter old) => old.emoji != emoji;
}

/// Text with our emojis in place of the phone's.
List<InlineSpan> emojiSpans(String text, double size, {TextStyle? style}) =>
    _spans(text, size, style, false);

List<InlineSpan> _spans(
  String text,
  double size,
  TextStyle? style,
  bool typing,
) {
  if (!hasPicture(text)) return [TextSpan(text: text, style: style)];
  final spans = <InlineSpan>[];
  final plain = StringBuffer();
  void flush() {
    if (plain.isEmpty) return;
    spans.add(TextSpan(text: '$plain', style: style));
    plain.clear();
  }

  for (final c in text.characters) {
    if (NudgeEmoji.of(c) == null) {
      plain.write(c);
      continue;
    }
    flush();
    spans.add(
      WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: EmojiView(c, size: size),
      ),
    );
    // A picture counts as one letter, but the cursor counts what was typed.
    if (typing) plain.write('\u200B' * (c.length - 1));
  }
  flush();
  return spans;
}

/// Shows our emojis while a message is being written.
class EmojiTextController extends TextEditingController {
  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) => text.characters.any((c) => NudgeEmoji.of(c) != null)
      ? TextSpan(style: style, children: _spans(text, 25, null, true))
      : super.buildTextSpan(
          context: context,
          style: style,
          withComposing: withComposing,
        );
}
