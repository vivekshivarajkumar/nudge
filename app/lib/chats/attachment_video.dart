import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../core/phone.dart';
import '../core/theme.dart';

String videoTime(int ms) {
  final seconds = ms ~/ 1000;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

/// Full-window playback of a verified attachment. The native player reads from
/// memory and exposes its frames to Flutter through a texture.
class AttachmentVideo extends StatefulWidget {
  final Uint8List bytes;
  final double ratio;
  final int duration;
  final VoidCallback? onFinished, onReady;
  const AttachmentVideo(
    this.bytes,
    this.ratio,
    this.duration, {
    super.key,
    this.onFinished,
    this.onReady,
  });

  @override
  State<AttachmentVideo> createState() => _AttachmentVideoState();
}

class _AttachmentVideoState extends State<AttachmentVideo>
    with WidgetsBindingObserver {
  int? _id;
  int _at = 0;
  bool _playing = false, _ready = false, _failed = false;
  Timer? _timer;
  double? _seek;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  Future<void> _start() async {
    final id = await Phone.startVideo(
      widget.bytes,
      limited: widget.onFinished != null,
    );
    if (!mounted) {
      if (id != null) await Phone.videoControl(id, 'close');
      return;
    }
    if (id == null) {
      setState(() => _failed = true);
      return;
    }
    _id = id;
    _timer = Timer.periodic(
      const Duration(milliseconds: 300),
      (_) => _control('status'),
    );
    final active =
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;
    await _control(active ? 'status' : 'pause');
  }

  Future<void> _control(String action, [int position = 0]) async {
    final id = _id;
    if (id == null) return;
    final state = await Phone.videoControl(id, action, position);
    if (!mounted) return;
    if (state case [
      final int ms,
      final bool playing,
      final bool ready,
      final bool finished,
    ]) {
      if (finished && widget.onFinished != null) {
        _timer?.cancel();
        widget.onFinished!();
        return;
      }
      if (ready && !_ready) widget.onReady?.call();
      setState(() {
        _at = ms.clamp(0, widget.duration);
        _playing = playing;
        _ready = ready;
      });
    } else {
      _timer?.cancel();
      setState(() => _failed = true);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _control('pause');
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    if (_id case final id?) Phone.videoControl(id, 'close');
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final limited = widget.onFinished != null;
    final done = !limited && !_playing && _at >= widget.duration - 120;
    void toggle() {
      if (!_playing && limited && _at >= widget.duration) return;
      _control(_playing ? 'pause' : 'play');
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: _failed
                    ? const Text(
                        'Could not play this video',
                        style: TextStyle(color: Colors.white),
                      )
                    : !_ready
                    ? const CircularProgressIndicator()
                    : GestureDetector(
                        onTap: toggle,
                        child: AspectRatio(
                          aspectRatio: widget.ratio,
                          child: Texture(textureId: _id!),
                        ),
                      ),
              ),
            ),
            if (_ready && !_failed)
              Row(
                children: [
                  IconButton(
                    tooltip: _playing
                        ? 'Pause'
                        : done
                        ? 'Replay'
                        : 'Play',
                    onPressed: toggle,
                    icon: Icon(
                      _playing
                          ? Icons.pause_rounded
                          : done
                          ? Icons.replay
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                    ),
                  ),
                  if (limited)
                    Expanded(
                      child: LinearProgressIndicator(
                        value: _at / widget.duration,
                      ),
                    )
                  else
                    Expanded(
                      child: Slider(
                        value: _seek ?? _at.toDouble(),
                        max: widget.duration.toDouble(),
                        activeColor: context.skin.onStrong,
                        inactiveColor: Colors.white38,
                        onChanged: (v) => setState(() => _seek = v),
                        onChangeEnd: (v) {
                          setState(() {
                            _seek = null;
                            _at = v.round();
                          });
                          _control('seek', _at);
                        },
                      ),
                    ),
                  Text(
                    '${videoTime(_at)} / ${videoTime(widget.duration)}',
                    style: const TextStyle(color: Colors.white),
                  ),
                  const SizedBox(width: 16),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
