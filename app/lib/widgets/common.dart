import 'package:flutter/material.dart';

import 'cute_icons.dart';

import '../core/theme.dart';
import '../faces/face.dart';
import '../faces/face_picker.dart';
import '../looks/bubble/bubble.dart';
import '../looks/look_kit.dart';

String clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Time today, "Yesterday", a weekday this week, otherwise a date.
String when(DateTime t) {
  final now = DateTime.now();
  final days = DateTime(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime(t.year, t.month, t.day)).inHours;
  if (days < 12) return clock(t);
  if (days < 36) return 'Yesterday';
  if (days < 156) {
    return const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][t.weekday -
        1];
  }
  return '${t.day}/${t.month}/${t.year % 100}';
}

class BigButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;

  const BigButton(this.label, {super.key, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    final gradient = context.skin.actionGradient;
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: FilledButton(
        style: FilledButton.styleFrom(
          // Without one, the button of the look shows.
          backgroundBuilder: gradient == null
              ? null
              : (context, states, child) {
                  if (states.contains(WidgetState.disabled)) {
                    return child!;
                  }
                  return Ink(
                    decoration: ShapeDecoration(
                      shape: context.skin.pill(54),
                      gradient: gradient,
                    ),
                    child: child,
                  );
                },
          disabledBackgroundColor: context.skin.card,
          disabledForegroundColor: context.skin.muted,
          textStyle: Theme.of(context).textTheme.titleMedium!
              .copyWith(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        onPressed: onPressed,
        child: Text(label),
      ),
    );
  }
}

/// A small button, on the page or on a header.
class RoundButton extends StatelessWidget {
  final Cute icon;

  /// For coloured headers.
  final bool onColor;
  final String tooltip;
  final VoidCallback onPressed;
  const RoundButton(
    this.icon, {
    super.key,
    required this.tooltip,
    required this.onPressed,
  }) : onColor = false;
  const RoundButton.onColor(
    this.icon, {
    super.key,
    required this.tooltip,
    required this.onPressed,
  }) : onColor = true;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    style: onColor
        ? context.skin.kit.headerButton(context.skin)
        : context.skin.kit.sideButton(context.skin),
    icon: CuteIcon(
      icon,
      color: onColor
          ? context.skin.kit.headerInk(context.skin)
          : context.skin.ink,
    ),
  );
}

class PillField extends StatelessWidget {
  final TextEditingController? controller;
  final String hint;
  final int? maxLength;
  final bool autofocus, words;

  /// See-through, on something that has its own colour.
  final bool clear;

  /// On a sheet, which has the colour of a card itself.
  final bool onCard;

  /// For a web address.
  final bool address;
  final ValueChanged<String>? onChanged, onSubmitted;
  const PillField({
    super.key,
    this.controller,
    required this.hint,
    this.maxLength,
    this.autofocus = false,
    this.words = false,
    this.clear = false,
    this.onCard = false,
    this.address = false,
    this.onChanged,
    this.onSubmitted,
  });

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    maxLength: maxLength,
    autofocus: autofocus,
    autocorrect: words,
    enableSuggestions: !address,
    keyboardType: address ? TextInputType.url : null,
    onChanged: onChanged,
    onSubmitted: onSubmitted,
    textCapitalization: words
        ? TextCapitalization.words
        : TextCapitalization.none,
    style: TextStyle(color: context.skin.ink, fontSize: 17),
    decoration: InputDecoration(
      hintText: hint,
      hintStyle: TextStyle(color: context.skin.muted),
      counterText: '',
      filled: true,
      fillColor: clear
          ? Colors.transparent
          : onCard
          ? context.skin.page
          : context.skin.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: context.skin.round(27),
        borderSide: BorderSide.none,
      ),
    ),
  );
}

/// Large round photo with a "+" badge.
class FaceButton extends StatelessWidget {
  final String face;
  final double size;
  final ValueChanged<String> onChanged;
  final String? previewName;

  /// For looks that draw an initial.
  final String name;
  const FaceButton({
    this.name = '',
    this.previewName,
    super.key,
    required this.face,
    required this.size,
    required this.onChanged,
  });

  Future<void> _pick(BuildContext context) async {
    FocusScope.of(context).unfocus();
    final id = await pickFace(context, face);
    if (id != null) onChanged(id);
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      if (previewName case final name?)
        ProfilePicture(face, name, size: size)
      else
        GestureDetector(
          onTap: () => _pick(context),
          child: context.skin.kit is BubbleKit
              ? Face(face, size: size)
              : context.skin.kit.picture(context, Person(face, name), size),
        ),
      Positioned(
        right: 0,
        bottom: 0,
        // Taps outside the shape belong to the picture.
        child: ClipPath(
          clipper: ShapeBorderClipper(shape: context.skin.pill(44)),
          child: Semantics(
            button: true,
            label: 'Change your face',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _pick(context),
              child: SizedBox.square(
                dimension: 44,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(7),
                    decoration: BoxDecoration(
                      color: context.skin.strong,
                      borderRadius: context.skin.round(18),
                      border: Border.all(
                        color: context.skin.onStrong,
                        width: 2,
                      ),
                    ),
                    child: Icon(
                      previewName == null
                          ? Icons.add_rounded
                          : Icons.camera_alt_rounded,
                      size: 18,
                      color: context.skin.onStrong,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

void toast(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));

Future<bool> confirm(
  BuildContext context,
  String title,
  String body,
  String action,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(d, true),
            child: Text(action),
          ),
        ],
      ),
    ) ??
    false;

/// Returns trimmed text, or null when cancelled or left empty.
Future<String?> askText(
  BuildContext context,
  String title, {
  String initial = '',
  int max = 24,
  int lines = 1,
  String button = 'Save',
}) async {
  var value = initial;
  final out = await showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: TextFormField(
        initialValue: initial,
        autofocus: true,
        maxLength: max,
        maxLines: lines,
        textCapitalization: TextCapitalization.sentences,
        onChanged: (v) => value = v,
        onFieldSubmitted: (v) => Navigator.pop(d, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(d),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(d, value),
          child: Text(button),
        ),
      ],
    ),
  );
  final t = out?.trim() ?? '';
  return t.isEmpty ? null : t;
}
