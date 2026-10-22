package com.example.document_app

import android.app.Activity
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.view.WindowInsets
import android.view.WindowInsetsAnimationControlListener
import android.view.WindowInsetsAnimationController
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Ends the IME transition before Flutter opens the font sheet. */
class WordKeyboardChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "document_app/word_keyboard")
    private val handler = Handler(Looper.getMainLooper())
    private var cancelPending: (() -> Unit)? = null

    init {
        channel.setMethodCallHandler { call, result ->
            if (call.method == "hideImmediately") hideImmediately(result)
            else result.notImplemented()
        }
    }

    private fun hideImmediately(result: MethodChannel.Result) {
        cancelPending?.invoke()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            result.success(false)
            return
        }
        val view = activity.window.decorView
        val insets = view.rootWindowInsets
        val windowController = view.windowInsetsController
        if (insets == null || windowController == null) {
            result.success(false)
            return
        }
        if (!insets.isVisible(WindowInsets.Type.ime())) {
            result.success(true)
            return
        }
        val cancellation = CancellationSignal()
        var completed = false
        lateinit var timeout: Runnable
        fun reply(hidden: Boolean) {
            if (completed) return
            completed = true
            handler.removeCallbacks(timeout)
            cancelPending = null
            result.success(hidden)
        }
        timeout = Runnable {
            cancellation.cancel()
            reply(false)
        }
        cancelPending = {
            cancellation.cancel()
            reply(false)
        }
        // Some IMEs cannot grant control. Fall back to regular dismissal rather
        // than leaving the font action waiting for an unavailable controller.
        handler.postDelayed(timeout, 150)
        try {
            windowController.controlWindowInsetsAnimation(
                WindowInsets.Type.ime(), 0L, null, cancellation,
                object : WindowInsetsAnimationControlListener {
                    override fun onReady(controller: WindowInsetsAnimationController, types: Int) {
                        if (completed) return
                        controller.setInsetsAndAlpha(controller.hiddenStateInsets, 0f, 1f)
                        controller.finish(false)
                        reply(true)
                    }

                    override fun onFinished(controller: WindowInsetsAnimationController) {
                        reply(true)
                    }

                    override fun onCancelled(controller: WindowInsetsAnimationController?) {
                        reply(false)
                    }
                },
            )
        } catch (_: RuntimeException) {
            cancellation.cancel()
            reply(false)
        }
    }

    fun dispose() {
        cancelPending?.invoke()
        channel.setMethodCallHandler(null)
    }
}
