import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../emoji/emoji_art.dart';
import '../widgets/common.dart';
import '../widgets/cute_icons.dart';
import 'creature.dart';
import 'face.dart';
import 'photo.dart';

/// Returns the new picture, or null when closed. With [drawn], only what comes
/// with the app.
Future<String?> pickFace(
  BuildContext context,
  String now, {
  bool drawn = false,
}) {
  // The invitation is already a sheet. Give the drawing grid a full page
  // so Back returns to the same preview without stacking another sheet.
  if (drawn) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Choose a picture')),
          body: _Picker(now, true),
        ),
      ),
    );
  }
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) =>
        FractionallySizedBox(heightFactor: .88, child: _Picker(now, false)),
  );
}

class _Picker extends StatefulWidget {
  final String now;
  final bool drawn;
  const _Picker(this.now, this.drawn);
  @override
  State<_Picker> createState() => _PickerState();
}

class _PickerState extends State<_Picker> {
  static final _random = Random.secure();
  final _recent = <String>[];
  late final _avatars = [
    if (!widget.drawn) ...orbFaces.keys,
    ...{
      if (Creature.parse(faceBase(widget.now)) != null) faceBase(widget.now),
      for (var i = 0; i < 3; i++)
        for (final creature in Creature.choices(_random)) creature.id,
    },
    if (widget.drawn) ...orbFaces.keys,
    for (final e in NudgeEmoji.values) 'heart-${e.name}',
  ];
  late final _photo = widget.drawn || PhotoRef.parse(widget.now) == null
      ? null
      : widget.now;

  /// Null while your photo is still the one.
  late String? _base = _photo != null
      ? null
      : isAvatar(widget.now)
      ? faceBase(widget.now)
      : firstFace;
  late int? _color = isAvatar(widget.now) && widget.now.contains('~')
      ? int.tryParse(widget.now.split('~').last)
      : null;

  String get _id => _base == null
      ? _photo!
      : _color == null
      ? _base!
      : '$_base~$_color';

  void _shuffle() {
    _recent.insert(0, _id);
    if (_recent.length > 10) _recent.removeRange(1, _recent.length);
    final next = randomFace(_random, recent: _recent);
    setState(() {
      _base = faceBase(next);
      _color = int.parse(next.split('~').last);
    });
  }

  Future<void> _upload() async {
    final id = await pickPhoto(context);
    if (id != null && mounted) Navigator.pop(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return SafeArea(
      child: Column(
        children: [
          Stack(
            alignment: Alignment.center,
            children: [
              Center(heightFactor: 1, child: Face(_id, size: 116)),
              Positioned(
                right: 16,
                child: IconButton.filledTonal(
                  tooltip: 'Random picture',
                  onPressed: _shuffle,
                  icon: const Icon(Icons.casino_rounded),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (!widget.drawn)
            FilledButton.tonalIcon(
              onPressed: _upload,
              style: FilledButton.styleFrom(
                foregroundColor: skin.ink,
                backgroundColor: skin.page,
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 13,
                ),
                textStyle: Theme.of(context).textTheme.titleMedium!
                    .copyWith(fontSize: 16.5, fontWeight: FontWeight.w700),
              ),
              icon: CuteIcon(Cute.camera, size: 22, color: skin.accent),
              label: const Text('Upload a photo'),
            ),
          const SizedBox(height: 18),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: faceColors.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => Semantics(
                button: true,
                selected: i == _color,
                label: 'Background ${i + 1}',
                child: GestureDetector(
                  onTap: () => setState(() {
                    _color = i == _color ? null : i;
                    _base ??= firstFace;
                  }),
                  child: Container(
                    width: 44,
                    decoration: BoxDecoration(
                      color: faceColors[i],
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: i == _color
                            ? skin.accent
                            : skin.ink.withValues(alpha: .12),
                        width: i == _color ? 4 : 1,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(14, 16, 14, 8),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 86,
              ),
              itemCount: _avatars.length,
              itemBuilder: (_, i) => Semantics(
                button: true,
                selected: _avatars[i] == _base,
                label: 'Picture ${_avatars[i]}',
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: () => setState(() => _base = _avatars[i]),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _avatars[i] == _base
                              ? skin.accent
                              : Colors.transparent,
                          width: 3,
                        ),
                      ),
                      child: Face(
                        _color == null ? _avatars[i] : '${_avatars[i]}~$_color',
                        size: 64,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: BigButton(
              'Use this picture',
              onPressed: () => Navigator.pop(context, _id),
            ),
          ),
        ],
      ),
    );
  }
}
