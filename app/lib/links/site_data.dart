import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';

import '../core/phone.dart';
import '../core/road.dart';

/// Websites keep nothing in Nudge: no cookies, stored data or saved files.
/// Every page that shows one calls [open] before it loads and [close] when it
/// goes. The phone's own browser is not touched.
class SiteData {
  static var _pages = 0;

  /// Clears first, in case the app was stopped while a page was open. Not when
  /// another page is still there, like the video that led to this one.
  /// False when the page could tell a website the address past Tor. Then it
  /// must not load.
  static Future<bool> open(WebViewController web) async {
    if (_pages++ == 0) await _clear(web);
    if (!PageRoad.laid) return true;
    if (web.platform case final AndroidWebViewController android) {
      return Phone.quietPage(android.webViewIdentifier);
    }
    return false;
  }

  /// Gives the door into Tor its password, and no website anything.
  static void letIn(HttpAuthRequest r) =>
      switch (PageRoad.answer(r.host, r.realm)) {
        (final user, final password) => r.onProceed(
          WebViewCredential(user: user, password: password),
        ),
        null => r.onCancel(),
      };

  static Future<void> close(WebViewController web) async {
    _pages--;
    // First stop the page, so that it cannot write anything again.
    await _try(() => web.loadRequest(Uri.parse('about:blank')));
    await _clear(web);
  }

  static Future<void> _clear(WebViewController web) async {
    await _try(WebViewCookieManager().clearCookies);
    await _try(web.clearLocalStorage);
    await _try(web.clearCache);
  }

  /// One that fails must not stop the others.
  static Future<void> _try(Future<Object?> Function() job) async {
    try {
      await job();
    } catch (_) {
      debugPrint('Site data could not be cleared');
    }
  }
}
