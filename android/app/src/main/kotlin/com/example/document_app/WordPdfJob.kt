package com.example.document_app

import android.app.Activity
import android.graphics.Color
import android.os.Handler
import android.os.Looper
import android.util.Log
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
                 private val correlationId: String,
                 private val result: MethodChannel.Result,
                 private val firstPageOnly: Boolean,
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
    private var webViewCreateMs = 0L
    private var webViewSetupMs = 0L
    private var webViewAttachMs = 0L
    private var loadInitiatedMs = 0L
    private var pageStartedMs = -1L
    private var pageFinishedMs = -1L
    private var readyMs = 0L
    private var pageBridgeMs = 0L
    private var fileReadMs = 0L
    private val pageMetrics = mutableListOf<Map<String, Long>>()
    private val timeout = Runnable { fail("pdfTimeout") }
    private val prefix = url.substringBeforeLast('/') + "/"
    private val assetPrefix = android.net.Uri.parse(url).let {
        "${it.scheme}://${it.authority}/assets/"
    }
    fun start() {
        handler.postDelayed(timeout, 180000)
        var phase = System.nanoTime()
        val view = WebView(activity)
        webViewCreateMs = elapsedMs(phase)
        phase = System.nanoTime()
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
            override fun onPageStarted(v: WebView, pageUrl: String, favicon: android.graphics.Bitmap?) {
                pageStartedMs = elapsedMs(start)
                Log.i("WordPdfPerf", "id=$correlationId phase=web_page_started ms=$pageStartedMs url=$pageUrl")
            }
            override fun onPageFinished(v: WebView, pageUrl: String) {
                pageFinishedMs = elapsedMs(start)
                Log.i("WordPdfPerf", "id=$correlationId phase=web_page_finished ms=$pageFinishedMs")
            }
            override fun shouldOverrideUrlLoading(v: WebView, request: WebResourceRequest): Boolean =
                request.url.toString() != url
            override fun shouldInterceptRequest(v: WebView, request: WebResourceRequest): WebResourceResponse? {
                val target = request.url.toString()
                if (target.startsWith(assetPrefix)) {
                    Log.i("WordPdfPerf", "id=$correlationId phase=asset_request path=${request.url.path}")
                }
                if (target.startsWith(prefix) || target.startsWith(assetPrefix) ||
                    target.startsWith("blob:") || target.startsWith("data:")) return null
                return WebResourceResponse("text/plain", "UTF-8", 403, "Offline only", emptyMap(), ByteArrayInputStream(byteArrayOf()))
            }
        }
        webViewSetupMs = elapsedMs(phase)
        phase = System.nanoTime()
        (activity.window.decorView as ViewGroup).addView(view, 0, FrameLayout.LayoutParams(1200, 1600))
        view.layout(0, 0, 1200, 1600)
        webViewAttachMs = elapsedMs(phase)
        phase = System.nanoTime()
        view.loadUrl(url)
        loadInitiatedMs = elapsedMs(phase)
        Log.i("WordPdfPerf", "id=$correlationId phase=webview_setup createMs=$webViewCreateMs configureMs=$webViewSetupMs attachMs=$webViewAttachMs loadCallMs=$loadInitiatedMs")
    }
    private fun receive(message: String) {
        if (done) return
        try {
            val value = JSONObject(message)
            Log.i("WordPdfPerf", "id=$correlationId phase=bridge_receive messageId=${value.optString("cid")} type=${value.optString("type")}")
            require(value.optString("cid") == correlationId)
            when (value.getString("type")) {
                "error" -> {
                    val code = value.optString("code")
                    Log.e("WordPdfPerf", "id=$correlationId phase=web_error code=$code detail=${value.optString("detail")}")
                    fail(if (code in setOf("pdfLayoutUnavailable", "pdfLayoutTimeout",
                        "pdfImageUnavailable", "pdfCanvasUnsupported", "pdfInkAnchorMissing",
                        "pdfEmptyPage")) code else "pdfRenderFailed")
                }
                "ready" -> {
                    pages = value.getJSONArray("pages")
                    val metrics = value.optJSONObject("metrics")
                    webMetrics = listOf("documentFetchMs", "documentBlobMs", "constructionMs",
                        "superdocReadyMs", "printPrepMs", "layoutWaitMs", "fontWaitMs",
                        "imageDecodeMs", "snapshotMs", "assetMaxLoadMs", "assetTransferBytes",
                        "assetResourceCount", "fontsJsLoadMs", "fontsJsTransferBytes").mapNotNull { key ->
                        metrics?.let { if (it.has(key)) key to it.optDouble(key) else null }
                    }.toMap()
                    require(pages.length() in 1..500)
                    for (i in 0 until pages.length()) {
                        val page = pages.getJSONObject(i)
                        require(page.getDouble("width") in 1.0..20000.0 && page.getDouble("height") in 1.0..20000.0)
                    }
                    if (firstPageOnly) pages = JSONArray().put(pages.getJSONObject(0))
                    layoutMs = (System.nanoTime() - start) / 1000000
                    readyMs = elapsedMs(start)
                    Log.i("WordPdfPerf", "id=$correlationId phase=web_ready ms=$readyMs webMetrics=$webMetrics pages=${pages.length()}")
                    progress(0, pages.length())
                    prepare()
                }
                "page" -> {
                    require(value.getInt("index") == index && printer == null)
                    pageBridgeMs = value.optDouble("webPagePrepMs").toLong()
                    val size = pages.getJSONObject(index)
                    val file = File(root, "page-$index.pdf")
                    val current = WordPdfPagePrinter(); printer = current
                    current.print(web!!, size.getDouble("width"), size.getDouble("height"), file) { ok, printLayoutMs, printWriteMs ->
                        if (!done) {
                            printer = null
                            pageMetrics.add(mapOf("index" to index.toLong(), "webPagePrepMs" to pageBridgeMs,
                                "printLayoutMs" to printLayoutMs, "printWriteMs" to printWriteMs))
                            Log.i("WordPdfPerf", "id=$correlationId phase=page index=$index webPrepMs=$pageBridgeMs printLayoutMs=$printLayoutMs printWriteMs=$printWriteMs")
                            if (!ok) fail("pdfPrintFailed") else {
                                index++; progress(index, pages.length()); prepare()
                            }
                        }
                    }
                }
            }
        } catch (error: Exception) {
            Log.e("WordPdfPerf", "id=$correlationId phase=bridge_error type=${error.javaClass.simpleName} detail=${error.message}", error)
            fail("pdfRenderFailed")
        }
    }
    private fun prepare() {
        if (index < pages.length()) {
            web?.evaluateJavascript("window.wordPdf.page($index)", null)
            return
        }
        io.execute {
            try {
                val readStarted = System.nanoTime()
                val data = (0 until pages.length()).map { File(root, "page-$it.pdf").readBytes() }
                fileReadMs = (System.nanoTime() - readStarted) / 1000000
                handler.post {
                    if (!done) {
                        val output = mutableMapOf<String, Any>(
                            "pages" to data,
                            "layoutMs" to layoutMs,
                            "renderMs" to (System.nanoTime() - start) / 1000000 - layoutMs,
                            "webViewCreateMs" to webViewCreateMs,
                            "webViewSetupMs" to webViewSetupMs,
                            "webViewAttachMs" to webViewAttachMs,
                            "loadInitiatedMs" to loadInitiatedMs,
                            "pageStartedMs" to pageStartedMs,
                            "pageFinishedMs" to pageFinishedMs,
                            "webReadyMs" to readyMs,
                            "pageFileReadMs" to fileReadMs,
                            "pageWebPrepTotalMs" to pageMetrics.sumOf { it["webPagePrepMs"] ?: 0L },
                            "pagePrintLayoutTotalMs" to pageMetrics.sumOf { it["printLayoutMs"] ?: 0L },
                            "pagePrintWriteTotalMs" to pageMetrics.sumOf { it["printWriteMs"] ?: 0L },
                            "pageMetrics" to pageMetrics,
                        )
                        webMetrics.forEach { (name, value) -> output["web_$name"] = value }
                        result.success(output)
                        Log.i("WordPdfPerf", "id=$correlationId phase=job_complete totalMs=${elapsedMs(start)} pages=${pages.length()} fileReadMs=$fileReadMs")
                        cleanup()
                    }
                }
            } catch (_: Exception) { handler.post { fail("pdfStorageFailed") } }
        }
    }
    fun cancel() { fail("pdfCancelled") }
    private fun fail(code: String) {
        if (done) return
        Log.e("WordPdfPerf", "id=$correlationId phase=job_failed code=$code elapsedMs=${elapsedMs(start)}")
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
    private fun elapsedMs(from: Long) = (System.nanoTime() - from) / 1000000
}
