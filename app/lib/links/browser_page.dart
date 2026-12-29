import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/road.dart';
import '../core/theme.dart';
import 'giphy.dart';
import 'site_data.dart';
import '../main.dart';
import '../widgets/common.dart';
import '../widgets/cute_icons.dart';

/// With "Hide my IP address" on, pages go through Tor too. Where an old
/// Android cannot do that, whoever opens one is asked first.
Future<bool> maySeeAddress(BuildContext context, String who) async {
  if (await PageRoad.lay()) return true;
  if (!context.mounted || !await _showAddress(context, who)) return false;
  await PageRoad.leave();
  return true;
}

Future<bool> _showAddress(BuildContext context, String who) => confirm(
  context,
  'Show your IP address?',
  '$who opens without Tor, so it will see your IP address.',
  'Open',
);

/// Opens a link without leaving Nudge.
Future<void> openPage(BuildContext context, Uri uri) async {
  if (!await maySeeAddress(context, uri.host) || !context.mounted) return;
  await Navigator.of(context).push(
    MaterialPageRoute(fullscreenDialog: true, builder: (_) => BrowserPage(uri)),
  );
}

/// Only ordinary, encrypted web pages: never app links or files on the phone.
bool isWebPage(Uri? uri) =>
    uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;

/// In the phone's own browser, which knows nothing of Tor.
Future<void> openOutside(BuildContext context, Uri uri) async {
  if (Road.hidden && !await _showAddress(context, uri.host)) return;
  var ok = false;
  try {
    ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } on Exception {
    ok = false;
  }
  if (!ok && context.mounted) toast(context, 'Could not open the link');
}

/// A small browser. The page can reach nothing in Nudge, and the address on
/// top is always the real one.
class BrowserPage extends StatefulWidget {
  final Uri uri;
  final bool pickGif;
  const BrowserPage(this.uri, {super.key, this.pickGif = false});
  @override
  State<BrowserPage> createState() => _BrowserPageState();
}

class _BrowserPageState extends State<BrowserPage> {
  late var _at = widget.uri;
  late final WebViewController _web;
  var _part = 0, _failed = false;

  @override
  void initState() {
    super.initState();
    void at(String? url) {
      final uri = Uri.tryParse(url ?? '');
      if (mounted && isWebPage(uri)) setState(() => _at = uri!);
    }

    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onHttpAuthRequest: SiteData.letIn,
          onPageStarted: (url) {
            _failed = false;
            at(url);
          },
          onUrlChange: (c) => at(c.url),
          onProgress: (p) {
            if (mounted) setState(() => _part = p);
          },
          onWebResourceError: (e) {
            if (e.isForMainFrame == true && mounted) {
              setState(() => _failed = true);
            }
          },
          // Pages like to jump to their own app or its store. Stay here.
          onNavigationRequest: (r) {
            final uri = Uri.tryParse(r.url);
            if (!r.isMainFrame || isWebPage(uri) || r.url == 'about:blank') {
              return NavigationDecision.navigate;
            }
            if (uri?.scheme == 'http') {
              _web.loadRequest(uri!.replace(scheme: 'https'));
            }
            return NavigationDecision.prevent;
          },
        ),
      );
    _load();
  }

  Future<void> _load() async {
    final safe = await SiteData.open(_web);
    if (!mounted) return;
    if (!safe) return setState(() => _failed = true);
    await _web.loadRequest(widget.uri);
  }

  @override
  void dispose() {
    SiteData.close(_web);
    super.dispose();
  }

  /// Back goes to the page before, then back to the chat.
  Future<void> _back() async {
    if (await _web.canGoBack()) return _web.goBack();
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final skin = context.skin;
    final gif = widget.pickGif && !_failed ? gifLink(_at) : null;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (did, _) {
        if (!did) _back();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: skin.bars.clear,
        child: Scaffold(
          backgroundColor: skin.page,
          bottomNavigationBar: !widget.pickGif
              ? null
              : SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: FilledButton.icon(
                      icon: const Icon(Icons.send_rounded),
                      label: Text(
                        gif == null ? 'Choose a GIF on GIPHY' : 'Send GIF',
                      ),
                      onPressed: gif == null
                          ? null
                          : () => Navigator.pop(context, gif),
                    ),
                  ),
                ),
          body: Column(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(colors: skin.backdrop),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                    child: Row(
                      children: [
                        RoundButton.onColor(
                          Cute.close,
                          tooltip: 'Close',
                          onPressed: () => Navigator.pop(context),
                        ),
                        const SizedBox(width: 12),
                        CuteIcon(
                          Road.hidden ? Cute.shield : Cute.lock,
                          size: 18,
                          color: skin.onBackdrop,
                          semanticLabel: Road.hidden ? 'Through Tor' : null,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _at.host.replaceFirst(RegExp(r'^www\.'), ''),
                            maxLines: 1,
                            // Keep the end: that is who owns the page.
                            textDirection: TextDirection.ltr,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: skin.onBackdrop,
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Reload',
                          onPressed: () {
                            setState(() => _failed = false);
                            _web.reload();
                          },
                          icon: Icon(
                            Icons.refresh_rounded,
                            color: skin.onBackdrop,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Open outside Nudge',
                          onPressed: () => openOutside(context, _at),
                          icon: Icon(
                            Icons.open_in_new_rounded,
                            color: skin.onBackdrop,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              SizedBox(
                height: 3,
                child: _part < 100 && !_failed
                    ? LinearProgressIndicator(
                        value: _part / 100,
                        color: skin.strong,
                        backgroundColor: skin.card,
                      )
                    : null,
              ),
              Expanded(
                child: SafeArea(
                  top: false,
                  child: _failed
                      ? Center(
                          child: Text(
                            Road.hidden
                                ? 'This page could not load.\n'
                                      'Some websites do not let Tor in.'
                                : 'This page could not load.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: skin.muted, fontSize: 16),
                          ),
                        )
                      : WebViewWidget(controller: _web),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
