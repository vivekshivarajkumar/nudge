import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/models.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../links/browser_page.dart';
import '../widgets/common.dart';
import 'added.dart';

// Indices match the renderer in tool/gifs.swift.
const reactions = [
  ('LOL', 'laugh funny haha lmao'),
  ('Ayyo!', 'ayyo aiyo shock tamil telugu అయ్యో ஐயோ'),
  ('Love you', 'love romance ily kiss'),
  ('Bruh', 'seriously bro'),
  ('Yay!', 'celebrate party happy'),
  ('Good night', 'sleep gn bye'),
  ('Mass da!', 'tamil awesome super மாஸ்'),
  ('Keka!', 'telugu super wow కేక'),
  ('Hug?', 'love cuddle'),
  ('Nope', 'no nah nahi'),
  ('Happy bday', 'birthday party celebrate hbd'),
  ('Miss you', 'sad love'),
  ('Seri da', 'ok okay tamil சரி'),
  ('Em ra?', 'what telugu ఏం రా'),
  ('Uff!', 'hindi love cute'),
  ('Chai?', 'tea hindi coffee'),
  ('Wow!', 'amazing nice'),
  ('Sorry', 'oops sad apology'),
  ('Haan ji', 'yes hindi haanji'),
  ('Poda!', 'tamil go away போடா'),
  ('Bye!', 'see you later'),
  ('OMG', 'shock what'),
  ('Cutie', 'cute kawaii love'),
  ('Thanks', 'thank you ty'),
];

Iterable<int> searchGifs(String query) {
  final words = query.toLowerCase().trim().split(RegExp(r'\s+'));
  return Iterable<int>.generate(reactions.length, (i) => i).where((i) {
    final (title, tags) = reactions[i];
    return words.every('${title.toLowerCase()} $tags'.contains);
  });
}

class GifSelection {
  final String? body, link;
  const GifSelection.file(String this.body) : link = null;
  const GifSelection.web(String this.link) : body = null;
}

class GifPicker extends StatefulWidget {
  const GifPicker({super.key});
  @override
  State<GifPicker> createState() => _GifPickerState();
}

class _GifPickerState extends State<GifPicker> {
  String query = '';
  bool saving = false;

  Future<void> send(int index) async {
    if (saving) return;
    final files = StoreScope.read(context).files;
    if (files == null) {
      toast(context, 'File sharing is unavailable in this chat');
      return;
    }
    setState(() => saving = true);
    try {
      final data = await rootBundle.load('assets/gifs/$index.gif');
      final id = newId();
      final count = await files.save(id, Uint8List.sublistView(data));
      if (mounted) {
        Navigator.pop(
          context,
          GifSelection.file(AddedRef(id, count).toString()),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => saving = false);
      toast(context, 'Could not prepare this GIF. Try again.');
    }
  }

  Future<void> online() async {
    final link = await Navigator.push<Uri>(
      context,
      MaterialPageRoute(
        builder: (_) => BrowserPage(Uri.https('giphy.com', '/'), pickGif: true),
      ),
    );
    if (mounted && link != null) {
      Navigator.pop(context, GifSelection.web(link.toString()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final hits = searchGifs(query).toList();
    return Scaffold(
      backgroundColor: skin.page,
      appBar: AppBar(
        title: const Text('GIFs'),
        backgroundColor: skin.card,
        foregroundColor: skin.ink,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                style: TextStyle(color: skin.ink),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: skin.card,
                  prefixIcon: Icon(Icons.search, color: skin.muted),
                  hintText: 'Search offline GIFs',
                  hintStyle: TextStyle(color: skin.muted),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                ),
                onChanged: (v) => setState(() => query = v),
              ),
            ),
            if (saving) const LinearProgressIndicator(),
            Expanded(
              child: hits.isEmpty
                  ? Center(
                      child: Text(
                        'No matches on this phone',
                        style: TextStyle(color: skin.muted),
                      ),
                    )
                  : GridView.builder(
                      key: ValueKey(query),
                      keyboardDismissBehavior:
                          ScrollViewKeyboardDismissBehavior.onDrag,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      gridDelegate:
                          const SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 210,
                            childAspectRatio: 256 / 208,
                            mainAxisSpacing: 8,
                            crossAxisSpacing: 8,
                          ),
                      itemCount: hits.length,
                      itemBuilder: (_, j) {
                        final i = hits[j];
                        return Semantics(
                          button: true,
                          label: 'Send ${reactions[i].$1}',
                          child: GestureDetector(
                            onTap: saving ? null : () => send(i),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: TickerMode(
                                enabled: !MediaQuery.disableAnimationsOf(
                                  context,
                                ),
                                child: Image.asset(
                                  'assets/gifs/$i.gif',
                                  excludeFromSemantics: true,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            ListTile(
              tileColor: skin.card,
              leading: Icon(Icons.public, color: skin.accent),
              trailing: Icon(Icons.chevron_right, color: skin.muted),
              title: Text(
                'Browse GIPHY online',
                style: TextStyle(color: skin.ink),
              ),
              subtitle: Text(
                'GIPHY sees online searches. Share as a link.',
                style: TextStyle(color: skin.muted),
              ),
              onTap: saving ? null : online,
            ),
          ],
        ),
      ),
    );
  }
}
