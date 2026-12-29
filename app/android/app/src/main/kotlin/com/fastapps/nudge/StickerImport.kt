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

    /** Pack files that are read from one choice. The app says so, see Store.importStickers. */
    private const val PACKS = 5
    private const val PICTURE = 10_000_000
    private const val PACK = 32_000_000
    private const val VOICE = 3_000_000
    private const val VOICES = 20_000_000
    private val sounds = setOf("mp3", "ogg", "opus", "m4a", "aac", "wav")
    private var waiting: MethodChannel.Result? = null
    private var shared: List<Uri> = emptyList()

    /** What was chosen last, for [read]. */
    private var held: List<Uri> = emptyList()
    @Volatile private var packs = 0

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
        keep(app, uris(data), result)
    }

    /** Kept until the app asks, which may be after it has started. */
    fun hold(from: Intent) {
        @Suppress("DEPRECATION")
        shared = from.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.toList()
            ?: listOfNotNull(from.getParcelableExtra(Intent.EXTRA_STREAM) ?: from.data)
    }

    fun takeShared(app: Context, result: MethodChannel.Result) {
        val these = shared
        shared = emptyList()
        keep(app, these, result)
    }

    /**
     * Answers how many files there are. The app then asks for them one at a
     * time with [read]: all of them in one answer can be more than fits in
     * memory, and that ended the app.
     */
    private fun keep(app: Context, uris: List<Uri>, result: MethodChannel.Result) {
        // Only what other apps offer. Never a path into this app's own files.
        held = uris.filter { foreign(app, it) }.take(MOST)
        packs = 0
        result.success(held.size)
    }

    private fun uris(data: Intent?): List<Uri> {
        val clip = data?.clipData ?: return listOfNotNull(data?.data)
        return (0 until clip.itemCount).mapNotNull { clip.getItemAt(it).uri }
    }

    /** One of the files: a pack with its name, or a picture under no name. Null when it cannot be read. */
    fun read(app: Context, index: Int, result: MethodChannel.Result) {
        val uri = held.getOrNull(index)
        if (index >= held.size - 1) held = emptyList()
        if (uri == null) return result.success(null)
        thread {
            val answer = try {
                one(app, uri)
            } catch (e: Throwable) {
                null // gone, not ours to read, or too much for this phone's memory
            }
            Handler(Looper.getMainLooper()).post { result.success(answer) }
        }
    }

    private fun one(app: Context, uri: Uri): Map<String, Any>? {
        val bytes = app.contentResolver.openInputStream(uri)?.use { limited(it, PACK) } ?: return null
        if (bytes.size > 4 && bytes[0] == 'P'.code.toByte() && bytes[1] == 'K'.code.toByte()) {
            val file = name(app, uri)
            // Named but empty: the app counts it as left out.
            if (packs >= PACKS) return mapOf("name" to title(file), "files" to emptyList<ByteArray>())
            packs++
            return unpack(bytes, file)
        }
        return if (bytes.size > PICTURE) null else mapOf("name" to "", "files" to listOf(bytes))
    }

    /** Never empty, which would stand for a single picture. */
    private fun title(file: String): String = file.substringBeforeLast('.').trim().ifEmpty { "Stickers" }

    /** Android also takes `0@name` for a name, so what is before the @ does not count. */
    fun foreign(app: Context, uri: Uri): Boolean =
        uri.scheme == "content" && uri.authority?.substringAfterLast('@')?.startsWith(app.packageName) == false

    /**
     * A pack from a sticker maker is a zip of pictures with a title. A sound
     * with the name of a picture is its voice: hi.webp and hi.mp3.
     */
    private fun unpack(zip: ByteArray, file: String): Map<String, Any> {
        var title = title(file)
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
                    leaf == "title.txt" -> limited(z, 400)?.let { title = String(it).trim().ifEmpty { title } }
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
