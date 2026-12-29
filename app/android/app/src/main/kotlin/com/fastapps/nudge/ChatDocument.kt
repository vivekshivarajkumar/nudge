package com.fastapps.nudge

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import kotlin.concurrent.thread

/** A single document chosen by the user. Never resolve a name as a local path. */
object ChatDocument {
    const val PICK = 44
    const val SAVE = 45
    private const val LIMIT = 600_000
    private var pending: MethodChannel.Result? = null
    private var content: ByteArray? = null

    fun choose(screen: Activity?, result: MethodChannel.Result, name: String?, bytes: ByteArray?) {
        if (screen == null || pending != null) return result.success(null)
        val pick = bytes == null
        val intent = Intent(if (pick) Intent.ACTION_OPEN_DOCUMENT else Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(if (pick) "*/*" else "application/octet-stream")
        if (!pick) intent.putExtra(Intent.EXTRA_TITLE, name)
        try {
            pending = result
            content = bytes
            screen.startActivityForResult(intent, if (pick) PICK else SAVE)
        } catch (_: Exception) {
            pending = null
            content = null
            result.success(null)
        }
    }

    fun finish(app: Context, code: Int, data: Intent?) {
        val result = pending ?: return
        val bytes = content
        pending = null
        content = null
        val uri = data?.data ?: return result.success(null)
        if (!StickerImport.foreign(app, uri) || (code == PICK) != (bytes == null)) {
            return result.success(null)
        }
        thread {
            val resolver = app.contentResolver
            val reply: Any? = try {
                if (bytes == null) {
                    val name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                        ?.use { if (it.moveToFirst()) it.getString(0) else null }
                    val buffer = ByteArrayOutputStream()
                    requireNotNull(resolver.openInputStream(uri)).use { stream ->
                        val part = ByteArray(8192)
                        while (true) {
                            val n = stream.read(part)
                            if (n < 0) break
                            require(n > 0 && buffer.size() + n <= LIMIT)
                            buffer.write(part, 0, n)
                        }
                    }
                    require(buffer.size() > 0)
                    listOf(name ?: "Document", buffer.toByteArray())
                } else {
                    requireNotNull(resolver.openOutputStream(uri)).use { it.write(bytes) }
                    true
                }
            } catch (_: Exception) {
                false
            }
            Handler(Looper.getMainLooper()).post { result.success(reply) }
        }
    }
}
