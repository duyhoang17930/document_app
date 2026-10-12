import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'offline_word_controller.dart';
import 'offline_word_server.dart';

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

class _OfflineWordSurfaceState extends State<OfflineWordSurface> {
  late final OfflineWordServer _server;
  WebViewController? _webView;
  String? _error;

  @override
  void initState() {
    super.initState();
    _server = OfflineWordServer(widget.bytes);
    _open();
  }

  Future<void> _open() async {
    try {
      await _server.start();
      if (!mounted) {
        await _server.close();
        return;
      }
      final controller = WebViewController();
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      await controller.addJavaScriptChannel(
        'WordBridge',
        onMessageReceived: (message) =>
            widget.controller.receive(message.message),
      );
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final url = Uri.tryParse(request.url);
            return url?.origin == _server.uri.origin &&
                    url?.path == _server.uri.path
                ? NavigationDecision.navigate
                : NavigationDecision.prevent;
          },
          onWebResourceError: (error) {
            if (mounted && error.isForMainFrame == true) {
              setState(() => _error = error.description);
            }
          },
        ),
      );
      widget.controller.attach(controller.runJavaScript);
      await controller.loadRequest(_server.uri);
      if (mounted) setState(() => _webView = controller);
    } catch (error) {
      if (mounted) setState(() => _error = error.toString());
    }
  }

  @override
  void dispose() {
    unawaited(_server.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Center(child: Text('Could not open Word document: $_error'));
    }
    if (_webView == null) {
      return const Center(child: CircularProgressIndicator());
    }
    return WebViewWidget(controller: _webView!);
  }
}
