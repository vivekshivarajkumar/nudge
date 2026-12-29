import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/models.dart';
import '../core/phone.dart';
import '../core/store.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import 'attachment_video.dart';

const _viewLabels = ['Regular', 'View once', 'View twice', '3 views'];

String fileSize(int n) =>
    n < 1000 ? '$n B' : '${(n / 1000).toStringAsFixed(1)} KB';

/// A local, decoded still. The restricted viewer never puts media in Flutter's
/// shared image cache. Bound the decode even for a very small compressed file.
class _Preview {
  final ui.Image? image;
  final int width, height;
  final int? duration;
  const _Preview(this.image, this.width, this.height, [this.duration]);
  bool get video => duration != null;
  String get dimensions => '$width × $height';

  static Future<_Preview?> read(
    Uint8List bytes,
    int edge, {
    bool imageOnly = false,
  }) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    try {
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final w = descriptor.width, h = descriptor.height;
      if (w <= 0 || h <= 0 || w * h > 32000000 || max(w, h) > 16384) {
        return null;
      }
      final factor = min(1.0, edge / max(w, h));
      codec = await descriptor.instantiateCodec(
        targetWidth: max(1, (w * factor).round()),
        targetHeight: max(1, (h * factor).round()),
      );
      final frame = await codec.getNextFrame();
      return _Preview(frame.image, w, h);
    } catch (_) {
      // The video player accepts memory only, never a URI from the file.
    } finally {
      codec?.dispose();
      descriptor?.dispose();
      buffer.dispose();
    }
    if (imageOnly) return null;
    if (await Phone.videoInfo(bytes) case [
      final int w,
      final int h,
      final int ms,
      final poster,
    ]) {
      final still = poster is Uint8List
          ? await read(poster, edge, imageOnly: true)
          : null;
      return _Preview(still?.image, w, h, ms);
    }
    return null;
  }
}

Future<Uint8List?> _read(Store store, Message m) async {
  final doc = m.document!;
  final bytes = await store.files?.read(m.id, doc.parts);
  return bytes != null && doc.matches(bytes) ? bytes : null;
}

class AttachmentTile extends StatefulWidget {
  final Chat chat;
  final Message message;
  const AttachmentTile(this.chat, this.message, {super.key});
  @override
  State<AttachmentTile> createState() => _AttachmentTileState();
}

class _AttachmentTileState extends State<AttachmentTile> {
  _Preview? _poster;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(AttachmentTile old) {
    super.didUpdateWidget(old);
    if (old.message != widget.message) {
      _poster?.image?.dispose();
      _poster = null;
      _load();
    }
  }

  Future<void> _load() async {
    final m = widget.message;
    if (m.document?.views != 0) return;
    final bytes = await _read(StoreScope.read(context), m);
    if (!mounted || m != widget.message || bytes == null) return;
    final preview = await _Preview.read(bytes, 480);
    if (!mounted || m != widget.message) {
      preview?.image?.dispose();
      return;
    }
    setState(() => _poster = preview);
  }

