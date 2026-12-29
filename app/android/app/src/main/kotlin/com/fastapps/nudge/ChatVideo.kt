package com.fastapps.nudge

import android.graphics.Bitmap
import android.media.MediaDataSource
import android.media.MediaMetadataRetriever
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import android.view.Surface
import io.flutter.plugin.common.MethodChannel
import io.flutter.view.TextureRegistry
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors

/** Player and poster both use the verified bytes. Never give a filename or URL
 * to the media framework, or write a decrypted copy to external storage. */
object ChatVideo {
    private class Source(val bytes: ByteArray) : MediaDataSource() {
        override fun getSize() = bytes.size.toLong()
        override fun close() {}
        override fun readAt(position: Long, target: ByteArray, offset: Int, size: Int): Int {
            if (position < 0 || position >= bytes.size) return -1
            val at = position.toInt()
            val n = minOf(size, bytes.size - at)
            bytes.copyInto(target, offset, at, at + n)
            return n
        }
    }

    private val posters = Executors.newSingleThreadExecutor()

    fun inspect(bytes: ByteArray, result: MethodChannel.Result) {
        posters.execute {
            val reader = MediaMetadataRetriever()
            val info = try {
                reader.setDataSource(Source(bytes))
                fun number(key: Int) = reader.extractMetadata(key)?.toIntOrNull() ?: 0
                val width = number(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
                val height = number(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
                val duration = number(MediaMetadataRetriever.METADATA_KEY_DURATION)
                require(width in 1..8192 && height in 1..8192 && width * height <= 9000000 && duration > 0)
                val rotated = number(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION) % 180 != 0
                val w = if (rotated) height else width
                val h = if (rotated) width else height
                val frame = if (android.os.Build.VERSION.SDK_INT >= 27)
                    reader.getScaledFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC, 800, 800)
                else reader.frameAtTime
                val poster = frame?.let {
                    val buffer = ByteArrayOutputStream()
                    it.compress(Bitmap.CompressFormat.JPEG, 82, buffer)
                    it.recycle()
                    buffer.toByteArray()
                }
                listOf(w, h, duration, poster)
            } catch (_: Exception) {
                null
            } finally {
                runCatching { reader.release() }
            }
            Handler(Looper.getMainLooper()).post { result.success(info) }
        }
    }

    private class Playback(registry: TextureRegistry, val limited: Boolean) {
        val texture = registry.createSurfaceTexture()
        val surface = Surface(texture.surfaceTexture())
        val player = MediaPlayer()
        var finished = false
        var ready = false
        var playWhenReady = true
        fun release() {
            player.release()
            surface.release()
            texture.release()
        }
    }

    private var current: Playback? = null

    fun start(registry: TextureRegistry, bytes: ByteArray, limited: Boolean, result: MethodChannel.Result) {
        current?.release()
        val session = Playback(registry, limited)
        current = session
        val player = session.player
        try {
            player.setDataSource(Source(bytes))
            player.setSurface(session.surface)
            player.setOnPreparedListener {
                if (session === current) {
                    session.ready = true
                    if (session.playWhenReady) it.start()
                }
            }
            player.setOnCompletionListener { session.finished = true }
            player.setOnErrorListener { _, _, _ ->
                if (session === current) {
                    current = null
                    session.release()
                }
                true
            }
            player.prepareAsync()
            result.success(session.texture.id())
        } catch (_: Exception) {
            current = null
            session.release()
            result.success(null)
        }
    }

    fun control(id: Long, action: String, position: Int): List<Any>? {
        val session = current ?: return null
        if (session.texture.id() != id) return null
        if (action == "close") {
            current = null
            session.release()
            return null
        }
        if (!session.ready) {
            if (action == "pause") session.playWhenReady = false
            return listOf(0, false, false, false)
        }
        val player = session.player
        return try {
            when (action) {
                "play" -> if (!session.limited || !session.finished) {
                    session.finished = false
                    player.start()
                }
                "pause" -> player.pause()
                "seek" -> if (!session.limited) {
                    session.finished = false
                    player.seekTo(position)
                }
            }
            listOf(player.currentPosition, player.isPlaying, true, session.finished)
        } catch (_: IllegalStateException) {
            current = null
            session.release()
            null
        }
    }
}
