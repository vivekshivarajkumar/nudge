package com.fastapps.nudge

import android.annotation.SuppressLint
import android.content.Context
import androidx.core.content.ContextCompat
import androidx.webkit.ProxyConfig
import androidx.webkit.ProxyController
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugins.webviewflutter.WebViewFlutterAndroidExternalApi

/** Which way web pages take. See PageRoad in road.dart. */
object WebRoad {
    /** Calls to other computers that go past every proxy, and tell the address. */
    private const val QUIET = """
        for (const name of ['RTCPeerConnection', 'webkitRTCPeerConnection', 'RTCDataChannel',
            'RTCIceCandidate', 'RTCSessionDescription', 'WebTransport'])
            try { Object.defineProperty(window, name, { value: undefined }) } catch (e) {}
    """

    @SuppressLint("RequiresFeature") // it is asked for
    fun lay(app: Context, port: Int?, result: MethodChannel.Result) {
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.PROXY_OVERRIDE) ||
            !WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)
        ) return result.success(false)
        val soon = ContextCompat.getMainExecutor(app)
        val control = ProxyController.getInstance()
        if (port == null) return control.clearProxyOverride(soon) { result.success(true) }
        // Without a rule for going around it, and also for this phone itself.
        val way = ProxyConfig.Builder().addProxyRule("http://127.0.0.1:$port").removeImplicitRules().build()
        control.setProxyOverride(way, soon) { result.success(true) }
    }

    @Suppress("DEPRECATION")
    @SuppressLint("RequiresFeature")
    fun quiet(engine: FlutterEngine, view: Long): Boolean {
        if (!WebViewFeature.isFeatureSupported(WebViewFeature.DOCUMENT_START_SCRIPT)) return false
        val web = WebViewFlutterAndroidExternalApi.getWebView(engine, view) ?: return false
        WebViewCompat.addDocumentStartJavaScript(web, QUIET, setOf("*"))
        return true
    }
}
