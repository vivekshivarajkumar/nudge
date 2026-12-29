import 'add_friend.dart' show shortId;
import 'verify_contact.dart';
import 'activity_settings.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import 'seen_as.dart';

import '../core/ageing.dart';
import 'lifetime.dart';
import '../core/groups.dart';
import '../core/identity.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../core/transport.dart';
import '../faces/face.dart';
import '../looks/bubble/bubble.dart';
import '../looks/look_kit.dart';
import '../widgets/common.dart';
import '../widgets/cute_icons.dart';
import 'chat_screen.dart';
import 'chat_themes.dart';
import 'group_code.dart';

const _offline = 'You need to be connected for this. Try again in a moment.';

String _whyNot(BuildContext context) => StoreScope.read(context).online
    ? 'This server cannot do groups yet.'
    : _offline;

String peopleText(int n) => n == 1 ? '1 person' : '$n people';

/// A friend's picture, or two of the people in a group.
class ChatPicture extends StatelessWidget {
  final Chat chat;
  final double size;
  final bool fresh;
  const ChatPicture(
    this.chat, {
    super.key,
    required this.size,
    this.fresh = false,
  });

  @override
  Widget build(BuildContext context) {
    final group = chat.group;
    if (group == null) {
      return ProfilePicture(chat.face, chat.title, size: size, fresh: fresh);
    }
    final shown = [...group.others.take(2)];
    if (shown.length < 2 && group.myself != null) shown.add(group.myself!);
    if (shown.length < 2) {
      return ProfilePicture(chat.face, chat.title, size: size, fresh: fresh);
    }
    return Semantics(
      label: chat.title,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          children: [
            Positioned(
              right: 0,
              top: 0,
              child: MemberPicture(shown.last, size: size * .66),
            ),
            Positioned(
              left: 0,
              bottom: 0,
              child: MemberPicture(shown.first, size: size * .72, fresh: fresh),
            ),
          ],
        ),
      ),
    );
  }
}

class MemberPicture extends StatelessWidget {
  final Member member;
  final double size;
  final bool fresh;
  const MemberPicture(
    this.member, {
    super.key,
    required this.size,
    this.fresh = false,
  });

  @override
  Widget build(BuildContext context) => ProfilePicture(
    member.face ?? friendFace(member.id),
    member.name,
    size: size,
    fresh: fresh,
  );
}

/// The invitation in a chat with a friend.
class GroupCard extends StatelessWidget {
  final Message m;
  final Chat chat;
  const GroupCard(this.m, this.chat, {super.key});

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final (invite, name) = groupInviteOf(m.body)!;
    final store = StoreScope.of(context);
    final identity = store.seenAs(chat);
    return Container(
      width: 250,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      decoration: BoxDecoration(color: skin.card, borderRadius: skin.round(22)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            m.mine ? 'You invited them to' : 'Join the group',
            style: skin.rowNote,
          ),
          const SizedBox(height: 2),
          Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: skin.rowTitle.copyWith(fontSize: 19),
          ),
          if (!m.mine) ...[
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => joinGroup(context, invite, name, chat),
              child: Text(
                'Join as ${identity?.name ?? store.profile.name}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            TextButton(
              onPressed: () => joinGroup(context, invite, name),
              child: const Text('Choose another name'),
            ),
          ],
        ],
      ),
    );
  }
}

/// Goes into the chat, which says by itself how it is going.
Future<void> joinGroup(
  BuildContext context,
  Invite invite, [
  String? name,
  Chat? direct,
]) async {
  final store = StoreScope.read(context);
  SeenAs? as = direct == null ? null : store.seenAs(direct);
  if (direct == null && !store.inBy(invite)) {
    final yes = await askSeenAs(
      context,
      title: name == null ? 'Join this group?' : 'Join $name?',
      note:
          'Everyone in the group sees this name. Nudge sets up a new private '
          'connection with each member automatically.',
      button: 'Join',
      card: 'The group will see you as',
    );
    if (yes == null || !context.mounted) return;
    as = yes.as;
  }
  final chat = await store.joinGroup(invite, name, as);
  if (!context.mounted) return;
  if (chat == null) {
    return toast(context, _whyNot(context));
  }
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => ChatScreen(chat)));
}

