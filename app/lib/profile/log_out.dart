import 'package:flutter/material.dart';

import '../core/store.dart';
import '../core/theme.dart';
import '../widgets/cute_icons.dart';

/// Red that can be read on the light and the dark page.
Color warning(BuildContext context) =>
    context.skin.isLight ? const Color(0xFFB3261E) : const Color(0xFFFF8A80);

/// Only explicit confirmation can erase local data. Back and Stay are safe.
Future<void> askLogOut(BuildContext context) async {
  final store = StoreScope.read(context);
  final yes = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => const _LogOutScreen(),
    ),
  );
  if (yes == true) await store.logOut();
}

class _LogOutScreen extends StatefulWidget {
  const _LogOutScreen();
  @override
  State<_LogOutScreen> createState() => _LogOutScreenState();
}

class _LogOutScreenState extends State<_LogOutScreen> {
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
    final danger = warning(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Log out of Nudge?'),
        backgroundColor: skin.page,
        surfaceTintColor: Colors.transparent,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'You’ll lose this ID permanently',
                      style: TextStyle(
                        color: danger,
                        fontSize: 24,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Nudge has no password or backup. Once you log out, you can’t sign back in to this account.',
                      style: TextStyle(
                        color: skin.ink,
                        fontSize: 16,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: skin.card,
                        borderRadius: skin.round(18),
                      ),
                      child: const Column(
                        children: [
                          _Consequence(
                            Cute.profile,
                            'Your friends',
                            'Your friend list is erased. You’ll need a new ID and a new invite link to reconnect.',
                          ),
                          SizedBox(height: 18),
                          _Consequence(
                            Cute.chats,
                            'Your conversations',
                            'All chats, including hidden chats, are deleted from this phone. Friends keep their copies.',
                          ),
                          SizedBox(height: 18),
                          _Consequence(
                            Cute.sticker,
                            'Your saved items',
                            'Saved stickers, voice messages and settings are removed from this phone.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text('Confirm log out', style: skin.rowTitle),
                    const SizedBox(height: 8),
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'Type '),
                          TextSpan(
                            text: _word,
                            style: TextStyle(
                              color: skin.ink,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const TextSpan(text: ' below to enable Log out.'),
                        ],
                      ),
                      style: skin.rowNote,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _typed,
                      autocorrect: false,
                      enableSuggestions: false,
                      textInputAction: TextInputAction.done,
                      decoration: InputDecoration(
                        hintText: 'Type here',
                        filled: true,
                        fillColor: skin.card,
                        border: OutlineInputBorder(
                          borderRadius: skin.round(16),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: skin.round(16),
                          borderSide: BorderSide(color: skin.accent, width: 2),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        shape: skin.pill(52),
                        minimumSize: const Size(0, 52),
                        foregroundColor: skin.accent,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Stay'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ListenableBuilder(
                      listenable: _typed,
                      builder: (_, _) => FilledButton(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 52),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          backgroundColor: const Color(0xFFB3261E),
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: skin.card,
                          disabledForegroundColor: skin.muted,
                        ),
                        onPressed: _typed.text.trim().toLowerCase() == _word
                            ? () => Navigator.pop(context, true)
                            : null,
                        child: const Text('Log out'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Consequence extends StatelessWidget {
  final Cute icon;
  final String title, body;
  const _Consequence(this.icon, this.title, this.body);

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      CuteIcon(icon, color: context.skin.accent),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: context.skin.rowTitle),
            const SizedBox(height: 4),
            Text(body, style: context.skin.rowNote.copyWith(height: 1.35)),
          ],
        ),
      ),
    ],
  );
}
