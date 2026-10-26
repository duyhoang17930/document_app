import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:xml/xml.dart';
import 'word_export_inbox.dart';

/// Serves bundled editor assets only on loopback. No document leaves the device.
class OfflineWordServer {
  OfflineWordServer(
    this.document, {
    this.ink,
    this.author = 'User',
    this.languageCode = 'en',
    this.initiallyEditing = true,
    this.exports,
  });
  final bool initiallyEditing;
  final WordExportInbox? exports;
  final String author;
  final String languageCode;
  final String? ink;
  final Uint8List document;
  static HttpServer? _sharedServer;
  static Future<HttpServer>? _binding;
  static final Map<String, OfflineWordServer> _sessions = {};
  static bool _retainedForApp = false;
  late final String _token;
  bool _tracking = false;
  bool _registered = false;
  Uri get uri => Uri.parse(
    'http://127.0.0.1:${_sharedServer!.port}/$_token/index.html?mode=${initiallyEditing ? 'editing' : 'viewing'}&tracking=${_tracking ? 1 : 0}&author=${Uri.encodeQueryComponent(author)}&lang=${Uri.encodeQueryComponent(languageCode)}',
  );

  /// Keeps one loopback origin alive while the app is open so the WebView can
  /// reuse immutable bundled editor assets across document sessions.
  static Future<void> retainForApp() async {
    _retainedForApp = true;
    await _ensureServer();
  }

  static Future<void> releaseForApp() async {
    _retainedForApp = false;
    await _closeIfIdle();
  }

  static Future<HttpServer> _ensureServer() async {
    final active = _sharedServer;
    if (active != null) return active;
    final pending = _binding;
    if (pending != null) return pending;
    final binding = _bindServer();
    _binding = binding;
    try {
      return await binding;
    } finally {
      if (identical(_binding, binding)) _binding = null;
    }
  }

