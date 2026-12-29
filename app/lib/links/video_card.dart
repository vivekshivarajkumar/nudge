import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import 'package:webview_flutter_wkwebview/webview_flutter_wkwebview.dart';

import '../core/road.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/cute_icons.dart';
import 'browser_page.dart';
import 'site_data.dart';
import 'video_link.dart';

/// Stands in for a video in the chat. Nothing is loaded until it is tapped, so
/// YouTube and Instagram do not learn that you opened the chat.
class VideoCard extends StatelessWidget {
  final VideoLink link;
  const VideoCard(this.link, {super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Play ${link.title}',
    excludeSemantics: true,
    child: GestureDetector(
      onTap: () async {
        final who = link.youtube ? 'YouTube' : 'Instagram';
        if (!await maySeeAddress(context, who) || !context.mounted) return;
        await Navigator.of(context).push(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => VideoPage(link),
          ),
        );
      },
      child: Container(
        width: link.upright ? 176 : 252,
        height: link.upright ? 268 : 150,
        decoration: BoxDecoration(
          borderRadius: context.skin.round(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: link.youtube
                ? const [Color(0xFFFF4B4B), Color(0xFFB3122E)]
                : const [
                    Color(0xFFF9A03F),
                    Color(0xFFE0366F),
                    Color(0xFF7B3FD0),
                  ],
          ),
        ),
        child: Stack(
          children: [
            Center(
              child: Container(
                width: 60,
                height: 60,
                padding: const EdgeInsets.only(left: 4),
                decoration: const BoxDecoration(
                  color: Color(0x40FFFFFF),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.play_arrow_rounded,
                  size: 40,
                  color: Colors.white,
                ),
              ),
            ),
            Positioned(
              left: 14,
              bottom: 12,
              child: Text(
                link.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The whole video, in the official YouTube or Instagram player.
class VideoPage extends StatefulWidget {
  final VideoLink link;
  const VideoPage(this.link, {super.key});
  @override
  State<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<VideoPage> {
  late final WebViewController _web;
  static const home = 'https://com.fastapps.nudge/';
  var _loading = true, _failed = false;

  @override
  void initState() {
    super.initState();
    final link = widget.link;
    final params = WebViewPlatform.instance is WebKitWebViewPlatform
        ? WebKitWebViewControllerCreationParams(
            allowsInlineMediaPlayback: true,
            mediaTypesRequiringUserAction: const {},
          )
        : const PlatformWebViewControllerCreationParams();
    // YouTube refuses to play unless the page says which app it is in.
    _web = WebViewController.fromPlatformCreationParams(params)
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.black)
      ..setNavigationDelegate(
        NavigationDelegate(
          onHttpAuthRequest: SiteData.letIn,
          onPageFinished: (_) {
            if (mounted) setState(() => _loading = false);
          },
          onWebResourceError: (e) {
            if (e.isForMainFrame == true && mounted) {
              setState(() => _failed = true);
            }
          },
          // The player stays on the player. Everything else, like
          // "View more on Instagram", opens in Nudge's own browser.
          onNavigationRequest: (r) {
            if (!r.isMainFrame ||
                r.url == home ||
                r.url == 'about:blank' ||
                r.url.startsWith('${link.embed.origin}${link.embed.path}')) {
              return NavigationDecision.navigate;
            }
            final uri = Uri.tryParse(r.url);
            if (isWebPage(uri) && mounted) openPage(context, uri!);
            return NavigationDecision.prevent;
          },
        ),
      );
    if (_web.platform case final AndroidWebViewController android) {
      android.setMediaPlaybackRequiresUserGesture(false);
    }
    _load();
  }

  @override
  void dispose() {
    SiteData.close(_web);
    super.dispose();
  }

  Future<void> _load() async {
    final link = widget.link;
    final safe = await SiteData.open(_web);
    if (!mounted) return;
    if (!safe) return setState(() => _failed = true);
    if (link.youtube) {
      await _web.loadHtmlString(
        '''
<!doctype html><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="strict-origin-when-cross-origin">
<style>html,body{margin:0;height:100%;background:#000}iframe{border:0;width:100%;height:100%}</style>
<iframe src="${link.embed}" allow="autoplay; encrypted-media; fullscreen; picture-in-picture" allowfullscreen></iframe>''',
        baseUrl: home,
      );
    } else {
      await _web.loadRequest(link.embed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final link = widget.link;
    final player = Stack(
      children: [
        WebViewWidget(controller: _web),
        if (_loading && !_failed)
          const Center(child: CircularProgressIndicator(color: Colors.white)),
        if (_failed)
          Center(
            child: Text(
              Road.hidden
                  ? 'This video could not load.\n'
                        'Some websites do not let Tor in.'
                  : 'This video could not load. Check your connection.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
          ),
      ],
    );
    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
              child: Row(
                children: [
                  RoundButton.onColor(
                    Cute.close,
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => openPage(context, link.page),
                    child: Text(
                      link.youtube ? 'View on YouTube' : 'View on Instagram',
                      style: const TextStyle(color: Colors.white, fontSize: 16),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: link.youtube && !link.upright
                  ? Center(
                      child: AspectRatio(aspectRatio: 16 / 9, child: player),
                    )
                  : player,
            ),
          ],
        ),
      ),
    );
  }
}
