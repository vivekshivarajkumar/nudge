import '../chats/edit_identity.dart';
import '../chats/activity_settings.dart';

import 'dart:convert';
import 'dart:typed_data';

import '../widgets/dusk_sky.dart';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../widgets/cute_icons.dart';

import '../chats/add_friend.dart';
import '../chats/pattern_lock.dart';
import '../core/battery.dart';
import '../core/haptics.dart';
import '../core/identity.dart' show SeenAs;
import '../core/models.dart' show Chat;
import '../core/sound.dart';
import '../core/store.dart';
import '../core/phone.dart';
import '../core/theme.dart';
import '../looks/bubble/bubble.dart';
import '../looks/look_kit.dart';
import '../looks/look_chooser.dart';
import '../widgets/common.dart';
import '../widgets/nudge_orb.dart';
import 'battery_page.dart';
import 'licences.dart';
import '../chats/set_up.dart';
import '../core/tor.dart';
import 'log_out.dart';

class ProfileScreen extends StatelessWidget {
  final VoidCallback? onUpdateAvailable;
  const ProfileScreen({super.key, this.onUpdateAvailable});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final p = store.profile;
    final defaultFace = p.face == Brand.avatar;
    final identity = (localId: '', name: p.name, face: p.face);
    final skin = context.skin;
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 16, 14),
              child: Row(
                children: [
                  Container(
                    decoration: defaultFace
                        ? null
                        : BoxDecoration(
                            color: skin.kit.corner(46) == 46
                                ? Colors.white
                                : skin.card,
                            borderRadius: skin.round(46),
                            boxShadow: [
                              if (skin.kit.corner(46) > 0)
                                const BoxShadow(
                                  color: Color(0x33000000),
                                  blurRadius: 16,
                                  offset: Offset(0, 5),
                                ),
                            ],
                          ),
                    padding: defaultFace ? null : const EdgeInsets.all(4),
                    child: FaceButton(
                      face: p.face,
                      previewName: p.name,
                      size: defaultFace ? 92 : 84,
                      onChanged: (f) =>
                          editIdentity(context, identity, picture: f),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        InkWell(
                          onTap: () => editIdentity(context, identity),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    p.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: skin.kit.heading(skin, 25),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                CuteIcon(
                                  Cute.edit,
                                  size: 16,
                                  color: skin.onBackdrop,
                                ),
                              ],
                            ),
                          ),
                        ),
                        Text(
                          'Every friend and group knows\nyou by another ID',
                          style: TextStyle(
                            color: skin.onBackdrop.withValues(alpha: .9),
                            fontSize: 14.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
              child: Row(
                children: [
                  Expanded(
                    child: Builder(
                      builder: (button) => FilledButton(
                        style: _onSky(context),
                        onPressed: () => shareInvite(button),
                        child: const Text(
                          'Invite friends',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Show my code',
                    style: _onSky(context),
                    onPressed: () => scanFriend(context),
                    icon: const Icon(Icons.qr_code_rounded),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Copy invite link',
                    style: _onSky(context),
                    onPressed: () => copyInvite(context),
                    icon: CuteIcon(Cute.copy, color: skin.accent),
                  ),
                ],
              ),
            ),
            Expanded(
              child: skin.kit.sheet(
                context,
                title: 'Settings',
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                  child: Column(
                    children: [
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
                            Cute.lock,
                            'Hide names and messages',
                            mark: Icons.visibility_off_rounded,
                            value: p.hideNames,
                            onChanged: (v) {
                              store.saveProfile((p) => p.hideNames = v);
                              if (v) store.alerts?.clearAll();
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
                            'Privacy defaults',
                            note: 'Activity sharing and disappearing messages',
                            onTap: () => ActivitySettings.show(context),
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
                          if (!store.hiddenOpen)
                            _Row(
                              Cute.palette,
                              'Theme',
                              note: store.kit.group.label,
                              onTap: () => showLooks(context),
                            ),
                          _Row(
                            Cute.profile,
                            'Dark mode',
                            mark: Icons.dark_mode_rounded,
                            value: p.darkMode,
                            onChanged: (v) =>
                                store.saveProfile((p) => p.darkMode = v),
                          ),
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
    );
  }
}

/// Stands out on the coloured page of every look.
ButtonStyle _onSky(BuildContext context) => FilledButton.styleFrom(
  backgroundColor: context.skin.page,
  foregroundColor: context.skin.accent,
  minimumSize: const Size.square(50),
  shape: context.skin.kit.edge(context.skin, 25, raised: true),
  side: context.skin.kit.button(context.skin)?.side?.resolve({}),
  // The icon buttons beside it have no style of their own to take this from.
  backgroundBuilder: context.skin.kit.button(context.skin)?.backgroundBuilder,
  textStyle: Theme.of(context).textTheme.titleMedium!
      .copyWith(fontSize: 16, fontWeight: FontWeight.w600),
);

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
        foregroundColor: skin.onBackdrop,
        backgroundColor: skin.kit is BubbleKit
            ? skin.strong
            : skin.backdrop.first,
        systemOverlayStyle: skin.bars,
      ),
      body: people.isEmpty
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const LookFigure(size: 110, mood: OrbMood.happy, gaze: 0),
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

/// Your identities. All but the profile can be deleted.
class IdentitiesPage extends StatelessWidget {
  const IdentitiesPage({super.key});

  static String _uses(List<Chat> chats) {
    String count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';
    final groups = chats.where((c) => c.group != null).length;
    final friends = chats.length - groups;
    return [
      if (friends > 0) count(friends, 'friend'),
      if (groups > 0) count(groups, 'group'),
    ].join(', ');
  }

  Future<void> _delete(
    BuildContext context,
    SeenAs me,
    List<Chat> chats,
  ) async {
    final store = StoreScope.read(context);
    final owned = [
      for (final c in chats)
        if (c.group case final g? when g.isOwner && g.others.isNotEmpty)
          '“${c.title}”',
    ];
    if (!await confirm(
      context,
      'Delete ${me.name}?',
      [
        'Its chats and messages are deleted from this phone for good, you '
            'leave its groups, and its invite links stop working. Friends who '
            'know you by this name can no longer reach you.',
        if (owned.isNotEmpty)
          'Nobody can manage ${owned.join(', ')} after that. Transfer '
              'ownership first if somebody should.',
        if (store.hasPattern && !store.hiddenOpen)
          'Chats in hidden mode are not deleted.',
      ].join('\n\n'),
      'Delete',
    )) {
      return;
    }
    var done = false;
    try {
      done = await store.deleteIdentity(me);
    } on Exception {
      // Said below.
    }
    if (!context.mounted) return;
    toast(
      context,
      done
          ? '${me.name} is deleted'
          : 'Couldn’t delete this identity. Try again.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context), skin = context.skin;
    final all = store.identityChats;
    final others = all.keys.where((p) => p.localId.isNotEmpty).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final profile = (
      localId: '',
      name: store.profile.name,
      face: store.profile.face,
    );
    Widget row(SeenAs me) {
      final chats = all[me] ?? const <Chat>[], uses = _uses(chats);
      final fixed = me.localId.isEmpty;
      return ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
        leading: skin.kit.picture(context, Person(me.face, me.name), 42),
        onTap: () => editIdentity(context, me),
        title: Row(
          children: [
            Flexible(child: Text(me.name, style: skin.rowTitle)),
            const SizedBox(width: 6),
            Icon(Icons.edit_outlined, size: 16, color: skin.muted),
          ],
        ),
        subtitle: Text(
          uses.isNotEmpty
              ? uses
              : fixed
              ? 'Not used in a chat yet'
              : 'Pending invitation',
          style: skin.rowNote,
        ),
        trailing: fixed
            ? Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Text('Default', style: skin.rowNote),
              )
            : TextButton(
                style: TextButton.styleFrom(foregroundColor: warning(context)),
                onPressed: () => _delete(context, me, chats),
                child: Text('Delete', semanticsLabel: 'Delete ${me.name}'),
              ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Identities'),
        foregroundColor: skin.onBackdrop,
        backgroundColor: skin.kit is BubbleKit
            ? skin.strong
            : skin.backdrop.first,
        systemOverlayStyle: skin.bars,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _Card(children: [row(profile)]),
          if (others.isNotEmpty)
            _Card(children: [for (final me in others) row(me)]),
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
        foregroundColor: skin.onBackdrop,
        backgroundColor: skin.strong,
        systemOverlayStyle: skin.bars,
        flexibleSpace: skin.isDusk
            ? CustomPaint(
                painter: const DuskSky(planet: false),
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
                _Row(
                  Cute.profile,
                  'Identities',
                  note: 'See and delete your names',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const IdentitiesPage()),
                  ),
                ),
              ],
            ),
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
                if (Tor.here || store.profile.hideAddress)
                  _Row(
                    Cute.shield,
                    'Hide my IP address',
                    guard: true,
                    note: addressNote(store),
                    value: store.profile.hideAddress,
                    onChanged: store.hideAddress,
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
                if (store.battery case final battery? when Phone.android)
                  _Row(
                    Cute.profile,
                    'Battery report',
                    mark: Icons.battery_std_rounded,
                    note: 'What Nudge used this month',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => BatteryPage(
                          load: () async {
                            if (store.transport case final t?) {
                              await battery.tick(t.effort, now: true);
                            }
                            return battery.summary();
                          },
                          clear: () => battery.clear(store.transport?.effort),
                          share: () => _shareBattery(store, battery),
                        ),
                      ),
                    ),
                  ),
                _Row(
                  Cute.profile,
                  'Licenses',
                  mark: Icons.description_outlined,
                  onTap: () => openLicences(context),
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

/// The person picks who gets it. Nothing is ever sent by itself.
Future<void> _shareBattery(Store store, BatteryLog battery) async {
  if (store.transport case final t?) await battery.tick(t.effort, now: true);
  final text = await battery.report();
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(utf8.encode(text), mimeType: 'text/csv')],
      fileNameOverrides: ['nudge-battery.csv'],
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
          shape: context.skin.kit.edge(context.skin, 18, raised: false),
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

  /// A shield that turns red while it is on.
  final bool guard;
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
    this.guard = false,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final color = destructive ? warning(context) : skin.accent;
    final leading = mark == null
        ? CuteIcon(
            icon,
            color: guard && value ? skin.guard : color,
            filled: guard && value,
          )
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
        : ToggleRow(
            padding: padding,
            leading: leading,
            title: label,
            subtitle: sub,
            value: value,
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
      return toast(context, 'Tap the logo beside Nudge and set a pattern');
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
