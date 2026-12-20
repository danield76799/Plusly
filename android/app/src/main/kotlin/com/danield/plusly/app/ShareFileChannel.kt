package com.danield.plusly.app

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

/**
 * Kopieert een share-URI naar de app-cache, zodat Dart er een gewoon
 * leesbaar bestandspad heeft.
 *
 * Sommige galerijen (met name Google Foto's en video's) leveren bij het
 * delen een `content://`-URI in plaats van een pad. `XFile`/`File` kan zo'n
 * URI niet lezen; de share verdween dan stil of pas bij het versturen.
 * Native kan de contentResolver de stream wel openen. Door hier te
 * materialiseren werkt de rest van de pipeline met een normaal pad.
 */
class ShareFileChannel(private val context: Context) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "com.danield.plusly.app/share"
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (call.method != "materialize") {
            result.notImplemented()
            return
        }
        val uriString = call.argument<String>("uri")
        if (uriString.isNullOrBlank()) {
            result.error("invalid_uri", "Geen URI opgegeven", null)
            return
        }
        try {
            val uri = Uri.parse(uriString)
            when (uri.scheme?.lowercase()) {
                "file" -> {
                    result.success(uri.path)
                    return
                }
                "content" -> {
                    val target = copyContentUri(uri)
                    result.success(target.absolutePath)
                    return
                }
                else -> {
                    // Al een gewoon pad.
                    result.success(uriString)
                    return
                }
            }
        } catch (e: Exception) {
            result.error("materialize_failed", e.message, null)
        }
    }

    private fun copyContentUri(uri: Uri): File {
        var name = "shared_${System.currentTimeMillis()}"
        context.contentResolver.query(
            uri,
            arrayOf(OpenableColumns.DISPLAY_NAME),
            null,
            null,
            null
        )?.use { cursor ->
            if (cursor.moveToFirst()) {
                val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (index >= 0) {
                    val displayName = cursor.getString(index)
                    if (!displayName.isNullOrBlank()) name = displayName
                }
            }
        }
        name = name.replace(Regex("[^A-Za-z0-9._-]"), "_")
        if (name.isEmpty()) name = "shared_${System.currentTimeMillis()}"
        val target = File(
            context.cacheDir,
            "share_${System.currentTimeMillis()}_$name"
        )
        val input = context.contentResolver.openInputStream(uri)
            ?: throw IllegalStateException("Geen leesbare stream voor $uri")
        input.use { source ->
            FileOutputStream(target).use { destination ->
                source.copyTo(destination)
            }
        }
        return target
    }
}
