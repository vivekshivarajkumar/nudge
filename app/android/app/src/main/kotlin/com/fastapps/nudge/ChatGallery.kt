package com.fastapps.nudge

import android.Manifest.permission.*
import android.app.Activity
import android.content.ClipData
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager.PERMISSION_GRANTED
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.media.ExifInterface
import android.net.Uri
import android.os.Build.VERSION.SDK_INT
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.MediaStore
import android.provider.MediaStore.Files.FileColumns as Column
import android.util.Size
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel.Result
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.concurrent.Executors

/** The chat sheet reads only local media. No persistent list, paths or thumbnail cache. */
object ChatGallery {
    const val ASK = 46
    const val CAMERA = 47
    const val CAPTURE = 48
    private var access: Result? = null
    private var camera: Result? = null
    private var capture: File? = null
    private val worker = Executors.newSingleThreadExecutor()
    private val thumbs = Executors.newFixedThreadPool(2)
    private val main = Handler(Looper.getMainLooper())

    private fun Context.has(permission: String) = checkSelfPermission(permission) == PERMISSION_GRANTED

    private fun state(app: Context): String = when {
        SDK_INT < 33 -> if (app.has(READ_EXTERNAL_STORAGE)) "full" else "denied"
        app.has(READ_MEDIA_IMAGES) && app.has(READ_MEDIA_VIDEO) -> "full"
        SDK_INT >= 34 && app.has(READ_MEDIA_VISUAL_USER_SELECTED) -> "limited"
        app.has(READ_MEDIA_IMAGES) || app.has(READ_MEDIA_VIDEO) -> "limited"
        else -> "denied"
    }

    fun permission(screen: Activity?, mode: String, result: Result) {
        if (screen == null) return result.success("denied")
        val current = state(screen)
        val prefs = screen.getSharedPreferences("gallery", Context.MODE_PRIVATE)
        if (mode == "check" || current == "full" || access != null ||
            mode == "open" && (current != "denied" || prefs.getBoolean("asked", false))) {
            return result.success(current)
        }
        val names = when {
            SDK_INT >= 34 -> arrayOf(READ_MEDIA_IMAGES, READ_MEDIA_VIDEO, READ_MEDIA_VISUAL_USER_SELECTED)
            SDK_INT >= 33 -> arrayOf(READ_MEDIA_IMAGES, READ_MEDIA_VIDEO)
            else -> arrayOf(READ_EXTERNAL_STORAGE)
        }
        try {
            access = result
            prefs.edit().putBoolean("asked", true).apply()
            screen.requestPermissions(names, ASK)
        } catch (_: Exception) {
            access = null
            result.success(current)
        }
    }

    fun answered(screen: Activity, code: Int) {
        if (code == ASK) {
            val result = access
            access = null
            result?.success(state(screen))
        } else if (code == CAMERA) {
            val result = camera ?: return
            camera = null
            if (screen.has(CAMERA_PERMISSION)) take(screen, result)
            else result.success("denied")
        }
    }

    private const val CAMERA_PERMISSION = android.Manifest.permission.CAMERA
    private fun folder(app: Context) = File(app.cacheDir, "chat-camera")
    fun forget(app: Context) { folder(app).listFiles()?.forEach { it.delete() } }

