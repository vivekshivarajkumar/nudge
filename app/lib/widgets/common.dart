import 'package:flutter/material.dart';

import 'cute_icons.dart';

import '../core/theme.dart';
import '../faces/face.dart';
import '../faces/face_picker.dart';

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
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    height: 54,
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundBuilder: (context, states, child) {
          final gradient = context.skin.actionGradient;
          if (gradient == null || states.contains(WidgetState.disabled)) {
            return child!;
          }
          return Ink(
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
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

/// Round grey button used in headers.
class RoundButton extends StatelessWidget {
  final Cute icon;

  /// White on a see-through circle, for coloured headers.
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
    style: IconButton.styleFrom(
      fixedSize: const Size.square(44),
      backgroundColor: !onColor
          ? context.skin.card
          : context.skin.minimal
          ? Colors.transparent
          : const Color(0x33FFFFFF),
    ),
    icon: CuteIcon(icon, color: onColor ? Colors.white : context.skin.ink),
  );
}

class PillField extends StatelessWidget {
  final TextEditingController? controller;
  final String hint;
  final int? maxLength;
  final bool autofocus, words;

  /// See-through, on something that has its own colour.
  final bool clear;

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
      fillColor: clear ? Colors.transparent : context.skin.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(27),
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
  const FaceButton({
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
          child: Face(face, size: size),
        ),
      Positioned(
        right: 0,
        bottom: 0,
        child: ClipOval(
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
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Icon(
                      previewName == null
                          ? Icons.add_rounded
                          : Icons.camera_alt_rounded,
                      size: 18,
                      color: Colors.white,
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
