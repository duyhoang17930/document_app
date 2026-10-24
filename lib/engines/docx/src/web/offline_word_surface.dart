import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'offline_word_controller.dart';
import 'offline_word_server.dart';
import 'offline_word_webview_pool.dart';

class OfflineWordSurface extends StatefulWidget {
  const OfflineWordSurface({
    super.key,
    required this.bytes,
    required this.controller,
  });
  final Uint8List bytes;
  final OfflineWordController controller;

  @override
  State<OfflineWordSurface> createState() => _OfflineWordSurfaceState();
}

class _OfflineWordSurfaceState extends State<OfflineWordSurface>
    with WidgetsBindingObserver {
  final Stopwatch _openWatch = Stopwatch();
  late final OfflineWordServer _server;
  WebViewController? _webView;
  String? _error;
  bool _metricsPending = false;
  bool _pageFinished = false;
  bool _editorReadyLogged = false;

  void _logOpen(String phase) {
    debugPrint(
      '[WordWebViewOpen] $phase elapsedMs=${_openWatch.elapsedMilliseconds}',
    );
  }

  @override
  void initState() {
    super.initState();
    _openWatch.start();
    WidgetsBinding.instance.addObserver(this);
    _server = OfflineWordServer(
      widget.bytes,
      author: widget.controller.initialAuthor,
      languageCode: widget.controller.languageCode,
      initiallyEditing: widget.controller.editing,
      exports: widget.controller.exportInbox,
    );
    widget.controller.addListener(_onControllerChanged);
    _open();
  }

  void _onControllerChanged() {
    if (widget.controller.ready && !_editorReadyLogged) {
      _editorReadyLogged = true;
      _logOpen('editor_ready');
    }
    if (widget.controller.error != null && mounted) {
      setState(() => _error = widget.controller.error);
    }
  }

  Future<void> _open() async {
    try {
      await _server.start();
      _logOpen('local_server_started');
      if (!mounted) {
        await _server.close();
        return;
      }
      final controller = await OfflineWordWebViewPool.acquire();
      await controller.setOnConsoleMessage((message) {
        // Engine console messages can contain document text or package URLs.
        // Export diagnostics record only fixed phases/IDs and exception types.
        if (message.level == JavaScriptLogLevel.error) {
          debugPrint('[WordWebView] JavaScript console error.');
        }
      });
      await controller.addJavaScriptChannel(
        'WordBridge',
        onMessageReceived: (message) =>
            widget.controller.receive(message.message),
      );
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) {
            _pageFinished = true;
            _logOpen('html_page_finished');
            didChangeMetrics();
          },
          onNavigationRequest: (request) {
            final url = Uri.tryParse(request.url);
            return url?.origin == _server.uri.origin &&
                    url?.path == _server.uri.path
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onWebResourceError: (error) {
            debugPrint(
              '[WordWebView] Resource error code=${error.errorCode}, mainFrame=${error.isForMainFrame}.',
            );
            if (mounted && (error.isForMainFrame == true || _webView == null)) {
              setState(() => _error = 'Could not open the Word document.');
            }
          },
        ),
      );
      widget.controller.attach(
        controller.runJavaScript,
        exportBase: _server.uri,
      );
      _logOpen('webview_configured');
      await controller.loadRequest(_server.uri);
      _logOpen('load_request_returned');
      if (mounted) {
        setState(() => _webView = controller);
        // onPageFinished can arrive before _webView is assigned. Send the
        // first native viewport after the WebView is mounted as well, so
        // fit-width pagination receives the final host size on mobile.
        if (_pageFinished) didChangeMetrics();
      }
    } catch (error) {
      _logOpen('failed errorType=${error.runtimeType}');
      if (mounted) setState(() => _error = 'Could not open the Word document.');
    }
  }

  @override
  void didChangeMetrics() {
    if (_metricsPending) return;
    _metricsPending = true;
    // Android adjustResize and Flutter insets settle before the WebView's final
    // dimensions are available. JS coalesces this with visualViewport events.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _metricsPending = false;
      final controller = _webView;
      if (!mounted || controller == null) return;
      final keyboardVisible = View.of(context).viewInsets.bottom > 0;
      final box = context.findRenderObject();
      final origin = box is RenderBox ? box.localToGlobal(Offset.zero) : null;
      final view = View.of(context);
      final payload = jsonEncode({
        'keyboardVisible': keyboardVisible,
        'diagnosticsEnabled': kDebugMode,
        // Flutter logical pixels are diagnostic only. JS uses CSS viewport
        // geometry for scrolling, so keyboard insets are never deducted twice.
        'nativeViewport': {
          'left': origin?.dx,
          'top': origin?.dy,
          'width': box is RenderBox ? box.size.width : null,
          'height': box is RenderBox ? box.size.height : null,
          'keyboardInset': view.viewInsets.bottom / view.devicePixelRatio,
          'devicePixelRatio': view.devicePixelRatio,
        },
      });
      unawaited(
        controller
            .runJavaScript('window.wordEditor?.viewportChanged?.($payload);')
            .catchError((Object error) {
              if (mounted) {
                debugPrint(
                  '[WordWebView] Viewport synchronization unavailable.',
                );
              }
            }),
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(_onControllerChanged);
    unawaited(_server.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(child: Text(_error!));
    }
    if (_webView == null) {
      return const ColoredBox(
        color: Color(0xFFF3F2F1),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return ColoredBox(
      color: const Color(0xFFF3F2F1),
      child: WebViewWidget(controller: _webView!),
    );
  }
}
