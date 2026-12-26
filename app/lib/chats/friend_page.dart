import '../faces/face.dart';
import 'verify_contact.dart';

import 'package:flutter/material.dart';

import '../core/identity.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../emoji/emoji_view.dart';
import '../text/cute_names.dart';
import '../widgets/common.dart';
import '../widgets/cute_icons.dart';

/// A friend: their face, their name, and what you call each other.
class FriendPage extends StatelessWidget {
  final Chat chat;
  const FriendPage(this.chat, {super.key});

  Future<void> _change(BuildContext context) async {
    final store = StoreScope.read(context);
    final name = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _NamePicker(chat),
    );
    if (name != null) store.setNick(chat, name);
  }

  Future<void> _clear(BuildContext context) async {
    final store = StoreScope.read(context);
    if (await confirm(
      context,
      'Clear this chat?',
      'All messages with ${chat.title} are removed from this phone, for good. '
          '${chat.title} still has theirs.',
      'Clear chat',
    )) {
      store.clearChat(chat);
      if (context.mounted) toast(context, 'Chat cleared');
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final skin = context.skin;
    const white = Colors.white;
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: skin.backdrop,
          ),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                  child: RoundButton.onColor(
                    Cute.back,
                    tooltip: 'Back',
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(28, 0, 28, 60),
                    child: Column(
                      children: [
                        Stack(
                          children: [
                            Face(chat.face, size: 148),
                            if (store.isHere(chat))
                              const Positioned(
                                right: 10,
                                bottom: 10,
                                child: OnlineDot(size: 24),
                              ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Text(
                          chat.title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: white,
                            fontSize: 30,
                            letterSpacing: -.6,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (Invite.isValidId(chat.id))
                          TextButton.icon(
                            style: TextButton.styleFrom(foregroundColor: white),
                            icon: Icon(
                              chat.verified
                                  ? Icons.verified_user
                                  : Icons.qr_code_scanner,
                            ),
                            label: Text(
                              chat.verified
                                  ? 'Identity verified'
                                  : 'Verify identity',
                            ),
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => VerifyContact(chat),
                              ),
                            ),
                          ),
                        if (chat.nick != null)
                          Text(
                            chat.name,
                            style: const TextStyle(color: white, fontSize: 17),
                          ),
                        if (store.lastSeen(chat) case final seen?)
                          Text(
                            store.isHere(chat) ? 'Online' : seen,
                            style: const TextStyle(color: white, fontSize: 16),
                          ),
                        const SizedBox(height: 26),
                        Material(
                          color: skin.isLight ? white : skin.card,
                          borderRadius: BorderRadius.circular(24),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            onTap: () => _change(context),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(
                                14,
                                12,
                                20,
                                12,
                              ),
                              child: Row(
                                children: [
                                  const EmojiView.ours(
                                    '🥰',
                                    size: 52,
                                    play: true,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Nickname',
                                          style: TextStyle(
                                            color: skin.muted,
                                            fontSize: 14,
                                          ),
                                        ),
                                        Text(
                                          chat.nick ?? 'Add a nickname',
                                          style: TextStyle(
                                            color: skin.ink,
                                            fontSize: 19,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(Icons.edit_rounded, color: skin.accent),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          chat.myNick == null
                              ? 'You both see the nickname.'
                              : '${chat.name} calls you ${chat.myNick}',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: white,
                            fontSize: 16,
                            fontWeight: chat.myNick == null
                                ? FontWeight.w400
                                : FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 22),
                        Material(
                          color: skin.isLight ? white : skin.card,
                          borderRadius: BorderRadius.circular(24),
                          clipBehavior: Clip.antiAlias,
                          child: SwitchListTile(
                            contentPadding: const EdgeInsets.fromLTRB(
                              20,
                              4,
                              14,
                              4,
                            ),
                            secondary: CuteIcon(Cute.nudge, color: skin.ink),
                            title: Text(
                              'Merge nudges',
                              style: TextStyle(color: skin.ink, fontSize: 16.5),
                            ),
                            subtitle: Text(
                              'Nudges in a row show as one, with a count',
                              style: TextStyle(color: skin.muted, fontSize: 14),
                            ),
                            value: chat.mergeNudges,
                            activeTrackColor: skin.strong,
                            onChanged: (v) => store.setMerge(chat, v),
                          ),
                        ),
                        if (chat.messages.isNotEmpty) ...[
                          const SizedBox(height: 26),
                          TextButton.icon(
                            onPressed: () => _clear(context),
                            style: TextButton.styleFrom(
                              foregroundColor: white,
                              backgroundColor: const Color(0x33FFFFFF),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
                                vertical: 13,
                              ),
                              textStyle: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            icon: const CuteIcon(
                              Cute.trash,
                              size: 21,
                              color: white,
                            ),
                            label: const Text('Clear chat'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The green mark of somebody who is here now.
class OnlineDot extends StatelessWidget {
  final double size;
  const OnlineDot({super.key, required this.size});

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: const Color(0xFF2EDB6B),
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: size * .14),
    ),
  );
}

class _NamePicker extends StatefulWidget {
  final Chat chat;
  const _NamePicker(this.chat);
  @override
  State<_NamePicker> createState() => _NamePickerState();
}

class _NamePickerState extends State<_NamePicker> {
  late final _text = TextEditingController(text: widget.chat.nick);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _use(String name) => _text.value = TextEditingValue(
    text: name,
    selection: TextSelection.collapsed(offset: name.length),
  );

  Widget _idea(String name) {
    final skin = context.skin;
    return Semantics(
      button: true,
      child: Material(
        color: skin.accent.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _use(name),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Text(
              name,
              style: TextStyle(
                color: skin.accent,
                fontSize: 15.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: ListenableBuilder(
          listenable: _text,
          builder: (_, _) {
            final empty = _text.text.trim().isEmpty;
            final had = widget.chat.nick != null;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'What do you call ${widget.chat.name}?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: context.skin.ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                PillField(
                  controller: _text,
                  hint: 'Type a nickname',
                  maxLength: maxName,
                  words: true,
                  autofocus: true,
                  onSubmitted: (v) => Navigator.pop(context, v),
                ),
                const SizedBox(height: 12),
                // One quiet row of ideas. Typing your own is the point.
                SizedBox(
                  height: 40,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: [
                      for (final n in nameIdeas(_text.text))
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: _idea(n),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                BigButton(
                  empty && had ? 'Remove nickname' : 'Save',
                  onPressed: empty && !had
                      ? null
                      : () => Navigator.pop(context, _text.text),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
