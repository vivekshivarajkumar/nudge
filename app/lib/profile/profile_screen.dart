import 'dart:typed_data';

import '../widgets/dusk_sky.dart';

import 'package:flutter/material.dart';

import '../widgets/cute_icons.dart';

import '../chats/add_friend.dart';
import '../chats/look_picker.dart';
import '../chats/pattern_lock.dart';
import '../core/haptics.dart';
import '../core/sound.dart';
import '../core/store.dart';
import '../core/phone.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/nudge_orb.dart';
import 'log_out.dart';

class ProfileScreen extends StatelessWidget {
  final VoidCallback? onUpdateAvailable;
  const ProfileScreen({super.key, this.onUpdateAvailable});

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
                          previewName: p.name,
                          size: 84,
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
                  borderRadius: Brand.sheetCorners,
                  clipBehavior: Clip.antiAlias,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                    child: Column(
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
                                        Text('Your ID', style: skin.rowTitle),
                                        Text(
                                          '${shortId(store.myId)}  Safe to share',
                                          style: skin.rowNote,
                                        ),
                                      ],
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Show my code',
                                    onPressed: () => scanFriend(context),
                                    icon: Icon(
                                      Icons.qr_code_rounded,
                                      color: skin.accent,
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'Copy invite link',
                                    onPressed: () => copyInvite(context),
                                    icon: CuteIcon(
                                      Cute.copy,
                                      color: skin.accent,
                                    ),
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
                          title: 'Personalization',
                          children: [
                            _Row(
                              Cute.moon,
                              'Dark mode',
                              value: p.dark,
                              onChanged: store.setDark,
                            ),
                          ],
                        ),
                        _Card(
                          title: 'Notifications',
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
                              mark: Icons.vibration_rounded,
                              value: p.vibration,
                              onChanged: (v) {
                                store.saveProfile((p) => p.vibration = v);
                                if (v) Haptics.play(Haptic.tap);
                              },
                            ),
                            _Row(
                              Cute.bell,
                              'Hear the chime',
                              action: Icons.play_arrow_rounded,
                              onTap: () {
                                if (!p.sounds) {
                                  return toast(context, 'Turn on Sounds first');
                                }
                                store.sounds.play(Tone.bell);
                                store.bellRings.value++;
                              },
                            ),
                          ],
                        ),
                        _Card(
                          title: 'Privacy',
                          children: [
                            _Row(
                              Cute.seen,
                              'Seen, typing and online',
                              note: 'Share these with each other',
                              value: p.shareSeen,
                              onChanged: (v) =>
                                  store.saveProfile((p) => p.shareSeen = v),
                            ),
                            _Row(
                              Cute.lock,
                              'Ring for hidden chats',
                              value: p.ringForHidden,
                              onChanged: (v) =>
                                  store.saveProfile((p) => p.ringForHidden = v),
                            ),
                            const _FingerprintRow(),
                            _Row(
                              Cute.profile,
                              'Blocked people',
                              mark: Icons.block_rounded,
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const BlockedPeople(),
                                ),
                              ),
                            ),
                          ],
                        ),
                        _Card(
                          title: 'App',
                          children: [
                            if (Phone.android && store.updates != null)
                              _Row(
                                Cute.check,
                                'Check for updates',
                                mark: Icons.system_update_rounded,
                                onTap: () async {
                                  final newer = await store.updates!.look(
                                    asked: true,
                                  );
                                  if (!context.mounted) return;
                                  if (newer == true) {
                                    onUpdateAvailable?.call();
                                    return;
                                  }
                                  toast(
                                    context,
                                    newer == null
                                        ? 'Could not check. Are you online?'
                                        : 'You have the latest Nudge',
                                  );
                                },
                              ),
                            if (Phone.android ||
                                store.hasPattern ||
                                store.server != null)
                              _Row(
                                Cute.profile,
                                'Advanced settings',
                                mark: Icons.tune_rounded,
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const _AdvancedSettings(),
                                  ),
                                ),
                              ),
                            _Row(
                              Cute.profile,
                              'Log out',
                              mark: Icons.logout_rounded,
                              destructive: true,
                              onTap: () => askLogOut(context),
                            ),
                          ],
                        ),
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

class BlockedPeople extends StatelessWidget {
  const BlockedPeople({super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final skin = context.skin;
    final people = store.blockedPeople;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Blocked people'),
        foregroundColor: Colors.white,
        backgroundColor: skin.strong,
      ),
      body: people.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const NudgeOrb(size: 110, mood: OrbMood.happy, gaze: 0),
                  const SizedBox(height: 14),
                  Text('Nobody is blocked', style: skin.rowTitle),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _Card(
                  children: [
                    for (final (id, name) in people)
                      ListTile(
                        contentPadding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
                        title: Text(name, style: skin.rowTitle),
                        subtitle: Text(shortId(id), style: skin.rowNote),
                        trailing: TextButton(
                          onPressed: () async {
                            if (await confirm(
                              context,
                              'Unblock $name?',
                              'You are not friends again yet. Send them your '
                                  'invite link, or open theirs.',
                              'Unblock',
                            )) {
                              store.unblock(id);
                            }
                          },
                          child: const Text('Unblock'),
                        ),
                      ),
                  ],
                ),
              ],
            ),
    );
  }
}

