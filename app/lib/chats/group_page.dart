import 'add_friend.dart' show brokenInvite, shortId;
import 'verify_contact.dart';
import 'activity_settings.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'seen_as.dart';
import 'edit_identity.dart';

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

/// A group shows its active members, including the local member.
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
    final people = group.people;
    if (people.length < 2 || !group.isIn) {
      return ProfilePicture(chat.face, chat.title, size: size, fresh: fresh);
    }
    final shown = [
      group.myself!,
      ...people.where((m) => m.id != group.me).take(people.length > 4 ? 2 : 3),
    ];
    final positions = switch (people.length) {
      2 => [Alignment.topRight, Alignment.bottomLeft],
      3 => [Alignment.topCenter, Alignment.bottomLeft, Alignment.bottomRight],
      _ => [
        Alignment.topLeft,
        Alignment.topRight,
        Alignment.bottomLeft,
        Alignment.bottomRight,
      ],
    };
    final diameter =
        size *
        (people.length == 2
            ? .68
            : people.length == 3
            ? .56
            : .50);
    return Semantics(
      label: chat.title,
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          children: [
            for (final (i, position) in positions.indexed)
              Align(
                alignment: position,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.skin.page,
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(size * .018),
                    child: i < shown.length
                        ? ClipOval(
                            child: MemberPicture(
                              shown[i],
                              size: diameter - size * .036,
                              fresh: fresh && i == 1,
                            ),
                          )
                        : CircleAvatar(
                            radius: (diameter - size * .036) / 2,
                            backgroundColor: context.skin.strong,
                            child: FittedBox(
                              child: Text(
                                '+${people.length - shown.length}',
                                style: TextStyle(
                                  fontSize: size * .20,
                                  color: context.skin.onStrong,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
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
  final Chat source;
  const GroupCard(this.m, this.source, {super.key});

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final (invite, name) = groupInviteOf(m.body)!;
    final store = StoreScope.of(context);
    final joined = m.mine ? null : store.joinedBy(invite);
    void open() => joinGroup(context, invite, name, source);

    return GestureDetector(
      onTap: m.mine ? null : open,
      excludeFromSemantics: true,
      child: Container(
        width: 250,
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
        decoration: BoxDecoration(
          color: skin.card,
          borderRadius: skin.round(22),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              m.mine
                  ? invite.ticket != null
                        ? 'You sent an invitation'
                        : 'You shared a group link'
                  : joined == null
                  ? 'Group invitation'
                  : _joinedText(store, joined),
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
                onPressed: open,
                child: Text(
                  joined == null ? 'View invitation' : 'Open group',
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Which of your identities is in already. The same link may have come to
/// several of them.
String _joinedText(Store store, Chat group) {
  if (!group.group!.isIn) return 'Waiting to be let in';
  final me = store.displayedIdentity(group)?.person;
  return me == null ? 'Already joined' : 'Already joined as ${me.name}';
}

/// A direct invitation follows the identity already in use in its chat.
Future<void> joinGroup(
  BuildContext context,
  Invite invite, [
  String? name,
  Chat? source,
]) async {
  final store = StoreScope.read(context);
  if (!store.takes(invite)) return toast(context, brokenInvite);
  final joined = store.joinedBy(invite);
  SeenAs? as;
  if (joined == null && invite.ticket != null) {
    final bound = source == null || !source.direct
        ? null
        : store.displayedIdentity(source)?.person;
    if (bound == null) {
      return toast(context, 'Open this invitation in the original chat.');
    }
    if (!await confirm(
          context,
          name == null ? 'Join this group?' : 'Join $name?',
          'You’ll join as ${bound.name}.',
          'Join',
        ) ||
        !context.mounted) {
      return;
    }
    as = bound;
  } else if (joined == null) {
    final yes = await askSeenAs(
      context,
      title: name == null ? 'Join this group?' : 'Join $name?',
      note: 'Everyone in the group sees this name.',
      button: 'Join',
      card: 'The group will see you as',
    );
    if (yes == null || !context.mounted) return;
    as = yes.as;
  }
  final chat = await store.joinGroup(invite, name, as, source);
  if (!context.mounted) return;
  if (chat == null) {
    return toast(context, _whyNot(context));
  }
  // An invitation in a chat says so itself.
  if (joined != null && name == null) toast(context, _joinedText(store, chat));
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
    final group = chat.group!;
    final waiting =
        group.joining != null ||
        group.members.isNotEmpty && group.myself == null;
    if (!waiting && !group.paused && group.myself?.isIn == false) {
      return _GroupHistoryBar(chat);
    }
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

class _GroupHistoryBar extends StatelessWidget {
  final Chat chat;
  const _GroupHistoryBar(this.chat);

  Future<void> _delete(BuildContext context) async {
    final store = StoreScope.read(context);
    final delete = await confirm(
      context,
      'Delete this chat?',
      'This permanently deletes the messages from this phone.',
      'Delete',
    );
    if (!delete || !context.mounted || chat.group!.myself?.isIn != false) {
      return;
    }
    Navigator.pop(context);
    store.deleteChat(chat);
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    return Material(
      color: skin.page,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Divider(height: 1, color: skin.muted.withValues(alpha: .15)),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Text(
                'You’re no longer a member.',
                textAlign: TextAlign.center,
                style: skin.rowNote.copyWith(color: skin.ink, fontSize: 15),
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: skin.accent),
              onPressed: () => _delete(context),
              child: const Text('Delete chat'),
            ),
          ],
        ),
      ),
    );
  }
}

typedef _CreatedGroup = ({Chat chat, bool offerLink});

Future<void> newGroupSheet(BuildContext context, {SeenAs? identity}) async {
  final result = await showModalBottomSheet<_CreatedGroup>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _NewGroupSheet(identity),
  );
  if (result == null || !context.mounted) return;
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => ChatScreen(result.chat)));
  if (result.offerLink) await _offerGroupLink(context, result.chat);
}

// Only an explicit tap creates a link or writes to the clipboard.
Future<void> _offerGroupLink(BuildContext context, Chat chat) async {
  var busy = false;
  String? error;
  final copied = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => StatefulBuilder(
      builder: (sheet, update) {
        Future<void> copy() async {
          if (busy) return;
          update(() {
            busy = true;
            error = null;
          });
          final result = await _copyGroupLink(sheet, chat);
          if (!sheet.mounted) return;
          if (result?.copied == true &&
              ModalRoute.of(sheet)?.isCurrent == true) {
            Navigator.pop(sheet, true);
            return;
          }
          update(() {
            busy = false;
            error = result?.message;
          });
        }

        return SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Invite members',
                  style: sheet.skin.rowTitle.copyWith(fontSize: 21),
                ),
                const SizedBox(height: 8),
                Text(
                  error ?? 'Share the link so people can request to join.',
                  style: sheet.skin.rowNote,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 18),
                if (busy)
                  const LinkProgress()
                else
                  BigButton('Copy link', onPressed: copy),
                TextButton(
                  onPressed: () => Navigator.pop(sheet),
                  child: const Text('Not now'),
                ),
              ],
            ),
          ),
        );
      },
    ),
  );
  if (copied == true && context.mounted) toast(context, 'Group link copied');
}

