// Websites that were opened in Nudge leave nothing behind.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nudge/core/store.dart';
import 'package:nudge/looks/all_looks.dart';
import 'package:nudge/links/browser_page.dart';
import 'package:nudge/links/video_card.dart';
import 'package:nudge/links/video_link.dart';
// ignore: depend_on_referenced_packages
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'look_screens.dart';

final log = <String>[];
var broken = false;
const cleared = ['cookies', 'storage', 'cache'];

class _Web extends WebViewPlatform {
  @override
  PlatformWebViewController createPlatformWebViewController(
    PlatformWebViewControllerCreationParams params,
  ) => _Page(params);
  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
    PlatformNavigationDelegateCreationParams params,
  ) => _Nav(params);
  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
    PlatformWebViewWidgetCreationParams params,
  ) => _View(params);
  @override
  PlatformWebViewCookieManager createPlatformCookieManager(
    PlatformWebViewCookieManagerCreationParams params,
  ) => _Cookies(params);
}

class _Page extends PlatformWebViewController {
  _Page(super.params) : super.implementation();
  @override
  Future<void> loadRequest(LoadRequestParams params) async =>
      log.add('${params.uri}');
  @override
  Future<void> loadHtmlString(String html, {String? baseUrl}) async =>
      log.add('player');
  @override
  Future<void> clearLocalStorage() async => log.add('storage');
  @override
  Future<void> clearCache() async => log.add('cache');
  @override
  dynamic noSuchMethod(Invocation i) => Future<void>.value();
  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}
  @override
  Future<void> setBackgroundColor(Color color) async {}
  @override
  Future<void> setPlatformNavigationDelegate(
    PlatformNavigationDelegate handler,
  ) async {}
}

class _Cookies extends PlatformWebViewCookieManager {
  _Cookies(super.params) : super.implementation();
  @override
  Future<bool> clearCookies() async {
    if (broken) throw StateError('no');
    log.add('cookies');
    return true;
  }
}

class _View extends PlatformWebViewWidget {
  _View(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const SizedBox.expand();
}

class _Nav extends PlatformNavigationDelegate {
  _Nav(super.params) : super.implementation();
  @override
  Future<void> setOnNavigationRequest(NavigationRequestCallback f) async {}
  @override
  Future<void> setOnPageStarted(PageEventCallback f) async {}
  @override
  Future<void> setOnPageFinished(PageEventCallback f) async {}
  @override
  Future<void> setOnProgress(ProgressCallback f) async {}
  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback f) async {}
  @override
  Future<void> setOnUrlChange(UrlChangeCallback f) async {}
  @override
  Future<void> setOnHttpAuthRequest(HttpAuthRequestCallback f) async {}
}

void main() {
  final page = Uri.parse('https://example.com/a');
  final video = VideoLink.find('https://youtu.be/dQw4w9WgXcQ')!;

  setUp(() {
    WebViewPlatform.instance = _Web();
    log.clear();
    broken = false;
  });

  Future<NavigatorState> start(WidgetTester t) async {
    final s = await t.runAsync(() => lookStore(allLooks.first));
    await t.pumpWidget(
      StoreScope(
        store: s!,
        child: const MaterialApp(home: Scaffold(body: SizedBox())),
      ),
    );
    return t.state<NavigatorState>(find.byType(Navigator));
  }

  Future<void> show(WidgetTester t, NavigatorState n, Widget w) async {
    n.push(MaterialPageRoute<void>(builder: (_) => w));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  Future<void> leave(WidgetTester t, NavigatorState n) async {
    log.clear();
    n.pop();
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.pump(const Duration(seconds: 1));
  }

  testWidgets('a page starts clean, and leaves nothing', (t) async {
    final n = await start(t);
    await show(t, n, BrowserPage(page));
    expect(log, [...cleared, '$page']);
    await leave(t, n);
    expect(log, ['about:blank', ...cleared]);
  });

  testWidgets('so does a video, also with a page on top of it', (t) async {
    final n = await start(t);
    await show(t, n, VideoPage(video));
    expect(log, [...cleared, 'player']);
    log.clear();
    await show(t, n, BrowserPage(page));
    expect(log, ['$page'], reason: 'the video is still there');
    await leave(t, n);
    expect(log, ['about:blank', ...cleared]);
    await leave(t, n);
    expect(log, ['about:blank', ...cleared]);
  });

  testWidgets('what cannot be cleared does not stop the rest', (t) async {
    broken = true;
    final n = await start(t);
    await show(t, n, BrowserPage(page));
    expect(log, ['storage', 'cache', '$page']);
    await leave(t, n);
    expect(log, ['about:blank', 'storage', 'cache']);
  });
}