/// Instead of the text field, while you cannot write.
class NotInGroup extends StatelessWidget {
  final Chat chat;
  const NotInGroup(this.chat, {super.key});

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context), skin = context.skin;
    final waiting =
        chat.group!.joining != null ||
        chat.group!.members.isNotEmpty && chat.group!.myself == null;
    return Material(
      color: skin.card,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                chat.group!.conflict
                    ? 'Group paused. Start a new group to continue.'
                    : chat.group!.paused
                    ? 'Waiting for missing ownership records.'
                    : waiting
                    ? 'Letting you in. This happens when the phone of the '
                          'person who invited you is on.'
                    : 'You are not in this group.',
                textAlign: TextAlign.center,
                style: TextStyle(color: skin.ink, fontSize: 15.5),
              ),
              TextButton(
                onPressed: () {
                  Navigator.pop(context);
                  if (waiting) store.leaveGroup(chat);
                  store.deleteChat(chat);
                },
                child: Text(waiting ? 'Do not join' : 'Delete chat'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Picks friends.
class _Friends extends StatelessWidget {
  final Set<Chat> chosen;
  final ValueChanged<Chat> onTap;
  final List<Chat> friends;
  final Map<Chat, GroupInviteChoice> choices;
  const _Friends(this.friends, this.chosen, this.choices, this.onTap);

  static List<Chat> of(Store store) => [
    for (final c in store.friends)
      if (c.direct && !c.request) c,
  ];

  @override
  Widget build(BuildContext context) {
    if (friends.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Text(
          'No friends to add yet. You can share a link to the group.',
          textAlign: TextAlign.center,
          style: context.skin.rowNote,
        ),
      );
    }
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .38,
      ),
      child: ListView(
        shrinkWrap: true,
        children: [
          for (final c in friends)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: chosen.contains(c),
              onChanged: chosen.contains(c) || choices.containsKey(c)
                  ? (_) => onTap(c)
                  : null,
              subtitle: Text(switch (choices[c]) {
                null => 'Chat unavailable',
                final choice => 'They know you as ${choice.sender.name}',
              }),
              secondary: ProfilePicture(c.face, c.title, size: 44),
              title: Text(c.title, style: context.skin.rowTitle),
            ),
        ],
      ),
    );
  }
}

/// A name and who to ask.
Future<void> newGroupSheet(BuildContext context) async {
  final chat = await showModalBottomSheet<Chat>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _PeopleSheet(null),
  );
  if (chat == null || !context.mounted) return;
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => ChatScreen(chat)));
}

class _PeopleSheet extends StatefulWidget {
  /// Null to make a new one.
  final Chat? chat;
  const _PeopleSheet(this.chat);

  @override
  State<_PeopleSheet> createState() => _PeopleSheetState();
}

class _PeopleSheetState extends State<_PeopleSheet> {
  final _name = TextEditingController();
  final _chosen = <Chat, GroupInviteChoice>{};
  var _busy = false;
  SeenAs? _as;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  GroupInviteChoice? _choice(Store store, Chat c) =>
      store.groupInviteChoice(c, group: widget.chat, creatingAs: _as);

  void _toggle(Chat friend) {
    final choice = _choice(StoreScope.read(context), friend);
    setState(() {
      if (_chosen.remove(friend) == null && choice != null) {
        _chosen[friend] = choice;
      }
    });
  }

