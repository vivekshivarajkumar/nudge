import 'dart:io';

import 'package:flutter/material.dart';

import '../widgets/heart_reveal.dart';
import '../widgets/cute_icons.dart';

import '../chats/add_friend.dart';
import '../chats/look_picker.dart';
import '../chats/pattern_lock.dart';
import '../core/haptics.dart';
import '../core/sound.dart';
import '../core/store.dart';
import '../core/phone.dart';
import '../core/theme.dart';
import '../stickers/sticker_shop.dart';
import '../widgets/common.dart';
import 'log_out.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.profile;
    final skin = context.skin;
    return LookPage(
      colors: skin.backdrop,
      look: store.look,
      plain: store.hiddenOpen,
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 16, 24),
                child: Row(
                  children: [
                    DecoratedBox(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: Color(0x33000000),
                            blurRadius: 16,
                            offset: Offset(0, 5),
                          ),
                        ],
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: FaceButton(
                          face: p.face,
                          size: 92,
                          onChanged: (f) =>
                              store.saveProfile((p) => p.face = f),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _Editable(
                            p.name,
                            title: 'Your name',
                            max: 24,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 25,
                              letterSpacing: -.4,
                              fontWeight: FontWeight.w800,
                            ),
                            onSaved: (v) =>
                                store.saveProfile((p) => p.name = v),
                          ),
                          _Editable(
                            p.bio,
                            title: 'About you',
                            pencil: false,
                            max: 80,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                            onSaved: (v) => store.saveProfile((p) => p.bio = v),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Material(
                  color: skin.page,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
                    children: [
                      _Card(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 8, 10),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Your ID',
                                        style: TextStyle(
                                          color: skin.ink,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        '${shortId(store.myId)}  Safe to share',
                                        style: TextStyle(
                                          color: skin.muted,
                                          fontSize: 14,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Copy invite link',
                                  onPressed: () => copyInvite(context),
                                  icon: CuteIcon(Cute.copy, color: skin.ink),
                                ),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                            child: Builder(
                              builder: (button) => BigButton(
                                'Invite friends',
                                onPressed: () => shareInvite(button),
                              ),
                            ),
                          ),
                        ],
                      ),
                      _Card(
                        children: [
                          _Row(
                            Cute.sticker,
                            'Stickers',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const StickerShop(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      _Card(
                        children: [
                          Builder(
                            builder: (here) => _Row(
                              Cute.moon,
                              'Dark mode',
                              value: p.dark,
                              onChanged: (v) => HeartReveal.spread(
                                here,
                                () => store.saveProfile((p) => p.dark = v),
                              ),
                            ),
                          ),
                        ],
                      ),
                      _Card(
                        children: [
                          _Row(
                            Cute.sound,
                            'Sounds',
                            value: p.sounds,
                            onChanged: (v) =>
                                store.saveProfile((p) => p.sounds = v),
                          ),
                          _Row(
                            Cute.nudge,
                            'Vibration',
                            value: p.vibration,
                            onChanged: (v) {
                              store.saveProfile((p) => p.vibration = v);
                              Haptics.play(Haptic.tap); // a taste of it
                            },
                          ),
                          _Row(
                            Cute.bell,
                            'Hear the chime',
                            onTap: () {
                              if (!p.sounds)
                                return toast(context, 'Turn on Sounds first');
                              store.sounds.play(Tone.bell);
                              store.bellRings.value++;
                            },
                          ),
                        ],
                      ),
                      if (Platform.isAndroid)
                        _Card(
                          children: [
                            _Row(
                              Cute.bell,
                              'Get nudges on time',
                              note: 'Let Nudge run while the phone sleeps',
                              onTap: () async {
                                if (!await Phone.batteryFree) {
                                  return Phone.askBatteryFree();
                                }
                                if (context.mounted) {
                                  toast(context, 'Already on');
                                }
                              },
                            ),
                            if (store.updates case final updates?)
                              _Row(
                                Cute.check,
                                'Check for updates',
                                onTap: () async {
                                  // A newer one shows in the bar below.
                                  final newer = await updates.look(asked: true);
                                  if (newer == true || !context.mounted) return;
                                  toast(
                                    context,
                                    newer == null
                                        ? 'Could not check. Are you online?'
                                        : 'You have the latest Nudge',
                                  );
                                },
                              ),
                          ],
                        ),
                      _Card(
                        children: [
                          _Row(
                            Cute.seen,
                            'Seen, typing and online',
                            note: 'Off hides them, for you and for them',
                            value: p.shareSeen,
                            onChanged: (v) =>
                                store.saveProfile((p) => p.shareSeen = v),
                          ),
                          _Row(
                            Cute.lock,
                            'Ring for hidden chats',
                            note: 'Off keeps hidden messages silent',
                            value: p.ringForHidden,
                            onChanged: (v) =>
                                store.saveProfile((p) => p.ringForHidden = v),
                          ),
                          const _FingerprintRow(),
                          if (store.hasPattern)
                            _Row(
                              Cute.lock,
                              'Reset hidden mode',
                              note: 'Deletes the messages in hidden chats',
                              onTap: () async {
                                if (await confirm(
                                  context,
                                  'Reset hidden mode?',
                                  'Your pattern and all hidden messages are deleted '
                                      'for good. The friends stay: set a new '
                                      'pattern, then search for them.',
                                  'Reset',
                                )) {
                                  store.resetHidden();
                                }
                              },
                            ),
                        ],
                      ),
                      _Card(
                        children: [
                          if (store.server case final server?)
                            ListTile(
                              leading: Icon(Icons.dns_rounded, color: skin.ink),
                              title: Text(
                                'Server',
                                style: TextStyle(
                                  color: skin.ink,
                                  fontSize: 16.5,
                                ),
                              ),
                              subtitle: Text(
                                server.label,
                                style: TextStyle(
                                  color: skin.muted,
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          ListTile(
                            leading: Icon(
                              Icons.logout_rounded,
                              color: warning(context),
                            ),
                            title: Text(
                              'Log out',
                              style: TextStyle(
                                color: warning(context),
                                fontSize: 16.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            onTap: () => askLogOut(context),
                          ),
                        ],
                      ),
                    ],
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

class _Editable extends StatelessWidget {
  final String text, title;
  final int max;
  final TextStyle style;
  final ValueChanged<String> onSaved;
  final bool pencil;
  const _Editable(
    this.text, {
    required this.title,
    required this.max,
    required this.style,
    required this.onSaved,
    this.pencil = true,
  });

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () async {
      final v = await askText(context, title, initial: text, max: max);
      if (v != null) onSaved(v);
    },
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Flexible(child: Text(text, style: style)),
          if (pencil) ...[
            const SizedBox(width: 6),
            CuteIcon(Cute.edit, size: 16, color: style.color!),
          ],
        ],
      ),
    ),
  );
}

class _Card extends StatelessWidget {
  final List<Widget> children;
  const _Card({required this.children});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: context.skin.card,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    ),
  );
}

/// A switch when [onChanged] is given, otherwise a tappable row.
class _Row extends StatelessWidget {
  final Cute icon;
  final String title;
  final String? note;
  final IconData? mark; // in place of [icon]
  final VoidCallback? onTap;
  final bool value;
  final ValueChanged<bool>? onChanged;
  const _Row(
    this.icon,
    this.title, {
    this.note,
    this.mark,
    this.onTap,
    this.value = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final label = Text(
      title,
      style: TextStyle(color: skin.ink, fontSize: 16.5),
    );
    final sub = note == null
        ? null
        : Text(note!, style: TextStyle(color: skin.muted, fontSize: 14));
    return onChanged == null
        ? ListTile(
            leading: CuteIcon(icon, color: skin.ink),
            title: label,
            subtitle: sub,
            trailing: CuteIcon(Cute.forward, color: skin.muted),
            onTap: onTap,
          )
        : SwitchListTile(
            secondary: mark == null
                ? CuteIcon(icon, color: skin.ink)
                : Icon(mark, color: skin.ink, size: 24),
            title: label,
            subtitle: sub,
            value: value,
            activeTrackColor: skin.strong,
            onChanged: onChanged,
          );
  }
}

/// Only on phones that have a reader. Switching it on takes the pattern first,
/// so that somebody else holding the phone cannot let themselves in.
class _FingerprintRow extends StatefulWidget {
  const _FingerprintRow();
  @override
  State<_FingerprintRow> createState() => _FingerprintRowState();
}

class _FingerprintRowState extends State<_FingerprintRow> {
  var _state = 'none';

  @override
  void initState() {
    super.initState();
    _look();
  }

  Future<void> _look() async {
    final now = await Phone.fingerprint;
    if (mounted && now != _state) setState(() => _state = now);
  }

  Future<void> _change(bool on) async {
    final store = StoreScope.read(context);
    if (!on) return store.saveProfile((p) => p.fingerprint = false);
    if (!store.hasPattern) {
      return toast(context, 'Tap the heart beside Nudge and set a pattern');
    }
    await _look();
    if (!mounted) return;
    if (_state != 'ok') {
      return toast(context, "Add a finger in your phone's settings first");
    }
    final known = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.skin.strong,
      builder: (sheet) => SafeArea(
        child: SizedBox(
          width: double.infinity,
          height: 350,
          child: PatternLock(
            check: true,
            onClose: () => Navigator.pop(sheet, true),
          ),
        ),
      ),
    );
    if (known != true) return;
    final answer = await Phone.askFingerprint(switchOn: true);
    if (answer == 'ok') store.saveProfile((p) => p.fingerprint = true);
    if (answer == 'changed' && mounted) {
      toast(context, "Add a finger in your phone's settings first");
    }
  }

  @override
  Widget build(BuildContext context) => _state == 'none'
      ? const SizedBox.shrink()
      : _Row(
          Cute.lock,
          mark: Icons.fingerprint_rounded,
          'Fingerprint',
          note: 'Open hidden chats with your finger',
          value: StoreScope.of(context).profile.fingerprint,
          onChanged: _change,
        );
}