  static Future<HttpServer> _bindServer() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    _sharedServer = server;
    server.listen((request) => unawaited(_dispatch(request)));
    return server;
  }

  static Future<void> _dispatch(HttpRequest request) async {
    final segments = request.uri.pathSegments;
    if (segments.length == 2 && segments.first == 'assets') {
      await _serveAsset(request, segments.last);
      return;
    }
    final session = segments.isEmpty ? null : _sessions[segments.first];
    if (session == null) {
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
      return;
    }
    await session._serve(request);
  }

  static Future<void> _serveAsset(HttpRequest request, String file) async {
    final response = request.response;
    try {
      if (request.method != 'GET' ||
          !RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(file) ||
          file == '.' ||
          file == '..') {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      response.headers.set(
        'Cache-Control',
        'public, max-age=31536000, immutable',
      );
      response.headers.set('X-Content-Type-Options', 'nosniff');
      final canCompress = file.endsWith('.js') || file.endsWith('.css');
      final useGzip = canCompress && _acceptsGzip(request);
      ByteData bytes;
      var compressed = false;
      if (useGzip) {
        try {
          bytes = await rootBundle.load('assets/word_editor/$file.gz');
          compressed = true;
        } on FlutterError {
          bytes = await rootBundle.load('assets/word_editor/$file');
        }
      } else {
        bytes = await rootBundle.load('assets/word_editor/$file');
      }
      response.headers.contentType = switch (file.split('.').last) {
        'html' => ContentType.html,
        'js' => ContentType('application', 'javascript'),
        'css' => ContentType('text', 'css'),
        'wasm' => ContentType('application', 'wasm'),
        _ => ContentType.binary,
      };
      if (canCompress) response.headers.set('Vary', 'Accept-Encoding');
      if (compressed) response.headers.set('Content-Encoding', 'gzip');
      final payload = bytes.buffer.asUint8List(
        bytes.offsetInBytes,
        bytes.lengthInBytes,
      );
      if (compressed && payload.lengthInBytes >= 128 * 1024) {
        debugPrint(
          '[WordAsset] gzip file=$file transferBytes=${payload.lengthInBytes}',
        );
      }
      response.add(payload);
    } catch (error) {
      debugPrint('[OfflineWordServer] Asset failure: ${error.runtimeType}.');
      response.statusCode = HttpStatus.notFound;
    } finally {
      await response.close();
    }
  }

  Future<void> start() async {
    _tracking = document.length < 64 * 1024
        ? _readReviewTracking(document)
        : await compute(_readReviewTracking, document);
    _token = List.generate(
      24,
      (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await _ensureServer();
    _sessions[_token] = this;
    _registered = true;
    exports?.origin = uri.origin;
  }

  Future<void> _serve(HttpRequest request) async {
    final response = request.response;
    try {
      response.headers.set('Cache-Control', 'no-store');
      response.headers.set('X-Content-Type-Options', 'nosniff');
      response.headers.set(
        'Content-Security-Policy',
        "default-src 'self' blob: data:; script-src 'self' blob: 'wasm-unsafe-eval'; "
            "style-src 'self' 'unsafe-inline'; img-src 'self' blob: data:; "
            "font-src 'self' blob: data:; connect-src 'self' blob:; "
            "worker-src 'self' blob:; frame-src 'none'; object-src 'none'; base-uri 'self'",
      );
      final segments = request.uri.pathSegments;
      if (segments.length == 2 &&
          segments.first == _token &&
          RegExp(r'^export-[0-9]+$').hasMatch(segments.last) &&
          exports != null) {
        await exports!.accept(request, int.parse(segments.last.substring(7)));
        return;
      }
      if (request.method != 'GET' ||
          segments.length != 2 ||
          segments.first != _token ||
          segments.last.contains('..')) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      final file = segments.last;
      if (file == 'ink.json') {
        response.headers.contentType = ContentType.json;
        response.add(utf8.encode(ink ?? '{"version":1,"strokes":[]}'));
        return;
      }
      if (file == 'document.docx') {
        response.headers.contentType = ContentType(
          'application',
          'vnd.openxmlformats-officedocument.wordprocessingml.document',
        );
        response.add(document);
        return;
      }
      if (!RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(file)) {
        response.statusCode = HttpStatus.notFound;
        return;
      }
      final canCompress = file.endsWith('.js') || file.endsWith('.css');
      final useGzip = canCompress && _acceptsGzip(request);
      ByteData bytes;
      var compressed = false;
      if (useGzip) {
        try {
          bytes = await rootBundle.load('assets/word_editor/$file.gz');
          compressed = true;
        } on FlutterError {
          bytes = await rootBundle.load('assets/word_editor/$file');
        }
      } else {
        bytes = await rootBundle.load('assets/word_editor/$file');
      }
      response.headers.contentType = switch (file.split('.').last) {
        'html' => ContentType.html,
        'js' => ContentType('application', 'javascript'),
        'css' => ContentType('text', 'css'),
        'wasm' => ContentType('application', 'wasm'),
        _ => ContentType.binary,
      };
      if (canCompress) response.headers.set('Vary', 'Accept-Encoding');
      if (compressed) response.headers.set('Content-Encoding', 'gzip');
      final payload = bytes.buffer.asUint8List(
        bytes.offsetInBytes,
        bytes.lengthInBytes,
      );
      if (compressed && payload.lengthInBytes >= 128 * 1024) {
        debugPrint(
          '[WordAsset] gzip file=$file transferBytes=${payload.lengthInBytes}',
        );
      }
      response.add(payload);
    } catch (error) {
      debugPrint('[OfflineWordServer] Asset failure: ${error.runtimeType}.');
      response.statusCode = HttpStatus.notFound;
    } finally {
      await response.close();
    }
  }

  Future<void> close() async {
    if (_registered && identical(_sessions[_token], this)) {
      _sessions.remove(_token);
      _registered = false;
    }
    await _closeIfIdle();
  }

  static Future<void> _closeIfIdle() async {
    if (_retainedForApp || _sessions.isNotEmpty) return;
    final server = _sharedServer;
    if (server == null) return;
    _sharedServer = null;
    await server.close(force: true);
  }
}

bool _acceptsGzip(HttpRequest request) {
  final accepted = request.headers.value(HttpHeaders.acceptEncodingHeader);
  if (accepted == null) return false;
  for (final value in accepted.split(',')) {
    final parameters = value.trim().split(';');
    if (parameters.first.trim().toLowerCase() != 'gzip') continue;
    final quality = parameters
        .skip(1)
        .map((parameter) {
          final parts = parameter.trim().split('=');
          return parts.length == 2 && parts.first.trim() == 'q'
              ? double.tryParse(parts.last.trim())
              : null;
        })
        .whereType<double>()
        .firstOrNull;
    return quality == null || quality > 0;
  }
  return false;
}

bool _readReviewTracking(Uint8List bytes) {
  // The editor needs only one small settings entry. OoxmlPackage.open would
  // decompress every image and embedded object just to read trackRevisions.
  final archive = ZipDecoder().decodeBytes(bytes);
  final relationships = archive
      .findFile('word/_rels/document.xml.rels')
      ?.readBytes();
  if (relationships == null) return false;
  final rels = XmlDocument.parse(utf8.decode(relationships)).rootElement;
  final settingsRelation = rels.childElements.where((element) {
    return (element.getAttribute('Type') ?? '').endsWith('/settings') &&
        element.getAttribute('TargetMode') != 'External';
  }).firstOrNull;
  final target = settingsRelation?.getAttribute('Target');
  if (target == null) return false;
  final settingsPath = Uri.parse(
    'word/document.xml',
  ).resolve(target).path.replaceFirst(RegExp(r'^/'), '');
  final settings = archive.findFile(settingsPath)?.readBytes();
  if (settings == null) return false;
  final root = XmlDocument.parse(utf8.decode(settings)).rootElement;
  final tracking = root.childElements
      .where(
        (element) =>
            element.name.local == 'trackRevisions' &&
            element.name.namespaceUri ==
                'http://schemas.openxmlformats.org/wordprocessingml/2006/main',
      )
      .firstOrNull;
  final value = tracking?.attributes
      .where((attribute) => attribute.name.local == 'val')
      .firstOrNull
      ?.value
      .toLowerCase();
  return tracking != null && !{'0', 'false', 'off'}.contains(value);
}
