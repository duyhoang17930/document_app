package com.example.document_app

import android.os.Bundle
import android.os.CancellationSignal
import android.os.ParcelFileDescriptor
import android.print.PageRange
import android.print.PrintAttributes
import android.print.PrintDocumentAdapter
import android.print.PrintDocumentInfo
import android.print.WordPdfCallbacks
import android.webkit.WebView
import java.io.File
import kotlin.math.ceil

class WordPdfPagePrinter {
    private val signal = CancellationSignal()
    private var adapter: PrintDocumentAdapter? = null
    private var descriptor: ParcelFileDescriptor? = null
    fun cancel() { signal.cancel(); close() }
    private fun close() {
        try { descriptor?.close() } catch (_: Exception) {}
        descriptor = null
        try { adapter?.onFinish() } catch (_: Exception) {}
        adapter = null
    }
    fun print(web: WebView, width: Double, height: Double, file: File,
              finished: (Boolean, Long, Long) -> Unit) {
        val attrs = PrintAttributes.Builder()
            .setMediaSize(PrintAttributes.MediaSize("word", "Word page",
                ceil(width * 1000 / 96).toInt(), ceil(height * 1000 / 96).toInt()))
            .setResolution(PrintAttributes.Resolution("pdf", "PDF", 300, 300))
            .setMinMargins(PrintAttributes.Margins.NO_MARGINS)
            .setColorMode(PrintAttributes.COLOR_MODE_COLOR).build()
        val print = web.createPrintDocumentAdapter("Word page")
        adapter = print
        var phaseStartedAt = System.nanoTime()
        var layoutDurationMs = 0L
        fun done(ok: Boolean, writeDurationMs: Long = 0L) {
            close(); finished(ok && !signal.isCanceled, layoutDurationMs, writeDurationMs)
        }
        print.onStart()
        print.onLayout(null, attrs, signal, object : WordPdfCallbacks.Layout() {
            override fun onLayoutFinished(info: PrintDocumentInfo?, changed: Boolean) {
                layoutDurationMs = (System.nanoTime() - phaseStartedAt) / 1000000
                if (signal.isCanceled) { done(false); return }
                try {
                    descriptor = ParcelFileDescriptor.open(file,
                        ParcelFileDescriptor.MODE_CREATE or ParcelFileDescriptor.MODE_TRUNCATE or
                            ParcelFileDescriptor.MODE_READ_WRITE)
                    phaseStartedAt = System.nanoTime()
                    print.onWrite(arrayOf(PageRange.ALL_PAGES), descriptor!!, signal,
                        object : WordPdfCallbacks.Write() {
                            override fun onWriteFinished(pages: Array<out PageRange>?) { done(true, (System.nanoTime() - phaseStartedAt) / 1000000) }
                            override fun onWriteFailed(error: CharSequence?) { done(false, (System.nanoTime() - phaseStartedAt) / 1000000) }
                            override fun onWriteCancelled() { done(false, (System.nanoTime() - phaseStartedAt) / 1000000) }
                        })
                } catch (_: Exception) { done(false) }
            }
            override fun onLayoutFailed(error: CharSequence?) { done(false) }
            override fun onLayoutCancelled() { done(false) }
        }, Bundle())
    }
}