class _NewGroupSheet extends StatefulWidget {
  final SeenAs? identity;
  const _NewGroupSheet(this.identity);

  @override
  State<_NewGroupSheet> createState() => _NewGroupSheetState();
}

class _NewGroupSheetState extends State<_NewGroupSheet> {
  final _name = TextEditingController();
  bool _busy = false;
  late SeenAs? _as = widget.identity?.localId == '' ? null : widget.identity;
  final _selected = <Chat, ({String contact, SeenAs sender})>{};

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _choose(SeenAs? identity) {
    setState(() {
      if (_as?.localId != identity?.localId) _selected.clear();
      _as = identity;
    });
  }

  Future<void> _make() async {
    final title = Group.cleanTitle(_name.text);
    if (_busy || title.isEmpty) return;
    final store = StoreScope.read(context);
    final route = ModalRoute.of(context);
    bool stillOpen() => mounted && route?.isCurrent == true;
    // Freeze the names and identities seen at confirmation. sendGroupLink
    // rechecks every recipient after creation and again after making the link.
    final targets = <GroupLinkTarget>[
      for (final entry in _selected.entries)
        (
          friend: entry.key,
          contact: entry.value.contact,
          title: title,
          sender: entry.value.sender,
          member: _as ?? entry.value.sender,
        ),
    ];
    FocusScope.of(context).unfocus();
    setState(() => _busy = true);
    try {
      final chat = await store.createGroup(title, as: _as);
      if (!mounted || !stillOpen()) return;
      if (chat == null) return toast(context, _whyNot(context));
      if (targets.isNotEmpty) {
        var sent = false;
        try {
          sent = await store.sendGroupLink(chat, targets, stillOpen: stillOpen);
        } on Exception {
          // The group already exists. Let the owner retry from its info page.
        }
        if (mounted && stillOpen() && !sent) {
          toast(
            context,
            'Group created. Check your contacts and retry from Invite members.',
          );
        }
      }
      if (mounted && stillOpen()) {
        Navigator.pop<_CreatedGroup>(context, (
          chat: chat,
          offerLink: targets.isEmpty,
        ));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context), skin = context.skin;
    final contacts = {
      for (final chat in store.visibleChats)
        if (store.groupInviteSender(_as, chat) case final sender?)
          chat: (contact: chat.title, sender: sender),
    };
    _selected.removeWhere((chat, target) => contacts[chat] != target);
    final people = contacts.keys.toList();
    final count = _selected.length;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, keyboard),
      child: SafeArea(
        child: AbsorbPointer(
          absorbing: _busy,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: CustomScrollView(
                  shrinkWrap: true,
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'New group',
                            textAlign: TextAlign.center,
                            style: skin.rowTitle.copyWith(fontSize: 22),
                          ),
                          const SizedBox(height: 14),
                          PillField(
                            controller: _name,
                            hint: 'Name of the group',
                            maxLength: Group.longestName,
                            words: true,
                            onCard: true,
                          ),
                          const SizedBox(height: 12),
                          SeenAsCard(
                            _as,
                            _choose,
                            title: 'The group will see you as',
                          ),
                          const SizedBox(height: 18),
                          if (people.isNotEmpty)
                            Text('Invite contacts', style: skin.rowTitle),
                          const SizedBox(height: 6),
                        ],
                      ),
                    ),
                    SliverList.builder(
                      itemCount: people.length,
                      itemBuilder: (_, i) {
                        final friend = people[i];
                        return _InviteContact(
                          friend,
                          selected: _selected.containsKey(friend),
                          onChanged: (checked) {
                            FocusScope.of(context).unfocus();
                            setState(() {
                              if (checked) {
                                _selected[friend] = contacts[friend]!;
                              } else {
                                _selected.remove(friend);
                              }
                            });
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (_busy)
                const LinkProgress()
              else
                ListenableBuilder(
                  listenable: _name,
                  builder: (_, _) {
                    final ready = Group.cleanTitle(_name.text).isNotEmpty;
                    return BigButton(
                      count == 0
                          ? 'Create group'
                          : 'Create and invite ($count)',
                      onPressed: ready ? _make : null,
                    );
                  },
                ),
              const SizedBox(height: 10),
            ],
          ),
        ),
      ),
    );
  }
}