class _AdvancedSettings extends StatelessWidget {
  const _AdvancedSettings();

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final skin = context.skin;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Advanced settings'),
        foregroundColor: Colors.white,
        backgroundColor: skin.strong,
        flexibleSpace: skin.isDusk
            ? CustomPaint(
                painter: DuskSky(night: !skin.isLight, planet: false),
                child: const SizedBox.expand(),
              )
            : DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: skin.backdrop),
                ),
                child: const SizedBox.expand(),
              ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _Card(
              children: [
                if (store.server case final server?)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.dns_rounded, color: skin.accent),
                        const SizedBox(width: 16),
                        Text('Server', style: skin.rowTitle),
                        const SizedBox(width: 12),
                        Expanded(
                          child: SelectableText(
                            server.label,
                            textAlign: TextAlign.end,
                            style: skin.rowNote,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (Phone.android)
                  _Row(
                    Cute.bell,
                    'Get nudges on time',
                    note: 'Let Nudge run while the phone sleeps',
                    onTap: () async {
                      if (!await Phone.batteryFree) {
                        return Phone.askBatteryFree();
                      }
                      if (context.mounted) toast(context, 'Already on');
                    },
                  ),
              ],
            ),
            if (store.hasPattern)
              _Card(
                children: [
                  _Row(
                    Cute.lock,
                    'Reset hidden mode',
                    destructive: true,
                    note: 'Deletes hidden messages and sticker packs',
                    onTap: () async {
                      if (await confirm(
                        context,
                        'Reset hidden mode?',
                        'Your pattern, all hidden messages and hidden packs '
                            'you added are deleted for good. The friends stay: set a new pattern to '
                            'see them. Their names come back when they write.',
                        'Reset',
                      )) {
                        store.resetHidden();
                      }
                    },
                  ),
                ],
              ),
          ],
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
          Flexible(
            child: Text(
              text,
              maxLines: pencil ? 1 : 2,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
          ),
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
  final String? title;
  final List<Widget> children;
  const _Card({this.title, required this.children});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title case final label?)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 0, 8),
            child: Semantics(
              header: true,
              child: Text(label, style: context.skin.rowTitle),
            ),
          ),
        Material(
          color: context.skin.card,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: Column(children: children),
        ),
      ],
    ),
  );
}

/// Settings share the same spacing whether the trailing control is a switch or an action.
class _Row extends StatelessWidget {
  final Cute icon;
  final String title;
  final String? note;
  final IconData? mark, action;
  final VoidCallback? onTap;
  final bool value, destructive;
  final ValueChanged<bool>? onChanged;
  const _Row(
    this.icon,
    this.title, {
    this.note,
    this.mark,
    this.action,
    this.onTap,
    this.value = false,
    this.destructive = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final color = destructive ? warning(context) : skin.accent;
    final leading = mark == null
        ? CuteIcon(icon, color: color)
        : Icon(mark, color: color);
    final label = Text(
      title,
      style: skin.rowTitle.copyWith(
        fontWeight: FontWeight.w500,
        color: destructive ? color : skin.ink,
      ),
    );
    final sub = note == null ? null : Text(note!, style: skin.rowNote);
    const padding = EdgeInsets.symmetric(horizontal: 16);
    return onChanged == null
        ? ListTile(
            contentPadding: padding,
            leading: leading,
            title: label,
            subtitle: sub,
            trailing: destructive
                ? null
                : action == null
                ? CuteIcon(Cute.forward, color: skin.muted)
                : Icon(action, color: skin.accent),
            onTap: onTap,
          )
        : SwitchListTile(
            contentPadding: padding,
            secondary: leading,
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
    if (!on) return store.forgetFinger();
    if (!store.hasPattern) {
      return toast(context, 'Tap the face beside Nudge and set a pattern');
    }
    await _look();
    if (!mounted) return;
    if (_state != 'ok') {
      return toast(context, "Add a finger in your phone's settings first");
    }
    Uint8List? key;
    await askWho(context, finger: false, onKey: (k) => key = k);
    if (key == null) return;
    final answer = await store.learnFinger(key!);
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
          note: 'Open hidden chats and packs with your finger',
          value: StoreScope.of(context).fingerReady,
          onChanged: _change,
        );
}
