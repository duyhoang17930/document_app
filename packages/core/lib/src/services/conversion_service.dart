import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../errors/core_failure.dart';

enum ConversionTarget { pdf, docx }

enum ConsentScope { networkConversion, cloudStorage, ocrProcessing }

final class ConversionRequest {
  const ConversionRequest({
    required this.bytes,
    required this.fileName,
    required this.target,
  });

  final Uint8List bytes;
  final String fileName;
  final ConversionTarget target;
}

final class ConversionResult {
  const ConversionResult({
    required this.bytes,
    required this.fileName,
    required this.mimeType,
    required this.provenance,
    this.isApproximate = false,
  });

  final Uint8List bytes;
  final String fileName;
  final String mimeType;
  final String provenance;
  final bool isApproximate;
}

abstract interface class ConversionService {
  Future<ConversionResult> convert(ConversionRequest request);
}

abstract interface class ConsentStore {
  Future<bool> isGranted(ConsentScope scope);

  Future<void> setGranted(ConsentScope scope, bool granted);
}

final class InMemoryConsentStore implements ConsentStore {
  final Map<ConsentScope, bool> _values = <ConsentScope, bool>{};

  @override
  Future<bool> isGranted(ConsentScope scope) async => _values[scope] ?? false;

  @override
  Future<void> setGranted(ConsentScope scope, bool granted) async {
    _values[scope] = granted;
  }
}

final class ConsentAwareConversionService implements ConversionService {
  const ConsentAwareConversionService({
    required this.delegate,
    required this.consentStore,
  });

  final ConversionService delegate;
  final ConsentStore consentStore;

  @override
  Future<ConversionResult> convert(ConversionRequest request) async {
    if (!await consentStore.isGranted(ConsentScope.networkConversion)) {
      throw const NetworkConsentRequiredFailure();
    }
    return delegate.convert(request);
  }
}

final class HttpConversionService implements ConversionService {
  HttpConversionService({
    required this.endpoint,
    this.timeout = const Duration(minutes: 2),
    HttpClient? client,
  }) : _client = client ?? HttpClient();

  final Uri endpoint;
  final Duration timeout;
  final HttpClient _client;

  @override
  Future<ConversionResult> convert(ConversionRequest request) async {
    _validateEndpoint();
    if (request.bytes.isEmpty) {
      throw const ConversionFailure('Cannot convert an empty document.');
    }

    final boundary =
        'DocumentApp-${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';
    final safeName = _safeFileName(request.fileName);
    final target = request.target.name;
    final header = utf8.encode(
      '--$boundary\r\n'
      'Content-Disposition: form-data; name="file"; filename="$safeName"\r\n'
      'Content-Type: application/octet-stream\r\n\r\n',
    );
    final fields = utf8.encode(
      '\r\n--$boundary\r\n'
      'Content-Disposition: form-data; name="target"\r\n\r\n'
      '$target\r\n'
      '--$boundary--\r\n',
    );

    try {
      final httpRequest = await _client.postUrl(endpoint).timeout(timeout);
      httpRequest.headers.contentType = ContentType(
        'multipart',
        'form-data',
        parameters: <String, String>{'boundary': boundary},
      );
      httpRequest.contentLength =
          header.length + request.bytes.length + fields.length;
      httpRequest.add(header);
      httpRequest.add(request.bytes);
      httpRequest.add(fields);
      final response = await httpRequest.close().timeout(timeout);
      final responseBytes = await _readBytes(response).timeout(timeout);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw ConversionFailure(
          'Conversion service returned HTTP ${response.statusCode}.',
        );
      }
      return ConversionResult(
        bytes: responseBytes,
        fileName: _outputName(request.fileName, request.target),
        mimeType: _mimeType(request.target),
        provenance: 'self-hosted-conversion-service',
        isApproximate: request.target == ConversionTarget.docx,
      );
    } on CoreFailure {
      rethrow;
    } on TimeoutException {
      throw const NetworkFailure('The conversion service timed out.');
    } on SocketException {
      throw const NetworkFailure('The conversion service is unavailable.');
    } finally {
      _client.close(force: true);
    }
  }

  void _validateEndpoint() {
    final localHost =
        endpoint.host == 'localhost' ||
        endpoint.host == '127.0.0.1' ||
        endpoint.host == '::1';
    if (endpoint.scheme != 'https' && !localHost) {
      throw const NetworkFailure('Conversion service must use HTTPS.');
    }
  }

  Future<Uint8List> _readBytes(HttpClientResponse response) async {
    final chunks = <int>[];
    await for (final chunk in response) {
      chunks.addAll(chunk);
    }
    return Uint8List.fromList(chunks);
  }

  String _safeFileName(String value) {
    final normalized = value.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    return normalized.isEmpty ? 'document' : normalized;
  }

  String _outputName(String source, ConversionTarget target) {
    final stem = source.replaceFirst(RegExp(r'\.[^.]+$'), '');
    return '$stem.${target.name}';
  }

  String _mimeType(ConversionTarget target) => switch (target) {
    ConversionTarget.pdf => 'application/pdf',
    ConversionTarget.docx =>
      'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  };
}
