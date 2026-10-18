package com.example.document_app

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import androidx.core.content.FileProvider
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Grants a receiving app access to one exported DOCX, never the source. */
class WordOutputChannel(activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "document_app/word_output")
    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method != "share") {
                result.notImplemented()
            } else try {
                val file = File(call.argument<String>("path") ?: "").canonicalFile
                val parent = file.parentFile ?: error("Invalid export")
                require(parent.parentFile == activity.cacheDir.canonicalFile &&
                    parent.name.startsWith("document-app-word-export-") &&
                    file.name.endsWith(".docx", ignoreCase = true) && file.isFile)
                val uri = FileProvider.getUriForFile(activity,
                    "${activity.packageName}.word_exports", file)
                val intent = Intent(Intent.ACTION_SEND).apply {
                    type = "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                    clipData = ClipData.newRawUri("DOCX", uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                activity.startActivity(Intent.createChooser(intent, null))
                result.success(null)
            } catch (_: Exception) {
                result.error("word_share_failed", "Could not share DOCX", null)
            }
        }
    }
}
