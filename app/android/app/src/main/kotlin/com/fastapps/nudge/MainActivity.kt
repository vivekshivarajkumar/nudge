package com.fastapps.nudge

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import java.lang.ref.WeakReference

class MainActivity : FlutterActivity() {
    companion object {
        // The Flutter engine can outlive an Activity.
        private var privateViewers = 0
    }

    private var paused = true

    fun protectMedia(active: Boolean) {
        // A closing route can briefly overlap the next viewer.
        privateViewers = maxOf(0, privateViewers + if (active) 1 else -1)
        refreshProtection()
    }

    private fun refreshProtection() {
        if (privateViewers > 0 || (paused && Build.VERSION.SDK_INT < 33)) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        intent = asLink(intent)
        super.onCreate(savedInstanceState)
        refreshProtection()
        // Keep chat content out of Recents without blocking a user's screenshot.
        if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(false)
        // The engine may be older than this screen, so Dart cannot ask for it.
        WindowCompat.setDecorFitsSystemWindows(window, false)
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= 29) window.isNavigationBarContrastEnforced = false
    }

    override fun onPause() {
        paused = true
        refreshProtection()
        super.onPause()
    }

    override fun onResume() {
        paused = false
        refreshProtection()
        super.onResume()
        VoiceRecorder.screen = WeakReference(this)
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(code: Int, result: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(code, result, data)
        if (code == StickerImport.PICK) StickerImport.picked(applicationContext, data)
        if (code == ChatDocument.PICK || code == ChatDocument.SAVE) {
            ChatDocument.finish(applicationContext, code, if (result == RESULT_OK) data else null)
        }
        if (code == ChatGallery.CAPTURE) ChatGallery.captured(applicationContext, result == RESULT_OK)
        if (code == PhotoPick.PICK) PhotoPick.picked(applicationContext, data)
    }

    override fun onRequestPermissionsResult(code: Int, names: Array<out String>, results: IntArray) {
        super.onRequestPermissionsResult(code, names, results)
        ChatGallery.answered(this, code)
        if (code == VoiceRecorder.ASK) VoiceRecorder.answered(this)
    }

    override fun onNewIntent(intent: Intent) = super.onNewIntent(asLink(intent))

    /** The app keeps running behind the closed screen, so it can receive. */
    override fun provideFlutterEngine(context: Context): FlutterEngine = AppEngine.get(context)

    /** Plugins are registered once, when the shared engine is made. */
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {}

    /**
     * Text shared from another app arrives as nudge://share, like an invite.
     * Pictures and packs arrive as nudge://stickers, also a pack that was
     * opened from a file manager.
     */
    private fun asLink(from: Intent): Intent {
        val many = from.action == Intent.ACTION_SEND_MULTIPLE
        val opened = from.action == Intent.ACTION_VIEW && from.data?.scheme == "content"
        if (many || opened || from.action == Intent.ACTION_SEND && from.type?.startsWith("text/") != true) {
            StickerImport.hold(from)
            return Intent(from).setAction(Intent.ACTION_VIEW).setData(Uri.parse("nudge://stickers"))
        }
        if (from.action != Intent.ACTION_SEND) return from
        val text = from.getStringExtra(Intent.EXTRA_TEXT) ?: return from
        val link = Uri.Builder().scheme("nudge").authority("share")
            .appendQueryParameter("u", text.take(4000)).build()
        return Intent(from).setAction(Intent.ACTION_VIEW).setData(link)
    }
}
