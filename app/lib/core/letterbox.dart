import 'dart:io';
import 'dart:typed_data';

/// Leaves mail in somebody's mailbox. It never says who is writing, and shares
/// no connection with the ones that sign in.
class Letterbox {
  final Uri _server;
  Letterbox(Uri socket)
    : _server = socket.replace(
        scheme: socket.scheme == 'wss' ? 'https' : 'http',
      );

  /// One for each person, so that no connection ties two of them together.
  final _lines = <String, HttpClient>{};
  HttpClient _line(String peer) => _lines[peer] ??= HttpClient()
    ..userAgent = null
    ..connectionTimeout = const Duration(seconds: 10);

  /// The server's answer, or 0 when there was none.
  Future<int> post(
    String to,
    String door,
    String mid,
    Uint8List sealed, {
    bool live = false,
    required Duration patience,
  }) async {
    HttpClientRequest? request;
    try {
      return await () async {
        final r = request = await _line(to)
            .postUrl(_server.replace(path: '/send'));
        r
          ..followRedirects = false
          ..contentLength = sealed.length
          ..headers.contentType = ContentType.binary
          ..headers.set('x-nudge-to', to)
          ..headers.set('x-nudge-door', door)
          ..headers.set('x-nudge-mid', mid);
        if (live) r.headers.set('x-nudge-live', '1');
        r.add(sealed);
        final answer = await r.close();
        await answer.drain<void>();
        return answer.statusCode;
      }().timeout(patience);
    } catch (_) {
      request?.abort();
      return 0;
    }
  }

  /// The public key that waits in a mailbox. The code is 0 when there was no
  /// answer.
  Future<({int code, Uint8List? key})> offer(
    String to,
    String door, {
    required Duration patience,
  }) async {
    HttpClientRequest? request;
    try {
      return await () async {
        final r = request = await _line(to)
            .getUrl(_server.replace(path: '/offer'));
        r
          ..followRedirects = false
          ..headers.set('x-nudge-to', to)
          ..headers.set('x-nudge-door', door);
        final answer = await r.close();
        final got = BytesBuilder();
        await for (final part in answer) {
          got.add(part);
          if (got.length > 4096) throw const HttpException('Not a key');
        }
        return (
          code: answer.statusCode,
          key: answer.statusCode == 200 ? got.takeBytes() : null,
        );
      }().timeout(patience);
    } catch (_) {
      request?.abort();
      return (code: 0, key: null);
    }
  }

  void close() {
    for (final line in _lines.values) {
      line.close(force: true);
    }
    _lines.clear();
  }
}
