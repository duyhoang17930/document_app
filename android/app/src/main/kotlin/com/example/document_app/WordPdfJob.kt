package com.example.document_app

import android.app.Activity
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import android.view.ViewGroup
import android.webkit.JavascriptInterface
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import android.widget.FrameLayout
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.io.File
import java.util.concurrent.Executors

class WordPdfJob(private val activity: Activity, private val url: String,
                 private val result: MethodChannel.Result,
                 private val progress: (Int, Int) -> Unit, private val ended: () -> Unit) {
    private val handler = Handler(Looper.getMainLooper())
    private val io = Executors.newSingleThreadExecutor()
    private val root = File.createTempFile("word-pdf-", "", activity.cacheDir).apply { delete(); mkdir() }
    private var web: WebView? = null
    private var printer: WordPdfPagePrinter? = null
    private var pages = JSONArray()
    private var webMetrics: Map<String, Double> = emptyMap()
    private var index = 0
    private var done = false
    private val start = System.nanoTime()
    private var layoutMs = 0L
    private val timeout = Runnable { fail("pdfTimeout") }
    private val prefix = url.substringBeforeLast('/') + "/"
    fun start() {
        handler.postDelayed(timeout, 180000)
        val view = WebView(activity)
        web = view
        view.setBackgroundColor(Color.WHITE)
        view.isFocusable = false; view.isFocusableInTouchMode = false; view.alpha = 0f
        view.settings.apply {
            javaScriptEnabled = true; allowFileAccess = false; allowContentAccess = false
            textZoom = 100; cacheMode = android.webkit.WebSettings.LOAD_DEFAULT
        }
        view.addJavascriptInterface(object {
            @JavascriptInterface fun postMessage(message: String) {
                handler.post { receive(message) }
            }
        }, "WordPdfBridge")
        view.webViewClient = object : WebViewClient() {
            override fun shouldOverrideUrlLoading(v: WebView, request: WebResourceRequest): Boolean =
                request.url.toString() != url
            override fun shouldInterceptRequest(v: WebView, request: WebResourceRequest): WebResourceResponse? {
                val target = request.url.toString()
                if (target.startsWith(prefix) || target.startsWith("blob:") || target.startsWith("data:")) return null
                return WebResourceResponse("text/plain", "UTF-8", 403, "Offline only", emptyMap(), ByteArrayInputStream(byteArrayOf()))
            }
        }
        (activity.window.decorView as ViewGroup).addView(view, 0, FrameLayout.LayoutParams(1200, 1600))
        view.layout(0, 0, 1200, 1600)
        view.loadUrl(url)
    }
    private fun receive(message: String) {
        if (done) return
        try {
            val value = JSONObject(message)
            when (value.getString("type")) {
                "error" -> {
                    val code = value.optString("code")
                    fail(if (code in setOf("pdfLayoutUnavailable", "pdfLayoutTimeout",
                        "pdfImageUnavailable", "pdfCanvasUnsupported", "pdfInkAnchorMissing",
                        "pdfEmptyPage")) code else "pdfRenderFailed")
                }
                "ready" -> {
                    pages = value.getJSONArray("pages")
                    val metrics = value.optJSONObject("metrics")
                    webMetrics = listOf("documentFetchMs", "documentBlobMs", "constructionMs",
                        "superdocReadyMs", "printPrepMs", "layoutWaitMs", "fontWaitMs",
                        "imageDecodeMs", "snapshotMs").mapNotNull { key ->
                        metrics?.let { if (it.has(key)) key to it.optDouble(key) else null }
                    }.toMap()
                    require(pages.length() in 1..500)
                    for (i in 0 until pages.length()) {
                        val page = pages.getJSONObject(i)
                        require(page.getDouble("width") in 1.0..20000.0 && page.getDouble("height") in 1.0..20000.0)
                    }
                    layoutMs = (System.nanoTime() - start) / 1000000
                    progress(0, pages.length())
                    prepare()
                }
                "page" -> {
                    require(value.getInt("index") == index && printer == null)
                    val size = pages.getJSONObject(index)
                    val file = File(root, "page-$index.pdf")
                    val current = WordPdfPagePrinter(); printer = current
                    current.print(web!!, size.getDouble("width"), size.getDouble("height"), file) { ok ->
                        if (!done) {
                            printer = null
                            if (!ok) fail("pdfPrintFailed") else {
                                index++; progress(index, pages.length()); prepare()
                            }
                        }
                    }
                }
            }
        } catch (_: Exception) { fail("pdfRenderFailed") }
    }
    private fun prepare() {
        if (index < pages.length()) {
            web?.evaluateJavascript("window.wordPdf.page($index)", null)
            return
        }
        io.execute {
            try {
                val data = (0 until pages.length()).map { File(root, "page-$it.pdf").readBytes() }
                handler.post {
                    if (!done) {
                        val output = mutableMapOf<String, Any>(
                            "pages" to data,
                            "layoutMs" to layoutMs,
                            "renderMs" to (System.nanoTime() - start) / 1000000 - layoutMs,
                        )
                        webMetrics.forEach { (name, value) -> output["web_$name"] = value }
                        result.success(output)
                        cleanup()
                    }
                }
            } catch (_: Exception) { handler.post { fail("pdfStorageFailed") } }
        }
    }
    fun cancel() { fail("pdfCancelled") }
    private fun fail(code: String) {
        if (done) return
        result.error(code, "Word PDF conversion did not complete", null)
        cleanup()
    }
    private fun cleanup() {
        done = true; handler.removeCallbacks(timeout)
        printer?.cancel(); printer = null
        web?.apply {
            stopLoading(); removeJavascriptInterface("WordPdfBridge")
            (parent as? ViewGroup)?.removeView(this); destroy()
        }
        web = null
        io.execute { root.deleteRecursively() }; io.shutdown()
        ended()
    }
}
