/// A YouTube or Instagram link found in a message.
class VideoLink {
  final String id;
  final bool youtube;

  /// Shorts and Reels are upright.
  final bool upright;
  const VideoLink(this.id, {required this.youtube, required this.upright});

  static final _url = RegExp(r'https?://[^\s<>"]+', caseSensitive: false);
  static final _safeId = RegExp(r'^[A-Za-z0-9_-]{5,40}$');

  static VideoLink? find(String text) {
    for (final m in _url.allMatches(text)) {
      final uri = Uri.tryParse(m[0]!);
      final link = uri == null ? null : _read(uri);
      if (link != null) return link;
    }
    return null;
  }

  static VideoLink? _read(Uri u) {
    final host = u.host.toLowerCase().replaceFirst(
      RegExp(r'^(www|m|music)\.'),
      '',
    );
    final path = u.pathSegments.where((s) => s.isNotEmpty).toList();
    String? id;
    var upright = false;
    if (host == 'youtu.be' && path.isNotEmpty) {
      id = path.first;
    } else if (host == 'youtube.com' && path.isNotEmpty) {
      if (path.first == 'watch') {
        id = u.queryParameters['v'];
      } else if (path.length > 1 &&
          const ['shorts', 'live', 'embed'].contains(path.first)) {
        id = path[1];
        upright = path.first == 'shorts';
      }
    } else if (host == 'instagram.com') {
      // Also /someone/reel/ID.
      final at = path.indexWhere(const {'reel', 'reels', 'p', 'tv'}.contains);
      if (at >= 0 && at < 2 && at + 1 < path.length && path.first != 'share') {
        id = path[at + 1];
        upright = path[at] != 'p';
      }
    }
    // The id goes into a web page, so nothing unexpected may get through.
    if (id == null || !_safeId.hasMatch(id)) return null;
    return VideoLink(id, youtube: host != 'instagram.com', upright: upright);
  }

  String get title => !youtube
      ? (upright ? 'Instagram Reel' : 'Instagram post')
      : (upright ? 'YouTube Short' : 'YouTube video');

  Uri get embed => youtube
      ? Uri.https('www.youtube-nocookie.com', '/embed/$id', {
          'playsinline': '1',
          'autoplay': '1',
          'rel': '0',
        })
      : Uri.https('www.instagram.com', '/${upright ? 'reel' : 'p'}/$id/embed/');

  Uri get page => youtube
      ? Uri.https(
          'www.youtube.com',
          upright ? '/shorts/$id' : '/watch',
          upright ? null : {'v': id},
        )
      : Uri.https('www.instagram.com', '/${upright ? 'reel' : 'p'}/$id/');
}
