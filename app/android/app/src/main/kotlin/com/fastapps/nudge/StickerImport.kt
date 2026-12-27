package com.fastapps.nudge

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.InputStream
import java.nio.ByteBuffer
import java.util.zip.ZipInputStream
import kotlin.concurrent.thread

/** Reads pictures and sticker pack files that the user picked or shared. */
object StickerImport {
    const val PICK = 42
    private const val MOST = 60
    private const val PICTURE = 10_000_000
    private const val VOICE = 3_000_000
    private const val VOICES = 20_000_000
    private val sounds = setOf("mp3", "ogg", "opus", "m4a", "aac", "wav")
    private var waiting: MethodChannel.Result? = null
    private var shared: List<Uri> = emptyList()

    fun pick(screen: Activity?, result: MethodChannel.Result) {
        waiting?.success(null)
        waiting = null
        if (screen == null) return result.success(null)
        waiting = result
        try {
            screen.startActivityForResult(
                Intent(Intent.ACTION_OPEN_DOCUMENT)
                    .addCategory(Intent.CATEGORY_OPENABLE)
                    .setType("*/*")
                    .putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("image/*", "application/zip", "application/octet-stream"))
                    .putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true),
                PICK,
            )
        } catch (e: Exception) {
            waiting = null
            result.success(null)
        }
    }

    fun picked(app: Context, data: Intent?) {
        val result = waiting ?: return
        waiting = null
        if (data == null) return result.success(null)
        read(app, uris(data), result)
    }

    /** Kept until the app asks, which may be after it has started. */
    fun hold(from: Intent) {
        @Suppress("DEPRECATION")
        shared = from.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.toList()
            ?: listOfNotNull(from.getParcelableExtra(Intent.EXTRA_STREAM))
    }

    fun takeShared(app: Context, result: MethodChannel.Result) {
        val these = shared
        shared = emptyList()
        read(app, these, result)
    }

    private fun uris(data: Intent?): List<Uri> {
        val clip = data?.clipData ?: return listOfNotNull(data?.data)
        return (0 until clip.itemCount).mapNotNull { clip.getItemAt(it).uri }
    }

    private fun read(app: Context, uris: List<Uri>, result: MethodChannel.Result) = thread {
        val packs = mutableListOf<Map<String, Any>>()
        val single = mutableListOf<ByteArray>()
        // Only what other apps offer. Never a path into this app's own files.
        for (uri in uris.filter { foreign(app, it) }.take(MOST)) {
            try {
                val bytes = app.contentResolver.openInputStream(uri)?.use { limited(it, PICTURE) } ?: continue
                if (bytes.size > 4 && bytes[0] == 'P'.code.toByte() && bytes[1] == 'K'.code.toByte()) {
                    packs += unpack(bytes, name(app, uri))
                } else {
                    single += bytes
                }
            } catch (e: Exception) {
                continue // gone, or not ours to read
            }
        }
        if (single.isNotEmpty()) packs += mapOf("name" to "", "files" to single)
        Handler(Looper.getMainLooper()).post { result.success(packs) }
    }

    /** Android also takes `0@name` for a name, so what is before the @ does not count. */
    fun foreign(app: Context, uri: Uri): Boolean =
        uri.scheme == "content" && uri.authority?.substringAfterLast('@')?.startsWith(app.packageName) == false

    /**
     * A pack from a sticker maker is a zip of pictures with a title. A sound
     * with the name of a picture is its voice: hi.webp and hi.mp3.
     */
    private fun unpack(zip: ByteArray, file: String): Map<String, Any> {
        var title = file.substringBeforeLast('.')
        val pictures = mutableListOf<Pair<String, ByteArray>>()
        val voices = mutableMapOf<String, ByteArray>()
        var heard = 0
        ZipInputStream(zip.inputStream()).use { z ->
            // Sounds may come after the last picture.
            for (n in 0 until MOST * 5) {
                val e = z.nextEntry ?: break
                val leaf = e.name.substringAfterLast('/').lowercase()
                val stem = leaf.substringBeforeLast('.')
                when {
                    leaf == "title.txt" -> limited(z, 400)?.let { title = String(it).trim() }
                    // The tray picture is a small copy of one of the others.
                    leaf.startsWith("tray") -> {}
                    leaf.endsWith(".webp") || leaf.endsWith(".png") || leaf.endsWith(".gif") ->
                        if (pictures.size < MOST) limited(z, 1_500_000)?.let { pictures += stem to it }
                    leaf.substringAfterLast('.') in sounds && heard < VOICES ->
                        limited(z, VOICE)?.let {
                            voices[stem] = it
                            heard += it.size
                        }
                }
            }
        }
        return mapOf("name" to title, "files" to pictures.map { (stem, picture) -> voices[stem]?.let { join(picture, it) } ?: picture })
    }

    /** The way lib/stickers/sticker_voice.dart reads it. */
    private fun join(picture: ByteArray, voice: ByteArray): ByteArray =
        picture + voice + ByteBuffer.allocate(4).putInt(voice.size).array() + "NUDGEVOX".toByteArray()

    /** Null when there is more than [most], whatever the file says about itself. */
    fun limited(from: InputStream, most: Int): ByteArray? {
        val out = ByteArrayOutputStream()
        val some = ByteArray(16_384)
        while (true) {
            val n = from.read(some)
            if (n < 0) return out.toByteArray()
            if (out.size() + n > most) return null
            out.write(some, 0, n)
        }
    }

    private fun name(app: Context, uri: Uri): String =
        app.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null } ?: "Stickers"
}
