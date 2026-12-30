import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/files.dart';
import '../core/models.dart';
import '../core/phone.dart';
import '../core/store.dart';
import '../core/theme.dart';
import 'attachments.dart';

typedef _Item = ({int id, bool video, int size});
typedef OutgoingAttachment = ({String name, Uint8List bytes, MediaLimit limit});

Future<OutgoingAttachment?> chooseAttachment(BuildContext context, Chat chat) =>
    showModalBottomSheet<OutgoingAttachment>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      clipBehavior: Clip.antiAlias,
      backgroundColor: context.skin.page,
      builder: (_) => _Gallery(chat),
    );

class _Gallery extends StatefulWidget {
  final Chat chat;
  const _Gallery(this.chat);
  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> with WidgetsBindingObserver {
  final _items = <_Item>[];
  ScrollController? _scroller;
  String? _access, _error;
  bool _cameraDenied = false;
  bool _loading = false, _busy = false, _more = false, _asking = false;
  int _epoch = 0, _offset = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh('open');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_asking) _refresh('check');
  }

  Future<void> _refresh(String mode) async {
    final epoch = ++_epoch;
    setState(() {
      _asking = true;
      _loading = _more = false;
      _items.clear();
      _offset = 0;
      _access = null;
      if (mode != 'check') {
        _error = null;
        _cameraDenied = false;
      }
    });
    final access = await Phone.galleryAccess(mode);
    if (!mounted || epoch != _epoch) return;
    setState(() {
      _asking = false;
      _access = access;
      _more = access != 'denied';
    });
    if (_more) await _next();
  }

  Future<void> _next() async {
    if (_loading || !_more) return;
    final epoch = _epoch;
    setState(() => _loading = true);
    final page = await Phone.galleryPage(_offset);
    if (!mounted || epoch != _epoch) return;
    setState(() {
      _loading = false;
      _more = page?.length == 48;
      if (page == null) {
        _error = 'Couldn’t load photos. Try Files instead.';
        return;
      }
      _offset += page.length;
      for (final row in page) {
        if (row case [final int id, final bool video, final int size]) {
          _items.add((id: id, video: video, size: size));
        }
      }
    });
  }

  Future<void> _pick(Future<Object?> Function() pick) async {
    if (_busy || _asking) return;
    setState(() {
      _busy = true;
      _error = null;
      _cameraDenied = false;
    });
    try {
      final file = await pick();
      if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
      if (file case [final String raw, final Uint8List bytes]) {
        final name = DocumentRef.clean(raw);
        final limit = await Navigator.push<MediaLimit>(
          context,
          MaterialPageRoute(
            builder: (_) =>
                AttachmentViewer(widget.chat, picked: bytes, name: name),
          ),
        );
        if (mounted &&
            limit != null &&
            ModalRoute.of(context)?.isCurrent == true) {
          Navigator.pop(context, (name: name, bytes: bytes, limit: limit));
        }
      } else if (file != null) {
        if (_scroller?.hasClients == true) _scroller!.jumpTo(0);
        _cameraDenied = file == 'denied';
        _error = switch (file) {
          'denied' => 'Allow camera access in Settings to take a photo.',
          'camera' => 'Camera unavailable.',
          'unavailable' => 'This item is no longer available.',
          _ => 'Choose a non-empty file or video up to 600 KB.',
        };
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _camera() {
    final skin = context.skin;
    return Material(
      color: skin.accent.withValues(alpha: .12),
      borderRadius: skin.round(14),
      child: InkWell(
        borderRadius: skin.round(14),
        onTap: () => _pick(StoreScope.read(context).takeChatPhoto),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.camera_alt_rounded, color: skin.accent, size: 32),
                const SizedBox(height: 5),
                Text(
                  'Camera',
                  style: skin.rowTitle.copyWith(
                    color: skin.accent,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final denied = _access == 'denied';
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .62,
      minChildSize: .36,
      maxChildSize: .96,
      builder: (context, controller) {
        _scroller = controller;
        return SafeArea(
          top: false,
          child: AbsorbPointer(
            absorbing: _busy || _asking,
            child: CustomScrollView(
              controller: controller,
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 10, 8),
                    child: Column(
                      children: [
                        Container(
                          width: 38,
                          height: 4,
                          decoration: BoxDecoration(
                            color: skin.muted.withValues(alpha: .4),
                            borderRadius: skin.round(4),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Recents',
                                style: skin.rowTitle.copyWith(fontSize: 21),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            TextButton.icon(
                              onPressed: () =>
                                  _pick(StoreScope.read(context).pickChatFile),
                              icon: const Icon(Icons.folder_outlined, size: 21),
                              label: const Text('Files'),
                            ),
                            IconButton(
                              tooltip: 'Close',
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.close),
                            ),
                          ],
                        ),
                        if (_access == 'limited')
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              icon: const Icon(
                                Icons.add_photo_alternate_outlined,
                              ),
                              label: const Text('Manage selected photos'),
                              onPressed: () => _refresh('request'),
                            ),
                          ),
                        if (_busy || _asking) const LinearProgressIndicator(),
                        if (_error case final error?)
                          Semantics(
                            liveRegion: true,
                            child: Text(error, style: skin.rowNote),
                          ),
                        if (_cameraDenied && !denied)
                          TextButton(
                            onPressed: Phone.appSettings,
                            child: const Text('Settings'),
                          ),
                      ],
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  sliver: SliverGrid.builder(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 3,
                          mainAxisSpacing: 4,
                          crossAxisSpacing: 4,
                        ),
                    itemCount: _items.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) return _camera();
                      final item = _items[index - 1];
                      if (index >= _items.length - 8 && _more && !_loading) {
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted) _next();
                        });
                      }
                      return _Thumbnail(
                        key: ValueKey((_epoch, item.id)),
                        item: item,
                        index: index,
                        onTap: () => _pick(() async {
                          if (item.video && item.size > DocumentRef.limit) {
                            return false;
                          }
                          return await Phone.galleryPick(item.id, item.video) ??
                              'unavailable';
                        }),
                      );
                    },
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        if (_loading)
                          const CircularProgressIndicator()
                        else if (denied) ...[
                          Text(
                            'Allow access to see your photos and videos here.',
                            style: skin.rowNote,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          FilledButton(
                            onPressed: () => _refresh('request'),
                            child: const Text('Allow access'),
                          ),
                          TextButton(
                            onPressed: Phone.appSettings,
                            child: const Text('Settings'),
                          ),
                        ] else if (_items.isEmpty && !_asking && _error == null)
                          Text(
                            'No photos or videos to show.',
                            style: skin.rowNote,
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Thumbnail extends StatefulWidget {
  final _Item item;
  final int index;
  final VoidCallback onTap;
  const _Thumbnail({
    super.key,
    required this.item,
    required this.index,
    required this.onTap,
  });
  @override
  State<_Thumbnail> createState() => _ThumbnailState();
}

class _ThumbnailState extends State<_Thumbnail> {
  ui.Image? _image;
  bool _failed = false;
  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final bytes = await Phone.galleryThumb(widget.item.id, widget.item.video);
    if (!mounted) return;
    ui.Image? image;
    if (bytes != null) {
      try {
        final codec = await ui.instantiateImageCodec(bytes);
        try {
          image = (await codec.getNextFrame()).image;
        } finally {
          codec.dispose();
        }
      } catch (_) {
        /* The item may have been removed. */
      }
    }
    if (!mounted) {
      image?.dispose();
      return;
    }
    setState(() {
      _image = image;
      _failed = image == null;
    });
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final video = widget.item.video;
    return Semantics(
      button: true,
      label: '${video ? "Video" : "Photo"} ${widget.index}',
      child: GestureDetector(
        onTap: widget.onTap,
        child: ClipRRect(
          borderRadius: skin.round(12),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: skin.ink.withValues(alpha: .08)),
              if (_image != null)
                RawImage(image: _image, fit: BoxFit.cover)
              else if (_failed)
                Icon(Icons.broken_image_outlined, color: skin.muted),
              if (video)
                Positioned(
                  left: 6,
                  bottom: 6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: skin.strong,
                      borderRadius: skin.round(8),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.play_arrow_rounded,
                            size: 17,
                            color: skin.onStrong,
                          ),
                          if (widget.item.size > DocumentRef.limit)
                            Text(
                              '>600 KB',
                              style: TextStyle(
                                color: skin.onStrong,
                                fontSize: 10,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
