import 'package:flutter/material.dart';

import '../core/store.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// Red that can be read on the light and the dark page.
Color warning(BuildContext context) =>
    context.skin.isLight ? const Color(0xFFB3261E) : const Color(0xFFFF8A80);

/// There is no password to come back with, so this asks for a word first.
Future<void> askLogOut(BuildContext context) async {
  final store = StoreScope.read(context);
  final yes = await showDialog<bool>(
    context: context,
    builder: (_) => const _LogOutDialog(),
  );
  if (yes == true) await store.logOut();
}

class _LogOutDialog extends StatefulWidget {
  const _LogOutDialog();
  @override
  State<_LogOutDialog> createState() => _LogOutDialogState();
}

class _LogOutDialogState extends State<_LogOutDialog> {
  static const _word = 'nudge';
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return AlertDialog(
      scrollable: true,
      icon: Icon(
        Icons.warning_amber_rounded,
        size: 40,
        color: warning(context),
      ),
      title: const Text('Log out of Nudge?', textAlign: TextAlign.center),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Your ID, friends, chats, hidden chats and stickers are deleted '
            'from this phone. Nobody can bring them back.\n\n'
            'You start again with a new ID, and friends have to add you again. '
            'They keep their own copy of your chats.',
            style: TextStyle(color: skin.ink, fontSize: 15.5, height: 1.4),
          ),
          const SizedBox(height: 18),
          Text.rich(
            TextSpan(
              text: 'Type ',
              children: [
                TextSpan(
                  text: _word,
                  style: TextStyle(
                    color: skin.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const TextSpan(text: ' to log out'),
              ],
            ),
            style: TextStyle(color: skin.muted, fontSize: 15.5),
          ),
          const SizedBox(height: 8),
          Theme(
            data: Theme.of(context),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: skin.page,
                borderRadius: BorderRadius.circular(27),
              ),
              child: PillField(controller: _typed, hint: _word, clear: true),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Stay'),
        ),
        ListenableBuilder(
          listenable: _typed,
          builder: (_, _) => FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFB3261E),
              foregroundColor: Colors.white,
            ),
            onPressed: _typed.text.trim().toLowerCase() == _word
                ? () => Navigator.pop(context, true)
                : null,
            child: const Text('Log out'),
          ),
        ),
      ],
    );
  }
}
