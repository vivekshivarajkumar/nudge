import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../core/theme.dart';
import 'giphy.dart';
import '../main.dart';
import '../widgets/common.dart';
import '../widgets/cute_icons.dart';

/// Opens a link without leaving Nudge.
Future<void> openPage(BuildContext context, Uri uri) => Navigator.of(context)
    .push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => BrowserPage(uri),
      ),
    );

/// Only ordinary, encrypted web pages: never app links or files on the phone.
bool isWebPage(Uri? uri) =>
    uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;

Future<void> openOutside(BuildContext context, Uri uri) async {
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
      )
      ..loadRequest(widget.uri);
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
        value: SystemUiOverlayStyle.light.clear,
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
                        gif == null
                            ? 'Open a GIF to share its link'
                            : 'Send GIF link',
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
                        const CuteIcon(
                          Cute.lock,
                          size: 18,
                          color: Colors.white,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _at.host.replaceFirst(RegExp(r'^www\.'), ''),
                            maxLines: 1,
                            // Keep the end: that is who owns the page.
                            textDirection: TextDirection.ltr,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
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
                          icon: const Icon(
                            Icons.refresh_rounded,
                            color: Colors.white,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Open outside Nudge',
                          onPressed: () => openOutside(context, _at),
                          icon: const Icon(
                            Icons.open_in_new_rounded,
                            color: Colors.white,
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
                            'This page could not load.',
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