  Future<void> _done({bool showLink = false}) async {
    if (_busy) return;
    final store = StoreScope.read(context);
    if (!store.online) return toast(context, _offline);
    final chosen = _chosen.values.toList();
    if (chosen.any((choice) => choice != _choice(store, choice.friend))) {
      setState(
        () => _chosen.removeWhere(
          (friend, choice) => choice != _choice(store, friend),
        ),
      );
      return toast(context, 'Identity changed. Select the chat again.');
    }
    setState(() => _busy = true);
    var chat = widget.chat;
    final failed = <String>[];
    try {
      chat ??= await store.createGroup(_name.text, const [], as: _as);
      if (!mounted) return;
      if (chat == null) return toast(context, _whyNot(context));
      for (final choice in chosen) {
        try {
          if (await store.inviteToGroup(
            chat,
            choice.friend,
            expected: choice,
          )) {
            _chosen.remove(choice.friend);
            continue;
          }
        } on Exception {
          // A relay or storage error for one chat must not resend earlier invites.
        }
        failed.add(choice.friend.title);
      }
      if (!mounted) return;
      if (failed.isNotEmpty) {
        toast(
          context,
          'Couldn’t invite ${failed.join(', ')}. Try again in Add people.',
        );
        if (widget.chat != null) return;
      } else if (showLink) {
        await _showGroupLink(context, chat);
        if (!mounted) return;
      } else if (widget.chat != null && chosen.isNotEmpty) {
        toast(
          context,
          chosen.length == 1 ? 'Invitation sent' : 'Invitations sent',
        );
      }
      Navigator.pop(context, chat);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fresh = widget.chat == null;
    final store = StoreScope.of(context);
    final friends = _Friends.of(store);
    final choices = {
      for (final friend in friends) friend: ?_choice(store, friend),
    };
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: AbsorbPointer(
          absorbing: _busy,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  fresh ? 'New group' : 'Add people',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                if (fresh) ...[
                  PillField(
                    controller: _name,
                    hint: 'Name of the group',
                    maxLength: Group.longestName,
                    words: true,
                    onCard: true,
                  ),
                  const SizedBox(height: 8),
                  SeenAsCard(
                    _as,
                    (v) => setState(() {
                      _as = v;
                      _chosen.clear();
                    }),
                    title: 'The group will see you as',
                  ),
                  const SizedBox(height: 12),
                ],
                if (!fresh) ...[
                  Text(
                    'In the group you’re ${widget.chat!.group!.myself?.name ?? store.profile.name}',
                    style: context.skin.rowNote,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                ],
                Text(
                  'Everyone sees the same name. Each member gets a separate connection with you.',
                  textAlign: TextAlign.center,
                  style: context.skin.rowNote,
                ),
                const SizedBox(height: 8),
                _Friends(friends, _chosen.keys.toSet(), choices, _toggle),
                const SizedBox(height: 12),
                ListenableBuilder(
                  listenable: _name,
                  builder: (_, _) => BigButton(
                    _busy
                        ? (_chosen.isEmpty
                              ? 'Preparing…'
                              : 'Sending private links…')
                        : fresh && _chosen.isEmpty
                        ? 'Make group'
                        : _chosen.length == 1
                        ? 'Send private link'
                        : 'Send private links',
                    onPressed:
                        _busy ||
                            (fresh
                                ? Group.cleanTitle(_name.text).isEmpty
                                : _chosen.isEmpty)
                        ? null
                        : _done,
                  ),
                ),
                const SizedBox(height: 6),
                if (_chosen.isEmpty)
                  ListenableBuilder(
                    listenable: _name,
                    builder: (_, _) => TextButton(
                      onPressed:
                          _busy ||
                              (fresh && Group.cleanTitle(_name.text).isEmpty)
                          ? null
                          : fresh
                          ? () => _done(showLink: true)
                          : () => _showGroupLink(context, widget.chat!),
                      child: Text(
                        fresh ? 'Make group and show link' : 'Show group link',
                      ),
                    ),
                  ),
                if (_chosen.isNotEmpty)
                  Text(
                    'Each selected chat gets its own one-use link. People can see which chat sent it.',
                    textAlign: TextAlign.center,
                    style: context.skin.rowNote,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The people in a group, and what the owner can do.
class GroupPage extends StatelessWidget {
  final Chat chat;
  const GroupPage(this.chat, {super.key});

  Group get group => chat.group!;

  Future<void> _rename(BuildContext context) async {
    final store = StoreScope.read(context);
    final name = await askText(
      context,
      'Name of the group',
      initial: chat.title,
      max: Group.longestName,
    );
    if (name != null) store.renameGroup(chat, name);
  }

  Future<void> _theme(BuildContext context) async {
    final store = StoreScope.read(context);
    final choice = await pickChatTheme(
      context,
      chat.theme,
      context.skin,
      shared: false,
    );
    if (choice != null) store.setTheme(chat, choice);
  }

  Future<void> _clear(BuildContext context) async {
    final store = StoreScope.read(context);
    if (await confirm(
      context,
      'Clear this chat?',
      'All messages are removed from this phone, for good. The others still '
          'have theirs.',
      'Clear chat',
    )) {
      store.clearChat(chat);
      if (context.mounted) toast(context, 'Chat cleared');
    }
  }

  Future<void> _leave(BuildContext context) async {
    final store = StoreScope.read(context);
    if (await confirm(
      context,
      'Leave ${chat.title}?',
      group.isOwner && group.others.isNotEmpty
          ? 'Transfer ownership first if you want someone to manage the group. If you leave now, members can still chat and leave, but nobody can manage the group.'
          : 'You no longer get messages from here. The others see that you left.',
      'Leave',
    )) {
      store.leaveGroup(chat);
      if (context.mounted) Navigator.pop(context);
    }
  }

  void _options(BuildContext context, Member m) {
    final store = StoreScope.read(context);
    if (!group.isIn || m.id == group.me) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(m.name, style: sheet.skin.rowTitle),
            const SizedBox(height: 6),
            ListTile(
              leading: const Icon(Icons.qr_code_scanner),
              title: Text(m.verified ? 'Verified by you' : 'Verify identity'),
              onTap: () {
                Navigator.pop(sheet);
                Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => VerifyContact(chat, member: m),
                  ),
                );
              },
            ),
            if (group.mayChange(m)) ...[
              ListTile(
                leading: Icon(
                  Icons.manage_accounts_outlined,
                  color: sheet.skin.ink,
                ),
                title: const Text('Transfer ownership'),
                subtitle: const Text('You will become a member'),
                onTap: () async {
                  Navigator.pop(sheet);
                  if (await confirm(
                    context,
                    'Make ${m.name} the owner?',
                    'Only ${m.name} will be able to manage membership and settings. Existing links will stop working.',
                    'Transfer',
                  )) {
                    await store.transferOwnership(chat, m);
                  }
                },
              ),
              ListTile(
                leading: CuteIcon(Cute.close, color: sheet.skin.ink),
                title: const Text('Remove from group'),
                onTap: () async {
                  Navigator.pop(sheet);
                  if (await confirm(
                    context,
                    'Remove ${m.name}?',
                    'They no longer get messages from here. The group link '
                        'changes, so they cannot come back with the old one.',
                    'Remove',
                  )) {
                    store.removeMember(chat, m);
                  }
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    StoreScope.of(context);
    final store = StoreScope.read(context), skin = context.skin;
    final owner = group.isIn && group.isOwner;
    final flat = skin.kit is BubbleKit;
    final danger = skin.isLight
        ? const Color(0xffbd3441)
        : const Color(0xffff8a95);
    final type = Theme.of(context).textTheme;
    final text = type.bodyLarge!
        .merge(skin.rowTitle)
        .copyWith(color: skin.ink, fontWeight: FontWeight.w500);
    final note = type.bodyMedium!.merge(skin.rowNote);
    final arrow = CuteIcon(Cute.forward, color: skin.muted, size: 21);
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
    Widget icon(Cute i) => CuteIcon(i, color: skin.ink, size: 23);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: skin.page,
        foregroundColor: skin.ink,
        leading: const BackButton(),
      ),
      backgroundColor: skin.page,
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListTileTheme(
              data: ListTileThemeData(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 3,
                ),
                iconColor: skin.ink,
                titleTextStyle: text,
                subtitleTextStyle: note,
                minLeadingWidth: 24,
                horizontalTitleGap: 16,
              ),
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  Center(child: ChatPicture(chat, size: 116)),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text(
                      chat.title,
                      textAlign: TextAlign.center,
                      style: skin.kit
                          .heading(skin, 27)
                          .copyWith(color: skin.ink),
                    ),
                  ),
                  Text(
                    peopleText(group.people.length),
                    textAlign: TextAlign.center,
                    style: note,
                  ),
                  const SizedBox(height: 14),
                  if (group.isIn && group.owner == null)
                    const ListTile(
                      title: Text('This group has no owner'),
                      subtitle: Text(
                        'You can keep chatting, leave or start a new group. Membership and settings are frozen.',
                      ),
                    ),
                  if (owner && group.requests.isNotEmpty)
                    card([
                      for (final m in group.requests.values)
                        ListTile(
                          title: Text(m.name),
                          subtitle: Text('Wants to join · ${shortId(m.id)}'),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Decline',
                                onPressed: () =>
                                    store.reviewRequest(chat, m, allow: false),
                                icon: const Icon(Icons.close),
                              ),
                              IconButton(
                                tooltip: 'Approve',
                                onPressed: group.full
                                    ? null
                                    : () => store.reviewRequest(
                                        chat,
                                        m,
                                        allow: true,
                                      ),
                                icon: const Icon(Icons.check),
                              ),
                            ],
                          ),
                        ),
                    ]),
                  if (owner)
                    card([
                      ListTile(
                        leading: const Icon(
                          Icons.person_add_alt_1_outlined,
                          size: 23,
                        ),
                        title: const Text('Add people'),
                        onTap: () => showModalBottomSheet<Chat>(
                          context: context,
                          showDragHandle: true,
                          isScrollControlled: true,
                          useSafeArea: true,
                          builder: (_) => _PeopleSheet(chat),
                        ),
                      ),
                      ListTile(
                        leading: const Icon(Icons.link_rounded, size: 23),
                        title: const Text('Group link'),
                        subtitle: const Text('You approve each request'),
                        trailing: arrow,
                        onTap: () => _showGroupLink(context, chat),
                      ),
                      ListTile(
                        leading: icon(Cute.edit),
                        title: const Text('Name'),
                        trailing: arrow,
                        onTap: () => _rename(context),
                      ),
                    ]),
                  card([
                    for (final m in group.people)
                      ListTile(
                        leading: MemberPicture(m, size: 44),
                        title: Text(m.id == group.me ? 'You' : m.name),
                        subtitle: switch (store.memberActivity(chat, m)) {
                          final String text => Text(text),
                          null => null,
                        },
                        trailing: m.role == Role.owner
                            ? Text(
                                'Owner',
                                style: note.copyWith(color: skin.accent),
                              )
                            : null,
                        onTap: group.isIn && m.id != group.me
                            ? () => _options(context, m)
                            : null,
                      ),
                  ]),
                  if (group.isIn && group.others.isNotEmpty)
                    card([
                      ListTile(
                        leading: const Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 23,
                        ),
                        title: const Text('Compare the group'),
                        subtitle: Text(switch (group.compared) {
                          null => 'Is everybody who they say they are?',
                          final who when who == group.everybody =>
                            'The same on another phone',
                          _ => 'People changed since you compared',
                        }),
                        trailing: arrow,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => GroupCode(chat)),
                        ),
                      ),
                    ]),
                  card([
                    ListTile(
                      leading: icon(Cute.palette),
                      title: const Text('Chat theme'),
                      subtitle: const Text('Only on your phone'),
                      trailing: arrow,
                      onTap: () => _theme(context),
                    ),
                    ListTile(
                      leading: const Icon(Icons.privacy_tip_outlined, size: 23),
                      title: const Text('Chat privacy'),
                      trailing: arrow,
                      onTap: () => ActivitySettings.show(context, chat),
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.timer_outlined,
                        color: skin.ink,
                        size: 23,
                      ),
                      title: const Text('Disappearing messages'),
                      subtitle: Text(lifetimeName(chat.life)),
                      trailing: owner ? arrow : null,
                      onTap: owner ? () => askLifetime(context, chat) : null,
                    ),
                    ToggleRow(
                      leading: icon(Cute.nudge),
                      title: const Text('Merge nudges'),
                      subtitle: const Text('Show repeats as a count'),
                      value: chat.mergeNudges,
                      onChanged: (v) => store.setMerge(chat, v),
                    ),
                  ]),
                  card([
                    ListTile(
                      leading: CuteIcon(Cute.trash, color: danger, size: 23),
                      title: Text(
                        'Clear chat',
                        style: text.copyWith(color: danger),
                      ),
                      onTap: () => _clear(context),
                    ),
                    if (group.isIn)
                      ListTile(
                        leading: Icon(
                          Icons.logout_rounded,
                          color: danger,
                          size: 23,
                        ),
                        title: Text(
                          'Leave group',
                          style: text.copyWith(color: danger),
                        ),
                        onTap: () => _leave(context),
                      ),
                  ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> _showGroupLink(BuildContext context, Chat chat) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _LinkSheet(chat),
    );

class _LinkSheet extends StatefulWidget {
  final Chat chat;
  const _LinkSheet(this.chat);

  @override
  State<_LinkSheet> createState() => _LinkSheetState();
}

class _LinkSheetState extends State<_LinkSheet> {
  Chat get chat => widget.chat;
  bool _creating = false, _failed = false;

  @override
  void initState() {
    super.initState();
    if (chat.group?.link == null) _makeLink();
  }

  Future<void> _makeLink() async {
    if (_creating) return;
    setState(() => _creating = true);
    String? link;
    try {
      link = await StoreScope.read(context).groupLink(chat, review: true);
    } on Exception {
      // A failed request can be retried from this sheet.
    }
    if (!mounted) return;
    setState(() {
      _creating = false;
      _failed = link == null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context), link = chat.group?.link;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              chat.title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 14),
            if (_creating)
              const LinkProgress()
            else if (link == null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 30),
                child: Text(
                  _failed ? _offline : 'The old link is off.',
                  style: context.skin.rowNote,
                ),
              )
            else
              ClipRRect(
                borderRadius: context.skin.round(24),
                child: SizedBox.square(
                  dimension: 230,
                  child: QrImageView(
                    data: link,
                    backgroundColor: Colors.white,
                    padding: const EdgeInsets.all(16),
                  ),
                ),
              ),
            const SizedBox(height: 16),
            if (!_creating && link != null) ...[
              Text(
                'Sharing in an existing chat reveals who sent the link.',
                style: context.skin.rowNote,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Builder(
                builder: (button) => BigButton(
                  'Share link',
                  onPressed: () {
                    final box = button.findRenderObject() as RenderBox?;
                    SharePlus.instance.share(
                      ShareParams(
                        text: 'Join “${chat.title}” on ${Brand.name}: $link',
                        sharePositionOrigin: box == null
                            ? null
                            : box.localToGlobal(Offset.zero) & box.size,
                      ),
                    );
                  },
                ),
              ),
              TextButton(
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: link));
                  if (context.mounted) toast(context, 'Link copied');
                },
                child: const Text('Copy link'),
              ),
              TextButton.icon(
                icon: const Icon(Icons.person_add_alt_1_outlined),
                label: const Text('Copy a one-use link'),
                onPressed: () async {
                  setState(() => _creating = true);
                  try {
                    final private = await store.privateGroupLink(chat);
                    if (private == null) throw StateError('Offline');
                    await Clipboard.setData(ClipboardData(text: private));
                    if (context.mounted) toast(context, 'One-use link copied');
                  } catch (_) {
                    if (context.mounted)
                      toast(context, 'Could not copy a one-use link');
                  } finally {
                    if (mounted) setState(() => _creating = false);
                  }
                },
              ),
              Text(
                'The first person to use this link joins without approval.',
                style: context.skin.rowNote,
                textAlign: TextAlign.center,
              ),
              TextButton(
                onPressed: () async {
                  if (await confirm(
                    context,
                    'Turn off this link?',
                    'Nobody can join with it any more. People who are in stay in.',
                    'Turn off',
                  )) {
                    await store.resetGroupLink(chat);
                  }
                },
                child: const Text('Turn off link'),
              ),
            ] else if (!_creating)
              BigButton('Make a new link', onPressed: _makeLink),
          ],
        ),
      ),
    );
  }
}
