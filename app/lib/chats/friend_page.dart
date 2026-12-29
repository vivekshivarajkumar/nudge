import 'activity_settings.dart';
import '../faces/face.dart';
import 'verify_contact.dart';

import 'package:flutter/services.dart';

import 'package:flutter/material.dart';

import '../core/identity.dart';
import '../core/models.dart';
import '../widgets/verified_tick.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../looks/bubble/bubble.dart';
import '../looks/look_kit.dart';
import 'chat_themes.dart';
import 'lifetime.dart';
import '../core/ageing.dart';
import '../widgets/common.dart';
import '../widgets/cute_icons.dart';

enum ContactAction { message, nudge }

/// True when they were blocked. Their chat is gone then.
Future<bool> askBlock(BuildContext context, Chat chat) async {
  final store = StoreScope.read(context);
  if (!await confirm(
    context,
    'Block ${chat.title}?',
    'They can no longer reach you, and are not told. This chat is deleted '
        'from your phone. You can unblock them in Profile.',
    'Block',
  )) {
    return false;
  }
  store.block(chat);
  return true;
}

/// Rename our own identity wherever it is used. The friend's nickname
/// is a separate setting and applies only to this conversation.
Future<void> renameChatIdentity(
  BuildContext context,
  Chat chat,
  SeenAs me,
) async {
  final store = StoreScope.read(context);
  final value = await askText(
    context,
    'Rename in all chats and groups using this identity?',
    initial: me.name,
    button: 'Rename',
  );
  if (!context.mounted ||
      value == null ||
      store.displayedIdentity(chat)?.person != me) {
    return;
  }
  try {
    if (await store.renameIdentity(me, value)) return;
  } on Exception {
    // Keep the current page open if saving failed.
  }
  if (context.mounted) {
    toast(context, 'Couldn’t rename this identity. Try again.');
  }
}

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

  Future<void> _theme(BuildContext context) async {
    final choice = await pickChatTheme(
      context,
      chat.theme,
      context.skin,
      shared: !chat.isDemo,
    );
    if (choice != null && context.mounted) {
      StoreScope.read(context).setTheme(chat, choice);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context);
    final skin = context.skin;
    final online = store.isHere(chat);
    final status = online
        ? 'Online'
        : store.lastSeen(chat) ?? (chat.isDemo ? 'Sample chat' : null);
    final theme = chatThemeFor(chat.theme, skin);
    final accent = skin.accent;
    final danger = skin.isLight
        ? const Color(0xffbd3441)
        : const Color(0xffff8a95);
    final height = (MediaQuery.sizeOf(context).width * .51).clamp(152.0, 240.0);
    final type = Theme.of(context).textTheme;
    final text = type.bodyLarge!
        .merge(skin.rowTitle)
        .copyWith(color: skin.ink, fontWeight: FontWeight.w500);
    final secondary = type.bodyMedium!.merge(skin.rowNote);
    final arrow = CuteIcon(Cute.forward, color: skin.muted, size: 21);
    // Bubble's page is one quiet list. The others have cards, as on Profile.
    final flat = skin.kit is BubbleKit;
    Widget card(List<Widget> rows) => flat
        ? Column(children: rows)
        : Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Material(
              color: skin.card,
              shape: skin.kit.edge(skin, 18, raised: false),
              clipBehavior: Clip.antiAlias,
              child: Column(children: rows),
            ),
          );
    Widget divider() => Divider(
      height: 1,
      indent: 60,
      endIndent: 20,
      color: skin.ink.withValues(alpha: .08),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value:
          (skin.kit.darkCover
                  ? SystemUiOverlayStyle.light
                  : SystemUiOverlayStyle.dark)
              .copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: skin.page,
        body: SingleChildScrollView(
          child: Column(
            children: [
              Stack(
                alignment: Alignment.topCenter,
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: height,
                    child: RepaintBoundary(
                      child: skin.kit.cover(context, chat.id),
                    ),
                  ),
                  Positioned(
                    left: 12,
                    top: MediaQuery.paddingOf(context).top + 6,
                    child: IconButton(
                      tooltip: 'Back',
                      onPressed: () => Navigator.maybePop(context),
                      style: flat
                          ? IconButton.styleFrom(
                              backgroundColor: const Color(0x5504152e),
                            )
                          : IconButton.styleFrom(
                              backgroundColor: skin.page,
                              shape: skin.kit.edge(skin, 24, raised: true),
                            ),
                      icon: CuteIcon(
                        Cute.back,
                        color: flat ? Colors.white : skin.ink,
                        size: 22,
                      ),
                    ),
                  ),
                  Padding(
                    padding: EdgeInsets.only(top: height - 67),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: skin.round(62),
                        color: skin.page,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: ProfilePicture(chat.face, chat.title, size: 116),
                      ),
                    ),
                  ),
                ],
              ),
              SafeArea(
                top: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Column(
                      children: [
                        const SizedBox(height: 8),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: FriendName(
                            chat,
                            tick: 25,
                            style: flat
                                ? type.headlineMedium!.copyWith(
                                    color: skin.ink,
                                    letterSpacing: -.7,
                                    fontWeight: FontWeight.w700,
                                  )
                                : skin.kit
                                      .heading(skin, 28)
                                      .copyWith(color: skin.ink),
                          ),
                        ),
                        if (chat.nick != null || status != null)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(20, 3, 20, 0),
                            child: Text(
                              [
                                if (chat.nick != null) chat.name,
                                ?status,
                              ].join('  ·  '),
                              textAlign: TextAlign.center,
                              style: secondary,
                            ),
                          ),
                        const SizedBox(height: 21),
                        if (!chat.request)
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 22),
                            child: Row(
                              children: [
                                Expanded(
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: skin.strong,
                                      foregroundColor: skin.onStrong,
                                      minimumSize: const Size(0, 48),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                    icon: CuteIcon(
                                      Cute.chats,
                                      color: skin.onStrong,
                                      size: 21,
                                    ),
                                    onPressed: () => Navigator.pop(
                                      context,
                                      ContactAction.message,
                                    ),
                                    label: const Text('Message'),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: FilledButton.icon(
                                    style: FilledButton.styleFrom(
                                      backgroundColor: accent.withValues(
                                        alpha: .13,
                                      ),
                                      foregroundColor: accent,
                                      minimumSize: const Size(0, 48),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                    ),
                                    icon: CuteIcon(
                                      Cute.nudge,
                                      color: accent,
                                      size: 23,
                                    ),
                                    onPressed: () => Navigator.pop(
                                      context,
                                      ContactAction.nudge,
                                    ),
                                    label: const Text('Nudge'),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        SizedBox(height: flat ? 22 : 8),
                        if (flat)
                          Divider(
                            height: 1,
                            color: skin.ink.withValues(alpha: .09),
                          ),
                        ListTileTheme(
                          data: ListTileThemeData(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 22,
                              vertical: 5,
                            ),
                            iconColor: skin.ink,
                            titleTextStyle: text,
                            subtitleTextStyle: secondary,
                            minLeadingWidth: 24,
                            horizontalTitleGap: 16,
                          ),
                          child: Column(
                            children: [
                              card([
                                if (store.displayedIdentity(chat)?.person
                                    case final me?)
                                  ListTile(
                                    leading: skin.kit.picture(
                                      context,
                                      Person(me.face, me.name),
                                      24,
                                    ),
                                    title: Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            'They see you as ${me.name}',
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Tooltip(
                                          message: 'Rename identity',
                                          child: Icon(
                                            Icons.edit_outlined,
                                            size: 18,
                                            color: skin.muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    onTap: () =>
                                        renameChatIdentity(context, chat, me),
                                  ),
                                ListTile(
                                  leading: CuteIcon(
                                    Cute.edit,
                                    color: skin.ink,
                                    size: 23,
                                  ),
                                  title: const Text('Nickname'),
                                  subtitle: Text(
                                    chat.nick ?? 'Visible to both of you',
                                  ),
                                  trailing: arrow,
                                  onTap: () => _change(context),
                                ),
                                divider(),
                                ListTile(
                                  leading: CuteIcon(
                                    Cute.palette,
                                    color: skin.ink,
                                    size: 23,
                                  ),
                                  title: const Text('Chat theme'),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(theme.name, style: secondary),
                                      const SizedBox(width: 6),
                                      arrow,
                                    ],
                                  ),
                                  onTap: () => _theme(context),
                                ),
                                divider(),
                                if (chat.direct) ...[
                                  ListTile(
                                    leading: const Icon(
                                      Icons.privacy_tip_outlined,
                                      size: 23,
                                    ),
                                    title: const Text('Chat privacy'),
                                    trailing: arrow,
                                    onTap: () =>
                                        ActivitySettings.show(context, chat),
                                  ),
                                  ListTile(
                                    leading: const Icon(
                                      Icons.timer_outlined,
                                      size: 23,
                                    ),
                                    title: const Text('Disappearing messages'),
                                    subtitle: Text(lifetimeName(chat.life)),
                                    trailing: arrow,
                                    onTap: () => askLifetime(context, chat),
                                  ),
                                  divider(),
                                ],
                                ToggleRow(
                                  leading: CuteIcon(
                                    Cute.nudge,
                                    color: skin.ink,
                                    size: 23,
                                  ),
                                  title: const Text('Merge nudges'),
                                  subtitle: const Text(
                                    'Show repeats as a count',
                                  ),
                                  value: chat.mergeNudges,
                                  onChanged: (v) => store.setMerge(chat, v),
                                ),
                                if (Invite.isValidId(chat.id)) ...[
                                  divider(),
                                  ListTile(
                                    leading: chat.verified
                                        ? const VerifiedTick(size: 23)
                                        : const Icon(
                                            Icons.qr_code_scanner_rounded,
                                            size: 22,
                                          ),
                                    title: Text(
                                      chat.verified
                                          ? 'Verified by you'
                                          : 'Verify identity',
                                    ),
                                    subtitle: Text(switch ((
                                      chat.verified,
                                      chat.verifiedMe,
                                    )) {
                                      (true, true) =>
                                        '${chat.title} verified you too',
                                      (true, false) =>
                                        '${chat.title} has not verified you yet',
                                      (false, true) =>
                                        '${chat.title} verified you. Now scan them',
                                      _ => 'Scan their code in person',
                                    }),
                                    trailing: arrow,
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => VerifyContact(chat),
                                      ),
                                    ),
                                  ),
                                ],
                              ]),
                              if (chat.messages.isNotEmpty || !chat.isDemo)
                                card([
                                  if (chat.messages.isNotEmpty) ...[
                                    if (flat)
                                      Divider(
                                        height: 20,
                                        color: skin.ink.withValues(alpha: .09),
                                      ),
                                    ListTile(
                                      leading: CuteIcon(
                                        Cute.trash,
                                        color: danger,
                                        size: 23,
                                      ),
                                      title: Text(
                                        'Clear chat',
                                        style: text.copyWith(color: danger),
                                      ),
                                      onTap: () => _clear(context),
                                    ),
                                  ],
                                  if (!chat.isDemo)
                                    ListTile(
                                      leading: Icon(
                                        Icons.block_rounded,
                                        color: danger,
                                        size: 23,
                                      ),
                                      title: Text(
                                        'Block ${chat.title}',
                                        style: text.copyWith(color: danger),
                                      ),
                                      onTap: () async {
                                        final nav = Navigator.of(context);
                                        if (await askBlock(context, chat)) {
                                          nav.popUntil((r) => r.isFirst);
                                        }
                                      },
                                    ),
                                ]),
                            ],
                          ),
                        ),
                        const SizedBox(height: 16),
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
                  style: context.skin.kit
                      .heading(context.skin, 20)
                      .copyWith(color: context.skin.ink),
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
