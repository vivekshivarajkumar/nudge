import 'package:flutter/material.dart';

import '../core/ageing.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';

/// Asks how long messages stay in [chat].
Future<void> askLifetime(BuildContext context, Chat chat) async {
  final store = StoreScope.read(context);
  final hours = await showModalBottomSheet<int>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) {
      final skin = sheet.skin;
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Disappearing messages', style: skin.rowTitle),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 6, 24, 8),
                child: Text(
                  'For new messages, on '
                  '${chat.group == null ? 'both phones' : 'all phones'}. '
                  'Screenshots and copies stay.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: skin.muted, fontSize: 14.5),
                ),
              ),
              for (final hours in lifetimes)
                ListTile(
                  title: Text(lifetimeName(hours)),
                  selected: hours == chat.life,
                  trailing: hours == chat.life
                      ? Icon(Icons.check_rounded, color: skin.accent)
                      : null,
                  onTap: () => Navigator.pop(sheet, hours),
                ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      );
    },
  );
  if (hours != null) store.setLife(chat, hours);
}

/// Above the first message.
class LifetimeNote extends StatelessWidget {
  final Chat chat;
  const LifetimeNote(this.chat, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 24),
    child: Text(
      'Messages disappear ${lifetimeName(chat.life).toLowerCase()}',
      textAlign: TextAlign.center,
      style: TextStyle(color: context.skin.muted, fontSize: 14),
    ),
  );
}