class _InviteContact extends StatelessWidget {
  final Chat friend;
  final bool selected;
  final ValueChanged<bool>? onChanged;
  const _InviteContact(
    this.friend, {
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => CheckboxListTile(
    key: ObjectKey(friend),
    contentPadding: EdgeInsets.zero,
    value: selected,
    onChanged: onChanged == null
        ? null
        : (checked) => onChanged!(checked == true),
    secondary: IgnorePointer(
      child: ProfilePicture(friend.face, friend.title, size: 40),
    ),
    title: Text(friend.title, style: context.skin.rowTitle),
  );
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
    final me = store.displayedIdentity(chat)?.person;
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
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (owner) const SizedBox(width: 48),
                        Flexible(
                          child: Text(
                            chat.title,
                            textAlign: TextAlign.center,
                            style: skin.kit
                                .heading(skin, 27)
                                .copyWith(color: skin.ink),
                          ),
                        ),
                        if (owner)
                          IconButton(
                            tooltip: 'Edit group name',
                            onPressed: () => _rename(context),
                            icon: CuteIcon(
                              Cute.edit,
                              size: 19,
                              color: skin.accent,
                            ),
                          ),
                      ],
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
                        leading: Icon(
                          Icons.group_add_outlined,
                          color: skin.accent,
                        ),
                        title: const Text('Invite members'),
                        subtitle: const Text('Copy or send a link'),
                        trailing: arrow,
                        onTap: () => _showGroupLink(context, chat),
                      ),
                    ]),
                  card([
                    for (final m in group.people)
                      ListTile(
                        leading: MemberPicture(m, size: 44),
                        title: m.id == group.me && me != null
                            ? Row(
                                children: [
                                  Flexible(child: Text('You · ${me.name}')),
                                  const SizedBox(width: 8),
                                  Tooltip(
                                    message: 'Edit identity',
                                    child: Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                      color: skin.muted,
                                    ),
                                  ),
                                ],
                              )
                            : Text(m.id == group.me ? 'You' : m.name),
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
                        onTap: !group.isIn
                            ? null
                            : m.id != group.me
                            ? () => _options(context, m)
                            : me == null
                            ? null
                            : () => editIdentity(context, me, chat: chat),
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
      backgroundColor: context.skin.page,
      builder: (_) => _LinkSheet(chat),
    );

class _LinkSheet extends StatefulWidget {
  final Chat chat;
  const _LinkSheet(this.chat);

  @override
  State<_LinkSheet> createState() => _LinkSheetState();
}

typedef _CopyResult = ({bool copied, String message});

Future<_CopyResult?> _copyGroupLink(
  BuildContext context,
  Chat chat, {
  bool once = false,
}) async {
  final store = StoreScope.read(context);
  final route = ModalRoute.of(context);
  try {
    final link = await (once
        ? store.privateGroupLink(chat)
        : store.groupLink(chat));
    if (!context.mounted || route?.isCurrent != true) return null;
    if (link == null) {
      return (
        copied: false,
        message: store.online ? 'Couldn’t create a link. Try again.' : _offline,
      );
    }
    await Clipboard.setData(ClipboardData(text: link));
    return (
      copied: true,
      message: once ? 'One-use link copied' : 'Group link copied',
    );
  } on Exception {
    return (copied: false, message: 'Couldn’t copy the link. Try again.');
  }
}

class _LinkSheetState extends State<_LinkSheet> {
  Chat get chat => widget.chat;
  bool _busy = false;
  bool? _once;
  _CopyResult? _result;

  Future<void> _copy({required bool once}) async {
    if (_busy) return;
    setState(() {
      _once = once;
      _result = null;
      _busy = true;
    });
    final result = await _copyGroupLink(context, chat, once: once);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _result = result;
    });
  }

  Future<void> _send() async {
    final sent = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (_) => _SendGroupLink(chat),
    );
    if (sent == true && mounted) {
      toast(context, 'Invitations sent');
      Navigator.pop(context);
    }
  }

  Future<void> _turnOff() async {
    final store = StoreScope.read(context);
    if (await confirm(
      context,
      'Turn off the reusable link?',
      'The reusable link will stop working. Current members stay in the group.',
      'Turn off',
    )) {
      if (!mounted || !chat.group!.isOwner) return;
      setState(() {
        _busy = true;
        _once = null;
        _result = null;
      });
      try {
        await store.resetGroupLink(chat);
      } finally {
        if (mounted) setState(() => _busy = false);
      }
    }
  }

  Widget _option({required bool once}) {
    final skin = context.skin;
    final result = _once == once ? _result : null;
    final copying = _busy && _once == once;
    return Material(
      color: skin.card,
      shape: skin.kit.edge(skin, 20, raised: false),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: skin.accent.withValues(alpha: .12),
                    borderRadius: skin.round(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Icon(
                      once
                          ? Icons.person_add_alt_1_rounded
                          : Icons.groups_rounded,
                      color: skin.accent,
                      size: 25,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        once ? 'One-use link' : 'Reusable link',
                        style: skin.rowTitle,
                      ),
                      Text(
                        once
                            ? 'One person joins without approval.'
                            : 'Approval required.',
                        style: skin.rowNote,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (copying)
              const LinkProgress()
            else if (once)
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: skin.accent,
                  side: BorderSide(color: skin.accent.withValues(alpha: .65)),
                  shape: skin.pill(48),
                  minimumSize: const Size(0, 48),
                ),
                onPressed: _busy ? null : () => _copy(once: true),
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text(
                  'Copy a one-use link',
                  textAlign: TextAlign.center,
                ),
              )
            else
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                onPressed: _busy ? null : () => _copy(once: false),
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text(
                  'Copy group link',
                  textAlign: TextAlign.center,
                ),
              ),
            if (result != null)
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        result.copied
                            ? Icons.check_circle_outline
                            : Icons.info_outline,
                        color: skin.accent,
                        size: 18,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          result.message,
                          style: skin.rowNote.copyWith(color: skin.ink),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (once)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Each copy creates a new link.',
                  textAlign: TextAlign.center,
                  style: skin.rowNote,
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context),
        group = chat.group!,
        skin = context.skin;
    final identity = store.displayedIdentity(chat);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              chat.title,
              textAlign: TextAlign.center,
              style: skin.kit.heading(skin, 24).copyWith(color: skin.ink),
            ),
            const SizedBox(height: 12),
            if (!group.isOwner || identity == null)
              Text('Group links are unavailable.', style: skin.rowNote)
            else ...[
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 6,
                children: [
                  Text(
                    'Members see you as',
                    style: skin.rowNote,
                    textAlign: TextAlign.center,
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      MemberPicture(group.myself!, size: 36),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          identity.person.name,
                          style: skin.rowTitle.copyWith(color: skin.accent),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 18),
              if (group.full)
                Text('This group is full.', style: skin.rowNote)
              else ...[
                BigButton('Invite contacts', onPressed: _busy ? null : _send),
                const SizedBox(height: 12),
                _option(once: false),
                const SizedBox(height: 12),
                _option(once: true),
              ],
              if (group.link != null)
                TextButton(
                  onPressed: _busy ? null : _turnOff,
                  child: const Text('Turn off reusable link'),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SendGroupLink extends StatefulWidget {
  final Chat group;
  const _SendGroupLink(this.group);

  @override
  State<_SendGroupLink> createState() => _SendGroupLinkState();
}

class _SendGroupLinkState extends State<_SendGroupLink> {
  final _selected = <Chat, GroupLinkTarget>{};
  bool _busy = false;

  Future<void> _send() async {
    if (_busy || _selected.isEmpty) return;
    final route = ModalRoute.of(context);
    final store = StoreScope.read(context);
    setState(() => _busy = true);
    try {
      final sent = await store.sendGroupLink(
        widget.group,
        _selected.values.toList(),
        stillOpen: () => mounted && route?.isCurrent == true,
      );
      if (!mounted || route?.isCurrent != true) return;
      if (sent) return Navigator.pop(context, true);
      _selected.clear();
      toast(
        context,
        store.online
            ? 'Check the group and select your chats again.'
            : _offline,
      );
    } on Exception {
      if (mounted) toast(context, 'Couldn’t send invites. Check your chats.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context), group = widget.group;
    final choices = [
      for (final c in store.visibleChats) ?store.groupLinkTarget(group, c),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Invite contacts',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            if (choices.isEmpty)
              const Text(
                'No chats available for this identity. Copy a link to share it in another chat.',
                textAlign: TextAlign.center,
              )
            else ...[
              Text(
                'Invite as ${choices.first.member.name}',
                style: context.skin.rowNote,
                textAlign: TextAlign.center,
              ),
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .48,
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: choices.length,
                  itemBuilder: (_, i) {
                    final target = choices[i], friend = target.friend;
                    return _InviteContact(
                      friend,
                      selected: _selected[friend] == target,
                      onChanged: _busy
                          ? null
                          : (checked) => setState(() {
                              if (checked) {
                                _selected[friend] = target;
                              } else {
                                _selected.remove(friend);
                              }
                            }),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              BigButton(
                _busy ? 'Sending…' : 'Send invites',
                onPressed: _busy || _selected.isEmpty ? null : _send,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
