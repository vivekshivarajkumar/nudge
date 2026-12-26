package com.fastapps.nudge

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import kotlin.concurrent.thread

/** One photo for the profile picture. The app only ever sees the chosen one. */
object PhotoPick {
    const val PICK = 43
    private const val MOST = 40_000_000
    private var waiting: MethodChannel.Result? = null

    fun pick(screen: Activity?, result: MethodChannel.Result) {
        waiting?.success(null)
        waiting = null
        if (screen == null) return result.success(null)
        val documents = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE).setType("image/*")
        val ways = if (Build.VERSION.SDK_INT >= 33) {
            listOf(Intent(MediaStore.ACTION_PICK_IMAGES).setType("image/*"), documents)
        } else {
            listOf(documents)
        }
        for (way in ways) {
            try {
                waiting = result
                return screen.startActivityForResult(way, PICK)
            } catch (e: Exception) {
                waiting = null
            }
        }
        result.success(null)
    }

    fun picked(app: Context, data: Intent?) {
        val result = waiting ?: return
        waiting = null
        val uri = data?.data ?: return result.success(null)
        // Only what other apps offer. Never a path into this app's own files.
        if (uri.scheme != "content" || uri.authority?.startsWith(app.packageName) == true) {
            return result.success(null)
        }
        thread {
            // Nothing at all is a cancel, empty is a picture that cannot be read.
            val bytes = try {
                app.contentResolver.openInputStream(uri)?.use { StickerImport.limited(it, MOST) }
            } catch (e: Exception) {
                null
            } ?: ByteArray(0)
            Handler(Looper.getMainLooper()).post { result.success(bytes) }
        }
    }

    /** Made from the pixels alone, so nothing else in the photo, like its place, goes along. */
    fun jpeg(pixels: ByteArray, width: Int, height: Int, result: MethodChannel.Result) = thread {
        val bytes = try {
            val picture = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            picture.copyPixelsFromBuffer(ByteBuffer.wrap(pixels))
            val out = ByteArrayOutputStream()
            picture.compress(Bitmap.CompressFormat.JPEG, 84, out)
            picture.recycle()
            out.toByteArray()
        } catch (e: Exception) {
            null
        }
        Handler(Looper.getMainLooper()).post { result.success(bytes) }
    }
}
