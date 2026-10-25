package com.example.document_app

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ValueAnimator
import android.app.Activity
import android.graphics.Insets
import android.os.Build
import android.os.CancellationSignal
import android.os.Handler
import android.os.Looper
import android.view.WindowInsets
import android.view.WindowInsetsAnimationControlListener
import android.view.WindowInsetsAnimationController
import android.view.animation.AccelerateInterpolator
import android.view.animation.DecelerateInterpolator
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Controls IME transition with custom duration and easing (100ms / 0.1s). */
class WordKeyboardChannel(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "document_app/word_keyboard")
    private val handler = Handler(Looper.getMainLooper())
    private var cancelPending: (() -> Unit)? = null
    private var activeAnimator: ValueAnimator? = null

    init {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "hideImmediately" -> animateIme(show = false, duration = 100L, result)
                "hideAnimated" -> {
                    val duration = (call.argument<Int>("duration") ?: 100).toLong()
                    animateIme(show = false, duration = duration, result)
                }
                "showAnimated" -> {
                    val duration = (call.argument<Int>("duration") ?: 100).toLong()
                    animateIme(show = true, duration = duration, result)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun animateIme(show: Boolean, duration: Long, result: MethodChannel.Result) {
        cancelPending?.invoke()
        activeAnimator?.cancel()
        activeAnimator = null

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

        val isVisible = insets.isVisible(WindowInsets.Type.ime())
        if (!show && !isVisible) {
            result.success(true)
            return
        }
        if (show && isVisible) {
            result.success(true)
            return
        }

        val cancellation = CancellationSignal()
        var completed = false
        lateinit var timeout: Runnable

        fun reply(settled: Boolean) {
            if (completed) return
            completed = true
            handler.removeCallbacks(timeout)
            activeAnimator?.cancel()
            activeAnimator = null
            cancelPending = null
            result.success(settled)
        }

        timeout = Runnable {
            cancellation.cancel()
            reply(false)
        }
        cancelPending = {
            cancellation.cancel()
            activeAnimator?.cancel()
            activeAnimator = null
            reply(false)
        }

        handler.postDelayed(timeout, duration + 250L)

        try {
            windowController.controlWindowInsetsAnimation(
                WindowInsets.Type.ime(),
                duration,
                null,
                cancellation,
                object : WindowInsetsAnimationControlListener {
                    override fun onReady(controller: WindowInsetsAnimationController, types: Int) {
                        if (completed) return
                        val startBottom = controller.currentInsets.bottom
                        val endBottom = if (show) controller.shownStateInsets.bottom else controller.hiddenStateInsets.bottom

                        if (startBottom == endBottom || duration <= 0L) {
                            controller.setInsetsAndAlpha(
                                if (show) controller.shownStateInsets else controller.hiddenStateInsets,
                                if (show) 1f else 0f,
                                1f
                            )
                            controller.finish(show)
                            reply(true)
                            return
                        }

                        val animator = ValueAnimator.ofInt(startBottom, endBottom).apply {
                            this.duration = duration
                            this.interpolator = if (show) DecelerateInterpolator() else AccelerateInterpolator()
                            addUpdateListener { anim ->
                                if (completed) return@addUpdateListener
                                val current = anim.animatedValue as Int
                                val fraction = anim.animatedFraction
                                val alpha = if (show) fraction else (1f - fraction)
                                val currentInset = Insets.of(0, 0, 0, current)
                                controller.setInsetsAndAlpha(currentInset, alpha.coerceIn(0f, 1f), fraction)
                            }
                            addListener(object : AnimatorListenerAdapter() {
                                override fun onAnimationEnd(animation: Animator) {
                                    if (!completed) {
                                        controller.finish(show)
                                        reply(true)
                                    }
                                }
                            })
                        }
                        activeAnimator = animator
                        animator.start()
                    }

                    override fun onFinished(controller: WindowInsetsAnimationController) {
                        reply(true)
                    }

                    override fun onCancelled(controller: WindowInsetsAnimationController?) {
                        reply(false)
                    }
                }
            )
        } catch (_: RuntimeException) {
            cancellation.cancel()
            reply(false)
        }
    }

    fun dispose() {
        cancelPending?.invoke()
        activeAnimator?.cancel()
        activeAnimator = null
        channel.setMethodCallHandler(null)
    }
}
