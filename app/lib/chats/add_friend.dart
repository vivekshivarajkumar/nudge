import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../core/identity.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../faces/face.dart';
import '../widgets/common.dart';
import '../widgets/nudge_orb.dart';
import 'chat_screen.dart';

Invite myInvite(Store store) =>
    Invite(store.myId, store.server?.host, store.transport?.door);

Future<void> shareInvite(BuildContext context) async {
  final box = context.findRenderObject() as RenderBox?;
  await SharePlus.instance.share(
    ShareParams(
      text:
          'Add me on ${Brand.name}: ${myInvite(StoreScope.read(context)).link}',
      // iPad needs to know where the share sheet should point.
      sharePositionOrigin: box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size,
    ),
  );
}

Future<void> copyInvite(BuildContext context) async {
  await Clipboard.setData(
    ClipboardData(text: myInvite(StoreScope.read(context)).link),
  );
  if (context.mounted) toast(context, 'Invite link copied');
}

/// Handles an invite that was tapped or pasted. Always asks before adding.
Future<void> openInvite(BuildContext context, String text) async {
  final store = StoreScope.read(context);
  final invite = Invite.parse(text);
  if (invite == null) {
    return toast(context, 'That invite link is not valid. Ask for a new one.');
  }
  final mine = store.server?.host, theirs = invite.host;
  if (mine != null && theirs != null && mine != theirs) {
    return toast(
      context,
      'That friend uses another server ($theirs). You can only add people on '
      'yours ($mine).',
    );
  }
  if (invite.id == store.myId) {
    return toast(context, 'That is your own invite. Send it to a friend.');
  }
  final yes = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const NudgeOrb(size: 116, mood: OrbMood.happy, gaze: 0),
            const SizedBox(height: 10),
            const Text(
              'Add this friend?',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'ID ${shortId(invite.id)}\nTheir name appears once you are connected.',
              textAlign: TextAlign.center,
              style: TextStyle(color: sheet.skin.muted, fontSize: 15),
            ),
            const SizedBox(height: 20),
            BigButton(
              'Add friend',
              onPressed: () => Navigator.pop(sheet, true),
            ),
            TextButton(
              onPressed: () => Navigator.pop(sheet, false),
              child: const Text('Not now'),
            ),
          ],
        ),
      ),
    ),
  );
  if (yes != true || !context.mounted) return;
  final chat = store.addFriend(invite);
  if (chat == null) return toast(context, 'This invite was already used.');
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => ChatScreen(chat)));
}

String shortId(String id) =>
    '${id.substring(0, 6)}...${id.substring(id.length - 6)}';

/// The "+" button: share your link, paste someone else's, or go back to a
/// friend whose chat you deleted.
Future<void> showAddFriend(BuildContext context) async {
  final got = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const _AddFriendSheet(),
  );
  if (!context.mounted) return;
  if (got is String) await openInvite(context, got);
  if (got is Chat && context.mounted) {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => ChatScreen(got)));
  }
}

class _AddFriendSheet extends StatefulWidget {
  const _AddFriendSheet();
  @override
  State<_AddFriendSheet> createState() => _AddFriendSheetState();
}

class _AddFriendSheetState extends State<_AddFriendSheet> {
  final _link = TextEditingController();

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Hidden ones are in here only while hidden chats are open.
    final gone = [
      for (final c in StoreScope.of(context).friends)
        if (!c.listed) c,
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Add a friend',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Send your link. When they open it, you are added.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.skin.muted, fontSize: 15),
            ),
            const SizedBox(height: 18),
            Builder(
              builder: (button) => BigButton(
                'Share my invite link',
                onPressed: () => shareInvite(button),
              ),
            ),
            const SizedBox(height: 22),
            Container(
              decoration: BoxDecoration(
                color: context.skin.page,
                borderRadius: BorderRadius.circular(27),
              ),
              child: Row(
                children: [
                  const SizedBox(width: 20),
                  Expanded(
                    child: TextField(
                      controller: _link,
                      autocorrect: false,
                      onSubmitted: (v) => Navigator.pop(context, v),
                      decoration: InputDecoration(
                        hintText: 'Paste their invite link',
                        hintStyle: TextStyle(color: context.skin.muted),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  ListenableBuilder(
                    listenable: _link,
                    builder: (_, _) => TextButton(
                      onPressed: _link.text.trim().isEmpty
                          ? null
                          : () => Navigator.pop(context, _link.text),
                      child: const Text('Add'),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
              ),
            ),
            if (gone.isNotEmpty) ...[
              const SizedBox(height: 22),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Already your friends',
                  style: TextStyle(color: context.skin.muted, fontSize: 15),
                ),
              ),
              for (final c in gone)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: ProfilePicture(c.face, c.title, size: 46),
                  title: Text(c.title, style: context.skin.rowTitle),
                  subtitle: Text(
                    'You deleted this chat',
                    style: context.skin.rowNote,
                  ),
                  onTap: () => Navigator.pop(context, c),
                ),
            ],
          ],
        ),
      ),
    );
  }
}
