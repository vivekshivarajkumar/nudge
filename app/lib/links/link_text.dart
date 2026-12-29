import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../chats/add_friend.dart';
import '../core/identity.dart';
import '../core/files.dart';
import '../emoji/emoji_view.dart';
import 'browser_page.dart';

final _link = RegExp(r'(?:https?://|www\.)[^\s<>"]+', caseSensitive: false);

/// Cuts text into plain parts and links. Opened links always use https.
List<(String, Uri?)> splitLinks(String text) {
  final parts = <(String, Uri?)>[];
  var at = 0;
  for (final m in _link.allMatches(text)) {
    // A full stop or bracket after a link belongs to the sentence.
    final shown = m[0]!.replaceFirst(RegExp(r'''[.,!?;:'")\]}]+$'''), '');
    final full = shown.contains('://') ? shown : 'https://$shown';
    final uri = Uri.tryParse(full)?.replace(scheme: 'https');
    if (!isWebPage(uri) || !uri!.host.contains('.')) continue;
    if (m.start > at) parts.add((text.substring(at, m.start), null));
    parts.add((shown, uri));
    at = m.start + shown.length;
  }
  if (at < text.length) parts.add((text.substring(at), null));
  return parts;
}

/// Message text whose links can be tapped.
class LinkText extends StatefulWidget {
  final String text;
  final TextStyle style;
  const LinkText(this.text, {super.key, required this.style});
  @override
  State<LinkText> createState() => _LinkTextState();
}

class _LinkTextState extends State<LinkText> {
  late var _parts = splitLinks(widget.text);
  final _taps = <TapGestureRecognizer>[];

  void _forget() {
    for (final t in _taps) {
      t.dispose();
    }
    _taps.clear();
  }

  @override
  void didUpdateWidget(LinkText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text) _parts = splitLinks(widget.text);
  }

  @override
  void dispose() {
    _forget();
    super.dispose();
  }

  void _open(Uri uri) => Invite.parse('$uri') != null
      ? openInvite(context, '$uri')
      : openPage(context, uri);

  @override
  Widget build(BuildContext context) {
    _forget();
    final body = Text.rich(
      TextSpan(
        children: [
          for (final (text, uri) in _parts)
            if (uri == null)
              ...emojiSpans(text, 25)
            else
              TextSpan(
                text: text,
                style: TextStyle(
                  decoration: TextDecoration.underline,
                  decorationColor: widget.style.color,
                ),
                recognizer: _tap(uri),
              ),
        ],
      ),
      style: widget.style,
    );
    // Label single media links locally. The full address remains visible and
    // the site receives no request until someone opens the link.
    final uri = _parts.singleOrNull?.$2;
    if (uri == null) return body;
    final String? name;
    try {
      name = uri.pathSegments.lastOrNull;
    } on FormatException {
      return body;
    }
    if (name == null) return body;
    final icon = switch (name.split('.').last.toLowerCase()) {
      'png' ||
      'jpg' ||
      'jpeg' ||
      'gif' ||
      'webp' ||
      'bmp' => Icons.photo_outlined,
      'mp4' || 'webm' || 'mov' || 'm4v' => Icons.movie_outlined,
      _ => null,
    };
    if (icon == null || !name.contains('.')) return body;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: widget.style.color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                DocumentRef.clean(name),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: widget.style.copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
        body,
      ],
    );
  }

  TapGestureRecognizer _tap(Uri uri) {
    final t = TapGestureRecognizer()..onTap = () => _open(uri);
    _taps.add(t);
    return t;
  }
}
