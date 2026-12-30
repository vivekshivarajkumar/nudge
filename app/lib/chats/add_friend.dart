import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../core/identity.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'chat_screen.dart';
import 'group_page.dart';
import 'scan_friend.dart';
import 'seen_as.dart';

/// A new link every time, for one friend. Null when they changed their mind, or
/// without a server, and then it says so.
Future<Invite?> _newInvite(BuildContext context, String button) async {
  final yes = await askSeenAs(
    context,
    title: 'Invite a friend',
    note: 'This link works for one friend, for 24 hours.',
    button: button,
    createLink: true,
  );
  return yes?.invite;
}

Future<void> shareInvite(BuildContext context) async {
  final invite = await _newInvite(context, 'Share link');
  if (invite == null || !context.mounted) return;
  final box = context.findRenderObject() as RenderBox?;
  await SharePlus.instance.share(
    ShareParams(
      text: 'Add me on ${Brand.name}: ${invite.link}',
      // iPad needs to know where the share sheet should point.
      sharePositionOrigin: box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size,
    ),
  );
}

Future<void> copyInvite(BuildContext context) async {
  final invite = await _newInvite(context, 'Copy link');
  if (invite == null) return;
  await Clipboard.setData(ClipboardData(text: invite.link));
  if (context.mounted) {
    toast(context, 'Link copied. It works for one friend, for 24 hours.');
  }
}

const brokenInvite = 'That invite link is not valid. Ask for a new one.';
const _old =
    'That link is from before ${Brand.name} started fresh. Ask for a new one.';

/// Handles an invite that was tapped or pasted. Always asks before adding.
Future<void> openInvite(BuildContext context, String text) async {
  final store = StoreScope.read(context);
  final invite = Invite.parse(text);
  if (invite == null && Invite.isOld(text)) return toast(context, _old);
  if (invite == null || !store.takes(invite)) {
    return toast(context, brokenInvite);
  }
  final mine = store.server, theirs = invite.host;
  if (mine != null && theirs != null && !mine.acceptsInviteFrom(theirs)) {
    return toast(
      context,
      'That friend uses another server ($theirs). You can only add people on '
      'yours (${mine.host}).',
    );
  }
  if (invite.group && !store.isMine(invite.id)) {
    return joinGroup(context, invite);
  }
  if (store.isMine(invite.id)) {
    return toast(context, 'That is your own invite. Send it to a friend.');
  }
  // Only the web page behind a link opens the app this way.
  final fromPage = text.trim().startsWith('nudge://');
  final yes = await askSeenAs(
    context,
    title: 'Add this friend?',
    note:
        '${fromPage ? 'Only if a friend just sent you this link. ' : ''}'
        'You see their name once you are connected.',
    button: 'Add friend',
  );
  if (yes == null || !context.mounted) return;
  final chat = store.addFriend(invite, as: yes.as);
  if (chat == null) return toast(context, brokenInvite);
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => ChatScreen(chat)));
}

/// For a row. The last eight are only a checksum, so most of it is the start.
String shortId(String id) =>
    '${id.substring(0, 4)} ${id.substring(4, 8)} ${id.substring(8, 12)} '
    '${id.substring(12, 16)}…${id.substring(id.length - 4)}';

/// Shows your code, or scans theirs and adds them.
Future<void> scanFriend(BuildContext context, {bool scanning = false}) async {
  final code = await Navigator.of(context).push<String>(
    MaterialPageRoute(builder: (_) => ScanFriend(scanning: scanning)),
  );
  if (code != null && context.mounted) await openInvite(context, code);
}

/// Leave the Add a friend sheet before scanning or choosing an identity.
const _scan = Object();
const _share = Object();

/// The invite row under the chats: share your link, paste someone else's, or go back to a
/// friend whose chat you deleted.
Future<void> showAddFriend(BuildContext context) async {
  final got = await showModalBottomSheet<Object>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const _AddFriendSheet(),
  );
  if (!context.mounted) return;
  if (got == _share) return shareInvite(context);
  if (got == _scan) await scanFriend(context, scanning: true);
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
        // Not a group that was left and is only still saying goodbye.
        if (!c.listed && (c.group == null || c.group!.isIn)) c,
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
              'Send your link. It works for one friend for 24 hours, so make a new one for each.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.skin.muted, fontSize: 15),
            ),
            const SizedBox(height: 18),
            BigButton(
              'Share my invite link',
              onPressed: () => Navigator.pop(context, _share),
            ),
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: () => Navigator.pop(context, _scan),
              icon: const Icon(Icons.qr_code_scanner_rounded, size: 21),
              label: const Text('Next to each other? Scan a code'),
            ),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: context.skin.page,
                borderRadius: context.skin.round(27),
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
                  leading: ChatPicture(c, size: 46),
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
