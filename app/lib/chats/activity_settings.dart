import 'package:flutter/material.dart';

import '../core/ageing.dart';
import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';

class ActivitySettings extends StatelessWidget {
  final Chat? chat;
  const ActivitySettings({super.key, this.chat});

  static void show(BuildContext context, [Chat? chat]) {
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => ActivitySettings(chat: chat)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = StoreScope.of(context), skin = context.skin;
    final p = store.profile, c = chat;
    String label(Activity f, Preference option) => switch (option) {
      Preference.inherit =>
        'Inherit (${p.activity.contains(f) ? "on" : "off"})',
      Preference.enabled => 'Enabled',
      Preference.disabled => 'Disabled',
    };

    return Scaffold(
      backgroundColor: skin.page,
      appBar: AppBar(
        backgroundColor: skin.page,
        foregroundColor: skin.ink,
        title: Text(c == null ? 'Privacy defaults' : 'Chat privacy'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              c == null
                  ? 'Choose what you share in chats and groups. You can change each setting for individual conversations.'
                  : 'Choose what you share in ${c.title}. Inherit follows your current privacy defaults.',
              style: skin.rowNote,
            ),
            const SizedBox(height: 16),
            for (final f in Activity.values)
              if (c == null)
                SwitchListTile(
                  title: Text(f.label, style: skin.rowTitle),
                  value: p.activity.contains(f),
                  onChanged: (v) =>
                      store.saveProfile((p) => p.setDefault(f, v)),
                )
              else
                ListTile(
                  title: Text(f.label, style: skin.rowTitle),
                  subtitle: Text(label(f, c.choice(f)), style: skin.rowNote),
                  trailing: const Icon(Icons.expand_more),
                  onTap: () async {
                    final choice = await showModalBottomSheet<Preference>(
                      context: context,
                      showDragHandle: true,
                      builder: (sheet) => SafeArea(
                        child: SingleChildScrollView(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(f.label, style: skin.rowTitle),
                              for (final option in Preference.values)
                                ListTile(
                                  title: Text(label(f, option)),
                                  trailing: c.choice(f) == option
                                      ? const Icon(Icons.check)
                                      : null,
                                  onTap: () => Navigator.pop(sheet, option),
                                ),
                            ],
                          ),
                        ),
                      ),
                    );
                    if (choice != null) store.setPreference(c, f, choice);
                  },
                ),
            if (c == null) ...[
              const Divider(),
              ListTile(
                title: Text('Disappearing messages', style: skin.rowTitle),
                subtitle: Text(
                  'New chats you start and groups you create\n${lifetimeName(p.defaultHours)}',
                  style: skin.rowNote,
                ),
                trailing: const Icon(Icons.expand_more),
                onTap: () async {
                  final hours = await showModalBottomSheet<int>(
                    context: context,
                    showDragHandle: true,
                    builder: (sheet) => SafeArea(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final h in lifetimes)
                            ListTile(
                              title: Text(lifetimeName(h)),
                              trailing: h == p.defaultHours
                                  ? const Icon(Icons.check)
                                  : null,
                              onTap: () => Navigator.pop(sheet, h),
                            ),
                        ],
                      ),
                    ),
                  );
                  if (hours != null) {
                    store.saveProfile((p) => p.defaultHours = hours);
                  }
                },
              ),
            ],
            const SizedBox(height: 16),
            Text(
              'Online status, last seen and typing are visible when both sides share them. Receipts tell the sender when you receive or read a message. A read receipt also confirms delivery.',
              style: skin.rowNote,
            ),
            const SizedBox(height: 12),
            Text(
              'Key renewal and internal acknowledgements always stay on.',
              style: skin.rowNote,
            ),
          ],
        ),
      ),
    );
  }
}
