/// Only share a public detail link. Drop tracking parameters and fragments.
Uri? gifLink(Uri page) {
  if (page.scheme != 'https' ||
      !{'giphy.com', 'www.giphy.com'}.contains(page.host) ||
      page.userInfo.isNotEmpty ||
      page.port != 443) {
    return null;
  }
  final parts = page.pathSegments;
  if (parts.length != 2 ||
      parts.first != 'gifs' ||
      !RegExp(r'^(?:[a-zA-Z0-9]+-)*[a-zA-Z0-9]{5,64}$').hasMatch(parts.last)) {
    return null;
  }
  return Uri.https('giphy.com', page.path);
}

/// Convert only an entire link. Never drop text surrounding a pasted URL.
class GiphyLink {
  final Uri page, media;
  GiphyLink._(this.page, String id)
    : media = Uri.https('media.giphy.com', '/media/$id/200.gif');

  static GiphyLink? find(String text) {
    final raw = text.trim();
    if (!raw.startsWith('https://') || raw.contains(RegExp(r'\s'))) return null;
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.userInfo.isNotEmpty || uri.port != 443) return null;
    final page = gifLink(uri);
    if (page != null) {
      return GiphyLink._(page, page.pathSegments.last.split('-').last);
    }
    if (!RegExp(r'^media[0-9]?\.giphy\.com$').hasMatch(uri.host)) return null;
    final match = RegExp(
      r'^/media/(?:v1\.[a-zA-Z0-9=_-]+/)?([a-zA-Z0-9]{5,64})/(?:giphy|200)\.gif$',
    ).firstMatch(uri.path);
    if (match == null) return null;
    final id = match[1]!;
    return GiphyLink._(Uri.https('giphy.com', '/gifs/$id'), id);
  }
}
