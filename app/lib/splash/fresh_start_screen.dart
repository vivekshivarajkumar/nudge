import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/haptics.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/tor.dart';
import '../home.dart';
import '../main.dart';
import '../profile/log_out.dart' show warning;
import '../widgets/common.dart';

/// For phones with chats from an incompatible version.
/// Nothing is deleted, and nobody is contacted, until the button is tapped.
class FreshStartScreen extends StatefulWidget {
  const FreshStartScreen({super.key});
  @override
  State<FreshStartScreen> createState() => _FreshStartScreenState();
}

class _FreshStartScreenState extends State<FreshStartScreen> {
  FreshStep? _step;
  bool get _busy => _step != null;
  var _failed = false;

  Future<void> _begin() async {
    if (_busy) return;
    final store = StoreScope.read(context);
    Haptics.play(Haptic.tap);
    setState(() {
      _step = FreshStep.artwork;
      _failed = false;
    });
    try {
      await store.beginAgain(
        onStep: (step) {
          if (mounted) setState(() => _step = step);
        },
      );
      store.goOnline();
    } catch (_) {
      if (!mounted) return;
      return setState(() {
        _step = null;
        _failed = true;
      });
    }
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 420),
        pageBuilder: (_, _, _) => const Home(),
        transitionsBuilder: (_, a, _, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final storeReady = !StoreScope.of(context).mustBeginAgain;
    final text = TextStyle(color: skin.ink, fontSize: 16.5, height: 1.45);
    Widget line(IconData icon, String title, String about) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: skin.accent, size: 25),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.copyWith(fontWeight: FontWeight.w700)),
                Text(about, style: text.copyWith(color: skin.muted)),
              ],
            ),
          ),
        ],
      ),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.clear,
      child: Scaffold(
        backgroundColor: skin.page,
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(26, 44, 26, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Nudge is starting fresh',
                        // It is made for the coloured top of other pages.
                        style: skin.kit
                            .heading(skin, 29)
                            .copyWith(color: skin.ink),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Turning Keys 1.5 requires new identities and groups. '
                        'Older versions cannot join these conversations.',
                        style: text,
                      ),
                      const SizedBox(height: 28),
                      line(
                        Icons.delete_outline_rounded,
                        'Your old chats will be deleted',
                        'All messages, groups and friends, including hidden chats '
                            'will be deleted. This cannot be undone.',
                      ),
                      line(
                        Icons.favorite_border_rounded,
                        'The rest stays',
                        'Your name, picture, theme and sticker packs.',
                      ),
                      if (Tor.here)
                        line(
                          Icons.shield_outlined,
                          'Your IP address is hidden now',
                          'Everything goes through Tor. It is a bit slower. '
                              'You can turn it off above your chats.',
                        ),
                      line(
                        Icons.send_rounded,
                        'Send your friends a new link',
                        'Everybody needs the new Nudge, and a link of their '
                            'own.',
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(26, 4, 26, 18),
                child: Column(
                  children: [
                    if (_failed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          storeReady
                              ? 'Setup finished. Reopen Nudge to continue.'
                              : 'Setup paused. Check available space and try again.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: warning(context)),
                        ),
                      ),
                    if (_step case final step?) ...[
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          switch (step) {
                            FreshStep.artwork =>
                              'Keeping your picture and stickers…',
                            FreshStep.keys => 'Removing old chat keys…',
                            FreshStep.chats => 'Setting up new chats…',
                            FreshStep.files => 'Removing old attachments…',
                            FreshStep.finishing => 'Opening Nudge…',
                          },
                          textAlign: TextAlign.center,
                          style: text,
                        ),
                      ),
                      const SizedBox(height: 12),
                      LinearProgressIndicator(color: skin.accent),
                      const SizedBox(height: 12),
                    ] else
                      BigButton(
                        _failed && storeReady
                            ? 'Open Nudge'
                            : 'Delete old chats and start',
                        onPressed: _begin,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
