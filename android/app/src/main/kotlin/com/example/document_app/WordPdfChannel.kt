package com.example.document_app

import android.app.Activity
import android.net.Uri
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** A disposable, noninteractive renderer; never uses the editing WebView. */
class WordPdfChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "document_app/word_pdf")
    private var job: WordPdfJob? = null
    private var jobId: String? = null
    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "cancel" -> {
                    if (call.argument<String>("id") == jobId) job?.cancel()
                    result.success(null)
                }
                "render" -> {
                    if (job != null) result.error("pdfBusy", "Conversion is running", null)
                    else try {
                        val url = call.argument<String>("url") ?: error("Missing URL")
                        val uri = Uri.parse(url)
                        val id = call.argument<String>("id") ?: error("Missing ID")
                        require(uri.scheme == "http" && uri.host == "127.0.0.1" &&
                            uri.port > 0 && uri.path?.matches(Regex("/[a-f0-9]{48}/pdf\\.html")) == true &&
                            uri.getQueryParameter("cid") == id && uri.queryParameterNames == setOf("cid") &&
                            uri.fragment == null && id.matches(Regex("[0-9]+")))
                        jobId = id
                        job = WordPdfJob(activity, url, id, result,
                            call.argument<Boolean>("firstPageOnly") == true, { done, total ->
                            if (jobId == id) channel.invokeMethod("progress", mapOf(
                                "id" to id, "completedPages" to done, "totalPages" to total))
                        }) { job = null; jobId = null }
                        job!!.start()
                    } catch (_: Exception) {
                        val current = job
                        if (current != null) current.cancel()
                        else result.error("pdfRenderFailed", "Cannot start renderer", null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
    fun dispose() { job?.cancel(); channel.setMethodCallHandler(null) }
}
