import 'package:flutter/material.dart';

import '../core/identity.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../faces/face_picker.dart';
import '../looks/look_kit.dart';
import '../widgets/common.dart';

/// A saved identity has one name and picture. No contact list leaves this sheet.
Future<SeenAs?> editIdentity(
  BuildContext context,
  SeenAs current, {
  Chat? chat,
  String? picture,
}) => showModalBottomSheet<SeenAs>(
  context: context,
  showDragHandle: true,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _Editor(current, chat, picture),
);

class _Editor extends StatefulWidget {
  final SeenAs current;
  final Chat? chat;
  final String? picture;
  const _Editor(this.current, this.chat, this.picture);
  @override
  State<_Editor> createState() => _EditorState();
}

class _EditorState extends State<_Editor> {
  late final _name = TextEditingController(text: widget.current.name);
  late final Store _store;
  late String _face;
  bool _saving = false, _failed = false;

  @override
  void initState() {
    super.initState();
    _store = StoreScope.read(context);
    _face = widget.picture ?? widget.current.face;
  }

  @override
  void dispose() {
    _name.dispose();
    if (!_saving && _face != widget.current.face) {
      _store.discardUnusedPhoto(_face);
    }
    super.dispose();
  }

  Future<void> _choose() async {
    FocusScope.of(context).unfocus();
    final face = await pickFace(context, _face);
    if (face == null || face == _face) return;
    if (!mounted) {
      _store.discardUnusedPhoto(face);
      return;
    }
    if (_face != widget.current.face) _store.discardUnusedPhoto(_face);
    setState(() => _face = face);
  }

  Future<void> _save() async {
    if (_saving) return;
    final me = widget.current;
    final name = cleanName(_name.text);
    setState(() => _saving = true);
    var saved = false;
    try {
      final chat = widget.chat;
      if (chat == null || _store.displayedIdentity(chat)?.person == me) {
        saved = await _store.editIdentity(me, name, _face);
      }
    } on Exception {
      // Leave the draft editable.
    }
    if (!mounted) {
      if (!saved && _face != me.face) _store.discardUnusedPhoto(_face);
      return;
    }
    if (saved) {
      Navigator.pop(context, (localId: me.localId, name: name, face: _face));
    } else {
      setState(() {
        _failed = true;
        _saving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context), skin = context.skin;
    final me = widget.current;
    final chats = store.identityChats[me] ?? const <Chat>[];
    final photo = _face.contains('|');
    final name = cleanName(_name.text);
    final directOnly = photo && me.face.contains('|') && name == me.name;
    final changed =
        _name.text.trim().isNotEmpty && (name != me.name || _face != me.face);
    final shared =
        changed &&
        (store.hasPattern && !store.hiddenOpen ||
            chats.any(
              (c) => c.direct || !directOnly && c.group!.others.isNotEmpty,
            ));
    final newPhoto = photo && _face != me.face;
    return PopScope(
      canPop: !_saving,
      child: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            MediaQuery.viewInsetsOf(context).bottom + 12,
          ),
          child: AbsorbPointer(
            absorbing: _saving,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 48),
                      child: Text(
                        'Edit identity',
                        textAlign: TextAlign.center,
                        style: skin.rowTitle.copyWith(fontSize: 21),
                      ),
                    ),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: IconButton(
                        tooltip: 'Cancel',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Semantics(
                  button: true,
                  label: 'Change identity picture',
                  excludeSemantics: true,
                  child: InkWell(
                    onTap: _choose,
                    customBorder: const CircleBorder(),
                    child: Stack(
                      children: [
                        skin.kit.picture(context, Person(_face, name), 88),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: CircleAvatar(
                            radius: 16,
                            backgroundColor: skin.strong,
                            child: Icon(
                              Icons.camera_alt_rounded,
                              size: 18,
                              color: skin.onStrong,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                TextFormField(
                  controller: _name,
                  maxLength: maxName,
                  onChanged: (_) => setState(() {}),
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Display name',
                    counterText: '',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (shared || newPhoto)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(
                      newPhoto
                          ? shared && name != me.name
                                ? 'Name changes are announced. Photos stay in direct chats.'
                                : 'Only direct chats see your photo.'
                          : 'Notifies all chats and groups using this identity.',
                      style: skin.rowNote,
                      textAlign: TextAlign.center,
                    ),
                  ),
                if (_failed)
                  Text(
                    'Couldn’t save this identity. Reopen it and try again.',
                    style: skin.rowNote,
                  ),
                const SizedBox(height: 16),
                BigButton(
                  'Save',
                  onPressed: changed && !_saving ? _save : null,
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
