package com.fastapps.nudge

import android.annotation.SuppressLint
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build
import android.os.PersistableBundle
import android.os.PowerManager
import android.os.SystemClock
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import androidx.core.content.FileProvider
import androidx.core.content.pm.PackageInfoCompat
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.FlutterInjector
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** One Flutter engine for the whole app, shared by the screen and the service. */
object AppEngine {
    @SuppressLint("StaticFieldLeak") // holds the application context only
    private var engine: FlutterEngine? = null

    fun get(context: Context): FlutterEngine = engine ?: start(context.applicationContext)

    private fun start(app: Context): FlutterEngine {
        VoiceRecorder.forget(app)
        ChatGallery.forget(app)
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(app)
        loader.ensureInitializationComplete(app, null)
        val made = FlutterEngine(app)
        engine = made
        MethodChannel(made.dartExecutor.binaryMessenger, "nudge/android")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "stayConnected" -> {
                        ConnectionService.set(app, call.arguments as Boolean)
                        result.success(null)
                    }
                    "batteryFree" -> result.success(
                        app.getSystemService(PowerManager::class.java)
                            .isIgnoringBatteryOptimizations(app.packageName)
                    )
                    "askBatteryFree" -> {
                        open(app, @SuppressLint("BatteryLife") Intent(
                            Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                            Uri.parse("package:${app.packageName}"),
                        ))
                        result.success(null)
                    }
                    "pagesThrough" -> WebRoad.lay(app, call.arguments as Int?, result)
                    "quietPage" -> result.success(WebRoad.quiet(made, (call.arguments as Number).toLong()))
                    "copySecret" -> {
                        val clip = ClipData.newPlainText("", call.arguments as String)
                        // The name of ClipDescription.EXTRA_IS_SENSITIVE, which older ones ignore.
                        clip.description.extras = PersistableBundle().apply {
                            putBoolean("android.content.extra.IS_SENSITIVE", true)
                        }
                        app.getSystemService(ClipboardManager::class.java).setPrimaryClip(clip)
                        result.success(null)
                    }
                    "haptic" -> {
                        haptic(app, call.arguments as String)
                        result.success(null)
                    }
                    "pickStickers" -> StickerImport.pick(VoiceRecorder.screen.get(), result)
                    "protectMedia" -> {
                        val screen = VoiceRecorder.screen.get() as? MainActivity
                        screen?.protectMedia(call.arguments as Boolean)
                        result.success(screen != null)
                    }
                    "videoInfo" -> ChatVideo.inspect(call.arguments as ByteArray, result)
                    "startVideo" -> ChatVideo.start(made.renderer,
                        call.argument<ByteArray>("bytes")!!, call.argument<Boolean>("limited")!!, result)
                    "videoControl" -> result.success(ChatVideo.control(
                        call.argument<Number>("id")!!.toLong(), call.argument<String>("action")!!,
                        call.argument<Int>("position") ?: 0))
                    "galleryAccess" -> ChatGallery.permission(VoiceRecorder.screen.get(), call.arguments as String, result)
                    "galleryPage" -> ChatGallery.recent(app, call.arguments as Int, result)
                    "galleryThumb", "galleryPick" -> {
                        val id = call.argument<Number>("id")!!.toLong()
                        val video = call.argument<Boolean>("video")!!
                        if (call.method == "galleryThumb") ChatGallery.thumbnail(app, id, video, result)
                        else ChatGallery.pick(app, id, video, result)
                    }
                    "chatCamera" -> ChatGallery.take(VoiceRecorder.screen.get(), result)
                    "appSettings" -> {
                        runCatching { open(app, Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${app.packageName}"))) }
                        result.success(null)
                    }
                    "pickDocument" -> ChatDocument.choose(VoiceRecorder.screen.get(), result, null, null)
                    "saveDocument" -> ChatDocument.choose(VoiceRecorder.screen.get(), result,
                        call.argument<String>("name"), call.argument<ByteArray>("bytes")!!)
                    "pickPhoto" -> PhotoPick.pick(VoiceRecorder.screen.get(), result)
                    "jpeg" -> PhotoPick.jpeg(
                        call.argument<ByteArray>("pixels")!!,
                        call.argument<Int>("width")!!,
                        call.argument<Int>("height")!!,
                        result,
                    )
                    "takeStickers" -> StickerImport.takeShared(app, result)
                    "readStickers" -> StickerImport.read(app, call.arguments as Int, result)
                    "fingerprint" -> result.success(Fingerprint.state(app))
                    "askFingerprint" ->
                        Fingerprint.ask(
                            VoiceRecorder.screen.get(),
                            call.argument<ByteArray>("seal"),
                            call.argument<ByteArray>("open"),
                            result,
                        )
                    "uptime" -> result.success(SystemClock.elapsedRealtime())
                    "clock" -> result.success(
                        listOf(
                            Settings.Global.getInt(app.contentResolver, Settings.Global.BOOT_COUNT, 0),
                            SystemClock.elapsedRealtime(),
                        )
                    )
                    "power" -> result.success(PowerUse.now(app))
                    "about" -> result.success(PowerUse.about(app))
                    "filesDir" -> result.success(File(app.filesDir, "sealed").path)
                    "recordStart" -> result.success(VoiceRecorder.start(app))
                    "recordLevel" -> result.success(VoiceRecorder.level())
                    "recordStop" -> result.success(VoiceRecorder.stop())
                    "recordCancel" -> {
                        VoiceRecorder.cancel()
                        result.success(null)
                    }
                    "versionCode" -> result.success(
                        PackageInfoCompat.getLongVersionCode(app.packageManager.getPackageInfo(app.packageName, 0))
                    )
                    "updatesDir" -> result.success(File(app.cacheDir, "updates").path)
                    "canInstall" -> result.success(app.packageManager.canRequestPackageInstalls())
                    "askInstall" -> {
                        open(app, Intent(
                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:${app.packageName}"),
                        ))
                        result.success(null)
                    }
                    "install" -> {
                        val apk = FileProvider.getUriForFile(
                            app, "${app.packageName}.updates", File(call.arguments as String),
                        )
                        open(app, Intent(Intent.ACTION_VIEW)
                            .setDataAndType(apk, "application/vnd.android.package-archive")
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        made.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint.createDefault())
        return made
    }

    /** The phone maker's own tuned clicks where there are any. */
    private fun haptic(app: Context, kind: String) {
        val motor = app.getSystemService(Vibrator::class.java)
        if (!motor.hasVibrator()) return
        val effect =
            if (Build.VERSION.SDK_INT >= 29) VibrationEffect.createPredefined(
                when (kind) {
                    "tick" -> VibrationEffect.EFFECT_TICK
                    "nudge" -> VibrationEffect.EFFECT_DOUBLE_CLICK
                    else -> VibrationEffect.EFFECT_CLICK
                }
            ) else when (kind) {
                "tick" -> VibrationEffect.createOneShot(8, VibrationEffect.DEFAULT_AMPLITUDE)
                "nudge" -> VibrationEffect.createWaveform(longArrayOf(0, 18, 90, 18), -1)
                else -> VibrationEffect.createOneShot(16, VibrationEffect.DEFAULT_AMPLITUDE)
            }
        // Without a purpose Android takes it for keyboard-like touch feedback,
        // which phones weaken or drop, often together with the sound. Nudge
        // has its own Vibration switch.
        if (Build.VERSION.SDK_INT >= 33) {
            motor.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_MEDIA))
        } else {
            // Older ones file everything but this under touch feedback.
            @Suppress("DEPRECATION")
            motor.vibrate(effect, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).build())
        }
    }

    private fun open(app: Context, intent: Intent) =
        app.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
}
