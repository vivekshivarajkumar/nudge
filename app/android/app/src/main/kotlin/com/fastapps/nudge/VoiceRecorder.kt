package com.fastapps.nudge

import android.Manifest.permission.RECORD_AUDIO
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager.PERMISSION_GRANTED
import android.media.MediaRecorder
import android.os.Build
import java.io.File
import java.lang.ref.WeakReference

/** Records one voice message at a time into a file that Dart encrypts and deletes. */
object VoiceRecorder {
    const val ASK = 41
    var screen = WeakReference<Activity>(null)
    private var recorder: MediaRecorder? = null
    private var file: File? = null
    private var refused = false

    fun answered(on: Activity) {
        // Android stops asking after a second no.
        refused = on.checkSelfPermission(RECORD_AUDIO) != PERMISSION_GRANTED &&
            !on.shouldShowRequestPermissionRationale(RECORD_AUDIO)
    }

    /** What a phone that died while recording left behind is not encrypted. */
    fun forget(app: Context) {
        File(app.cacheDir, "voice.tmp").delete()
    }

    fun start(app: Context): String? {
        if (app.checkSelfPermission(RECORD_AUDIO) != PERMISSION_GRANTED) {
            if (refused) return "no"
            screen.get()?.requestPermissions(arrayOf(RECORD_AUDIO), ASK)
            return "ask"
        }
        cancel()
        val to = File(app.cacheDir, "voice.tmp")
        @Suppress("DEPRECATION")
        val made = if (Build.VERSION.SDK_INT >= 31) MediaRecorder(app) else MediaRecorder()
        return try {
            made.setAudioSource(MediaRecorder.AudioSource.MIC)
            if (Build.VERSION.SDK_INT >= 29) {
                made.setOutputFormat(MediaRecorder.OutputFormat.OGG)
                made.setAudioEncoder(MediaRecorder.AudioEncoder.OPUS)
            } else {
                made.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
                made.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
            }
            made.setAudioChannels(1)
            made.setAudioSamplingRate(24_000)
            made.setAudioEncodingBitRate(24_000)
            made.setOutputFile(to.path)
            made.prepare()
            made.start()
            recorder = made
            file = to
            "ok"
        } catch (e: Exception) {
            made.release()
            to.delete()
            null
        }
    }

    fun level(): Int = try { recorder?.maxAmplitude ?: 0 } catch (e: Exception) { 0 }

    fun stop(): String? {
        val r = recorder ?: return null
        recorder = null
        return try {
            r.stop()
            file?.path
        } catch (e: RuntimeException) { // nothing was heard yet
            file?.delete()
            null
        } finally {
            r.release()
        }
    }

    fun cancel() {
        if (stop() != null) file?.delete()
    }
}