  @override
  void dispose() {
    _poster?.image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final m = widget.message, doc = m.document!;
    final color = m.mine ? skin.onStrong : skin.ink;
    final limited = doc.views > 0;
    final label = !limited
        ? doc.name
        : m.exhausted
        ? 'Opened'
        : m.opened > 0
        ? '${doc.views - m.opened} ${doc.views - m.opened == 1 ? 'view' : 'views'} left'
        : _viewLabels[doc.views];
    final poster = _poster;
    final enabled = !limited || !m.mine && !m.exhausted;
    return InkWell(
      onTap: !enabled
          ? null
          : () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => AttachmentViewer(
                  widget.chat,
                  message: m,
                  autoplay: poster?.video == true,
                ),
              ),
            ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (poster != null && !limited)
            ClipRRect(
              borderRadius: skin.round(12),
              child: SizedBox(
                width: 240,
                height: 145,
                child: _Poster(poster, fit: BoxFit.cover),
              ),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  limited
                      ? (m.exhausted
                            ? Icons.done_rounded
                            : Icons.visibility_outlined)
                      : poster?.video == true
                      ? Icons.movie_outlined
                      : poster != null
                      ? Icons.photo_outlined
                      : Icons.insert_drive_file_outlined,
                  size: 20,
                  color: color,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: skin.rowTitle.copyWith(
                          fontSize: 14,
                          color: color,
                        ),
                      ),
                      Text(
                        limited
                            ? 'Media'
                            : [
                                fileSize(doc.size),
                                if (poster?.duration case final duration?)
                                  videoTime(duration),
                              ].join(' · '),
                        style: skin.rowNote.copyWith(
                          fontSize: 12,
                          color: color.withValues(alpha: .85),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Poster extends StatelessWidget {
  final _Preview preview;
  final BoxFit fit;
  const _Poster(this.preview, {this.fit = BoxFit.contain});
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      if (preview.image != null) RawImage(image: preview.image, fit: fit),
      if (preview.video)
        Center(
          child: Semantics(
            label: 'Play video',
            button: true,
            child: const CircleAvatar(
              radius: 25,
              backgroundColor: Colors.black54,
              child: Icon(
                Icons.play_arrow_rounded,
                size: 36,
                color: Colors.white,
              ),
            ),
          ),
        ),
    ],
  );
}

/// Picked bytes are local until Send. Received data stays concealed until
/// all parts verify, the image decodes and any view reservation is durable.
class AttachmentViewer extends StatefulWidget {
  final Chat chat;
  final Message? message;
  final Uint8List? picked;
  final String? name;
  final bool autoplay;
  const AttachmentViewer(
    this.chat, {
    super.key,
    this.message,
    this.picked,
    this.name,
    this.autoplay = false,
  });

  @override
  State<AttachmentViewer> createState() => _AttachmentViewerState();
}

class _AttachmentViewerState extends State<AttachmentViewer>
    with WidgetsBindingObserver {
  late final Store _store = StoreScope.read(context);
  late final Message? _message = widget.message;
  late final bool _limited = (_message?.document?.views ?? 0) > 0;
  late final String _name = widget.name ?? _message!.document!.name;
  Uint8List? _bytes;
  _Preview? _preview;
  int _views = 0;
  bool _failed = false, _closed = false, _protected = false;
  bool get _valid =>
      mounted &&
      !_closed &&
      (_message == null
          ? _store.chatById(widget.chat.id) == widget.chat && widget.chat.open
          : _store.attachmentAvailable(widget.chat, _message));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _store.addListener(_check);
    _load();
  }

  void _check() {
    if (!_valid && mounted && !_closed) _close();
  }

  void _close() {
    if (_closed) return;
    setState(() => _closed = true);
    final route = ModalRoute.of(context);
    if (route != null && route.isActive) {
      Navigator.of(context).popUntil((r) => r == route || r.isFirst);
      if (route.isCurrent) Navigator.of(context).pop();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_limited && state != AppLifecycleState.resumed) _close();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _store.removeListener(_check);
    _preview?.image?.dispose();
    if (_protected) Phone.protectMedia(false);
    super.dispose();
  }

  Future<void> _load() async {
    _Preview? preview;
    try {
      final m = _message;
      if (!_valid || _limited && (m!.mine || m.exhausted)) return;
      final bytes = widget.picked ?? await _read(_store, m!);
      if (!_valid || bytes == null) return;
      preview = await _Preview.read(bytes, 2048);
      if (!_valid) return;
      if (_limited) {
        if (preview == null || !await Phone.protectMedia(true)) return;
        if (!mounted) {
          Phone.protectMedia(false);
          return;
        }
        _protected = true;
        if (!_valid ||
            ModalRoute.of(context)?.isCurrent != true ||
            !await _store.openMedia(widget.chat, m!, bytes) ||
            !_valid) {
          return;
        }
      }
      setState(() {
        _preview = preview;
        if (!_limited || preview?.video == true) _bytes = bytes;
      });
      if (!_limited && widget.autoplay && preview?.video == true) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_valid && ModalRoute.of(context)?.isCurrent == true) _play();
        });
      }
    } finally {
      if (preview != _preview) preview?.image?.dispose();
      if (mounted && !_closed && _preview == null && _bytes == null) {
        setState(() => _failed = true);
      }
    }
  }

  Future<void> _play() async {
    final p = _preview!;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            AttachmentVideo(_bytes!, p.width / p.height, p.duration!),
      ),
    );
  }

  Future<void> _save() async {
    final saved = await Phone.saveDocument(_name, _bytes!);
    if (mounted && saved != null) {
      toast(context, saved ? 'File saved' : 'Could not save file');
    }
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final p = _preview, data = _bytes;
    final sending = _message == null;
    if (!_closed && _limited && p != null && p.video) {
      return AttachmentVideo(
        data!,
        p.width / p.height,
        p.duration!,
        onFinished: _close,
      );
    }
    final picture = p == null
        ? null
        : p.video
        ? GestureDetector(onTap: _play, child: _Poster(p))
        : InteractiveViewer(maxScale: 5, child: _Poster(p));
    return Scaffold(
      backgroundColor: skin.page,
      appBar: AppBar(
        backgroundColor: skin.page,
        foregroundColor: skin.ink,
        title: Text(
          _limited
              ? 'Media'
              : sending
              ? 'Send to ${widget.chat.title}'
              : 'Attachment',
          style: skin.rowTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: _closed
            ? const SizedBox()
            : _failed
            ? Center(
                child: Text(
                  'File incomplete or unavailable',
                  style: skin.rowNote,
                ),
              )
            : _limited && picture != null
            ? picture
            : data == null
            ? const Center(child: CircularProgressIndicator())
            : Column(
                children: [
                  Expanded(
                    child:
                        picture ??
                        Center(
                          child: Icon(
                            Icons.insert_drive_file_outlined,
                            color: skin.accent,
                            size: 70,
                          ),
                        ),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.sizeOf(context).height * .55,
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _name,
                            style: skin.rowTitle,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 5),
                          Text(
                            [
                              fileSize(data.length),
                              if (p != null) p.dimensions,
                              if (p?.duration case final ms?) videoTime(ms),
                            ].join(' · '),
                            style: skin.rowNote,
                          ),
                          if (sending && p != null) ...[
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 7,
                              runSpacing: 4,
                              alignment: WrapAlignment.center,
                              children: [
                                for (final (i, label) in _viewLabels.indexed)
                                  ChoiceChip(
                                    label: Text(label),
                                    showCheckmark: false,
                                    selected: _views == i,
                                    onSelected: (_) =>
                                        setState(() => _views = i),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 10),
                          Text(
                            _views == 0
                                ? 'Saved copies can outlast the chat.'
                                : 'Each person can open this ${p?.video == true ? 'video' : 'photo'} ${['', 'once', 'twice', 'three times'][_views]} in updated Nudge. Another camera can still record the screen.',
                            textAlign: TextAlign.center,
                            style: skin.rowNote,
                          ),
                          const SizedBox(height: 14),
                          BigButton(
                            sending ? 'Send' : 'Save file',
                            onPressed: sending
                                ? () => Navigator.pop(context, _views)
                                : _save,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