    fun take(screen: Activity?, result: Result) {
        if (screen == null || camera != null) return result.success(null)
        camera = result
        try {
            if (!screen.has(CAMERA_PERMISSION)) {
                screen.requestPermissions(arrayOf(CAMERA_PERMISSION), CAMERA)
                return
            }
            val file = File.createTempFile("photo-", ".jpg", folder(screen).apply { mkdirs() })
            capture = file
            val uri = FileProvider.getUriForFile(screen, "${screen.packageName}.updates", file)
            val intent = Intent(MediaStore.ACTION_IMAGE_CAPTURE).apply {
                putExtra(MediaStore.EXTRA_OUTPUT, uri)
                clipData = ClipData.newRawUri("photo", uri)
                addFlags(Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            screen.startActivityForResult(intent, CAPTURE)
        } catch (_: Exception) {
            capture?.delete()
            capture = null
            camera = null
            result.success("camera")
        }
    }

    fun captured(app: Context, ok: Boolean) {
        val file = capture ?: return
        val result = camera
        capture = null
        camera = null
        if (!ok || result == null) {
            file.delete()
            return result?.success(null) ?: Unit
        }
        work(result) {
            try { photo(app, Uri.fromFile(file)) } finally { file.delete() }
        }
    }

    private fun work(result: Result, thumbnail: Boolean = false, read: () -> Any?) {
        (if (thumbnail) thumbs else worker).execute {
            val reply = try { read() } catch (_: Exception) { null }
            main.post { result.success(reply) }
        }
    }

    fun recent(app: Context, offset: Int, result: Result) = work(result) {
        if (state(app) == "denied") return@work emptyList<Any>()
        val args = Bundle().apply {
            putString(android.content.ContentResolver.QUERY_ARG_SQL_SELECTION,
                "${Column.MEDIA_TYPE} IN (${Column.MEDIA_TYPE_IMAGE},${Column.MEDIA_TYPE_VIDEO}) AND ${Column.SIZE}>0")
            putString(android.content.ContentResolver.QUERY_ARG_SQL_SORT_ORDER, "${Column.DATE_ADDED} DESC, ${Column._ID} DESC")
            putInt(android.content.ContentResolver.QUERY_ARG_LIMIT, 48)
            putInt(android.content.ContentResolver.QUERY_ARG_OFFSET, offset)
        }
        val columns = arrayOf(Column._ID, Column.MEDIA_TYPE, Column.SIZE)
        val items = mutableListOf<List<Any>>()
        app.contentResolver.query(MediaStore.Files.getContentUri("external"), columns, args, null)?.use { c ->
            // Older providers can ignore paging arguments.
            if (c.count > 48) c.moveToPosition(offset - 1)
            while (items.size < 48 && c.moveToNext()) {
                items.add(listOf(c.getLong(0), c.getInt(1) == Column.MEDIA_TYPE_VIDEO, c.getLong(2)))
            }
            items
        }
    }

    private fun uri(id: Long, video: Boolean) = ContentUris.withAppendedId(
        if (video) MediaStore.Video.Media.EXTERNAL_CONTENT_URI else MediaStore.Images.Media.EXTERNAL_CONTENT_URI, id)

    @Suppress("DEPRECATION")
    fun thumbnail(app: Context, id: Long, video: Boolean, result: Result) = work(result, true) {
        val resolver = app.contentResolver
        val image = when {
            SDK_INT >= 29 -> resolver.loadThumbnail(uri(id, video), Size(320, 320), null)
            video -> MediaStore.Video.Thumbnails.getThumbnail(resolver, id, MediaStore.Video.Thumbnails.MINI_KIND, null)
            else -> MediaStore.Images.Thumbnails.getThumbnail(resolver, id, MediaStore.Images.Thumbnails.MINI_KIND, null)
        } ?: return@work null
        try { jpeg(image, 80) } finally { image.recycle() }
    }

    fun pick(app: Context, id: Long, video: Boolean, result: Result) = work(result) {
        val source = uri(id, video)
        if (!video) return@work photo(app, source)
        val bytes = app.contentResolver.openInputStream(source)?.use { StickerImport.limited(it, ChatDocument.LIMIT) }
        if (bytes == null || bytes.isEmpty()) return@work false
        val ext = when (app.contentResolver.getType(source)) {
            "video/webm" -> "webm"
            "video/quicktime" -> "mov"
            "video/3gpp" -> "3gp"
            else -> "mp4"
        }
        listOf("Video.$ext", bytes)
    }

    private fun jpeg(image: Bitmap, quality: Int): ByteArray {
        val output = ByteArrayOutputStream()
        check(image.compress(Bitmap.CompressFormat.JPEG, quality, output))
        return output.toByteArray()
    }

    // Decode a sampled bitmap, apply EXIF orientation and send pixels only.
    private fun photo(app: Context, source: Uri): List<Any> {
        fun stream() = requireNotNull(app.contentResolver.openInputStream(source))
        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true; inSampleSize = 1 }
        stream().use { BitmapFactory.decodeStream(it, null, options) }
        val edge = maxOf(options.outWidth, options.outHeight)
        require(edge in 1..65536)
        while (edge / options.inSampleSize > 2560) options.inSampleSize *= 2
        options.inJustDecodeBounds = false
        val orientation = runCatching { stream().use {
            ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1)
        } }.getOrDefault(1)
        val transform = Matrix().apply {
            when (orientation) {
                2 -> setScale(-1f, 1f)
                3 -> setRotate(180f)
                4 -> setScale(1f, -1f)
                5 -> { setRotate(90f); postScale(-1f, 1f) }
                6 -> setRotate(90f)
                7 -> { setRotate(-90f); postScale(-1f, 1f) }
                8 -> setRotate(-90f)
            }
        }
        val raw = requireNotNull(stream().use { BitmapFactory.decodeStream(it, null, options) })
        var image = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, transform, true)
        if (image !== raw) raw.recycle()
        try {
            while (true) {
                for (quality in listOf(91, 82, 72)) {
                    val bytes = jpeg(image, quality)
                    if (bytes.size <= ChatDocument.LIMIT) return listOf("Photo.jpg", bytes)
                }
                val smaller = Bitmap.createScaledBitmap(image, maxOf(1, image.width * 3 / 4),
                    maxOf(1, image.height * 3 / 4), true)
                image.recycle()
                image = smaller
            }
        } finally { image.recycle() }
    }
}
