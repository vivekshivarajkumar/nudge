import 'package:flutter/material.dart';

import '../core/theme.dart';

import 'browser_page.dart';
import 'giphy.dart';

/// A remote GIF stays offline until explicitly requested by the reader.
class GifCard extends StatefulWidget {
  final GiphyLink link;
  const GifCard(this.link, {super.key});
  @override
  State<GifCard> createState() => _GifCardState();
}

class _GifCardState extends State<GifCard> {
  bool playing = false;
  @override
  Widget build(BuildContext context) {
    final link = widget.link;
    return SizedBox(
      width: 236,
      child: Material(
        color: const Color(0xff1c2332),
        borderRadius: context.skin.round(16),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (playing)
              Image.network(
                link.media.toString(),
                height: 176,
                width: 236,
                fit: BoxFit.contain,
                semanticLabel: 'GIPHY animation',
                frameBuilder: (_, image, frame, _) => frame != null
                    ? image
                    : const SizedBox(
                        height: 176,
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.white),
                        ),
                      ),
                errorBuilder: (_, _, _) => SizedBox(
                  height: 112,
                  child: Center(
                    child: TextButton(
                      onPressed: () => openPage(context, link.page),
                      child: const Text(
                        'Open on GIPHY',
                        style: TextStyle(color: Colors.white),
                      ),
                    ),
                  ),
                ),
              )
            else
              InkWell(
                onTap: () => setState(() => playing = true),
                child: const SizedBox(
                  height: 104,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.play_circle_fill_rounded,
                        size: 36,
                        color: Color(0xff65ebce),
                      ),
                      SizedBox(width: 10),
                      Text(
                        'Play GIF',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Row(
              children: [
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'GIPHY',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1,
                    ),
                  ),
                ),
                if (playing)
                  IconButton(
                    tooltip: 'Stop GIF',
                    onPressed: () => setState(() => playing = false),
                    icon: const Icon(Icons.stop_rounded, color: Colors.white),
                  ),
                IconButton(
                  tooltip: 'Open on GIPHY',
                  onPressed: () => openPage(context, link.page),
                  icon: const Icon(
                    Icons.open_in_new_rounded,
                    size: 18,
                    color: Colors.white70,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
