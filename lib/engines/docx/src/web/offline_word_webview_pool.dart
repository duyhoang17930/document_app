import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'offline_word_server.dart';

/// Initializes the platform WebView during the app splash, ahead of the first
/// Word document open. The warmed controller is consumed by the first surface.
final class OfflineWordWebViewPool {
  OfflineWordWebViewPool._();

  static WebViewController? _warmedController;
  static Future<void>? _warming;

  static bool get _supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<void> prewarm() async {
    if (!_supported || _warmedController != null) return;
    final pending = _warming;
    if (pending != null) return pending;

    final watch = Stopwatch()..start();
    final warming = _createController().then((controller) async {
      try {
        await OfflineWordServer.retainForApp();
      } catch (_) {
        // Word still opens with a session-scoped server if app caching fails.
      }
      // Materialize the native WebView and start its renderer before the first
      // Word open. The document URL replaces this blank page on acquire.
      await controller.loadRequest(Uri.parse('about:blank'));
      _warmedController = controller;
    });
    _warming = warming;
    try {
      await warming;
      debugPrint(
        '[WordWebViewWarmup] ready elapsedMs=${watch.elapsedMilliseconds}',
      );
    } catch (error) {
      debugPrint('[WordWebViewWarmup] failed errorType=${error.runtimeType}');
    } finally {
      if (identical(_warming, warming)) _warming = null;
    }
  }

  static Future<WebViewController> acquire() async {
    final pending = _warming;
    if (pending != null) {
      try {
        await pending;
      } catch (_) {
        // If warm-up failed, create a fresh controller for this document.
      }
    }
    final warmed = _warmedController;
    if (warmed != null) {
      _warmedController = null;
      debugPrint('[WordWebViewWarmup] reused');
      return warmed;
    }
    return _createController();
  }

  static Future<WebViewController> _createController() async {
    final controller = WebViewController();
    await controller.setBackgroundColor(const Color(0xFFF3F2F1));
    await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
    return controller;
  }

  static Future<void> release() async {
    final pending = _warming;
    if (pending != null) {
      try {
        await pending;
      } catch (_) {
        // App shutdown must not wait on an optional WebView warm-up failure.
      }
    }
    _warmedController = null;
    await OfflineWordServer.releaseForApp();
  }
}
