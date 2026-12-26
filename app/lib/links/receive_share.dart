import '../faces/face.dart';

import 'package:flutter/material.dart';

import '../chats/chat_screen.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../widgets/common.dart';

/// Something was shared from another app: choose who gets it. Nothing is sent
/// until a chat is picked.
Future<void> receiveShare(BuildContext context, String shared) async {
  final text = String.fromCharCodes(shared.trim().runes.take(4000));
  if (text.isEmpty) return;
  final store = StoreScope.read(context);
  final chats = store.friends.where((c) => !c.request).toList();
  if (chats.isEmpty) return toast(context, 'Add a friend first, then share');
  final chat = await showModalBottomSheet<Chat>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheet).height * .6,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Send to',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 10),
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: sheet.skin.muted, fontSize: 14.5),
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final c in chats)
                    ListTile(
                      leading: Face(c.face, size: 48),
                      title: Text(
                        c.title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onTap: () => Navigator.pop(sheet, c),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (chat == null || !context.mounted) return;
  store.send(chat, MsgKind.text, text);
  Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => ChatScreen(chat)));
}
