import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

/// One-use capability for a single export. Only the HTTP receiver streams;
/// SuperDoc still produces a complete Blob. No document bytes cross the bridge.
class WordExportInbox {
  WordExportInbox({this.maxBytes = 250 * 1024 * 1024});
  final int maxBytes;
  final String diagnosticSession =
      'word-${DateTime.now().microsecondsSinceEpoch}';
  final _watch = Stopwatch()..start();
  final List<Map<String, Object>> _trace = [];
  List<Map<String, Object>> get trace => List.unmodifiable(_trace);
  WordUploadFailure? failureFor(int id) => _slots[id]?.failure;

  void _record(
    int id,
    String event, {
    String phase = 'transport',
    int bytes = 0,
    Object? error,
  }) {
    final entry = <String, Object>{
      'sessionId': diagnosticSession,
      'requestId': id,
      'event': event,
      'phase': phase,
      'elapsedMs': _watch.elapsedMilliseconds,
      'bytes': bytes,
      if (error != null) 'errorType': error.runtimeType.toString(),
    };
    _trace.add(Map.unmodifiable(entry));
    if (_trace.length > 64) _trace.removeAt(0);
    if (kDebugMode) debugPrint('[WordUpload] ${jsonEncode(entry)}');
  }

  final String session = List.generate(
    24,
    (_) => Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
  ).join();
  final _slots = <int, _Upload>{};
  bool _closed = false;
  String? origin;
  Directory? _sourceDirectory;
  Future<String>? _sourceReady;

  Future<String> stageSource(List<int> bytes) {
    if (_closed) return Future.error(StateError('exportInboxClosed'));
    return _sourceReady ??= _stageSource(bytes).catchError((
      Object error,
      StackTrace stack,
    ) {
      _sourceReady = null;
      Error.throwWithStackTrace(error, stack);
    });
  }

  Future<String> _stageSource(List<int> bytes) async {
    if (_closed) throw StateError('exportInboxClosed');
    final directory = await Directory.systemTemp.createTemp(
      'word-export-source-',
    );
    try {
      if (_closed) throw StateError('exportInboxClosed');
      _sourceDirectory = directory;
      final file = File('${directory.path}/source.docx');
      await file.writeAsBytes(bytes, flush: true);
      if (_closed) throw StateError('exportInboxClosed');
      return file.path;
    } catch (_) {
      _sourceReady = null;
      try {
        await directory.delete(recursive: true);
      } on FileSystemException {
        /* Best effort on disposal. */
      }
      rethrow;
    }
  }

  void begin(int id) {
    if (_closed || _slots.isNotEmpty) throw StateError('exportInboxBusy');
    _slots[id] = _Upload();
  }

  Future<void> accept(HttpRequest request, int id) async {
    final slot = _slots[id];
    final requestOrigin = request.headers.value('origin');
    if (_closed ||
        slot == null ||
        slot.receiving ||
        slot.file != null ||
        request.headers.value('x-word-session') != session ||
        origin == null ||
        requestOrigin != origin ||
        request.method != 'POST') {
      request.response.statusCode = HttpStatus.forbidden;
      return;
    }
    final length = int.tryParse(request.headers.value('x-word-bytes') ?? '');
    final checksum = request.headers.value('x-word-sha256');
    if (length == null ||
        length <= 0 ||
        length > maxBytes ||
        request.contentLength != length ||
        checksum == null ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(checksum)) {
      slot.failure = (
        error: const FormatException('exportUploadMetadata'),
        stack: StackTrace.current,
        phase: 'transport-metadata',
      );
      _record(
        id,
        'upload-failed',
        phase: 'transport-metadata',
        error: slot.failure!.error,
      );
      request.response.statusCode = HttpStatus.badRequest;
      return;
    }
    slot.receiving = true;
    var received = 0;
    var phase = 'transport-stage';
    _record(id, 'upload-start', bytes: length);
    Directory? directory;
    RandomAccessFile? handle;
    try {
      directory = await Directory.systemTemp.createTemp('word-export-');
      final file = File('${directory.path}/candidate.docx');
      handle = await file.open(mode: FileMode.write);
      phase = 'transport-receive';
      // Await each write before reading the next network event: bounded receiver
      // buffers and TCP backpressure, rather than IOSink buffering a whole ZIP.
      await for (final chunk in request.timeout(const Duration(seconds: 30))) {
        received += chunk.length;
        if (_closed || !identical(_slots[id], slot) || received > length) {
          throw const FormatException('exportUploadLength');
        }
        phase = 'transport-write';
        await handle.writeFrom(chunk);
        phase = 'transport-receive';
      }
      phase = 'transport-flush';
      await handle.flush();
      await handle.close();
      handle = null;
      phase = 'transport-length';
      if (received != length) throw const FormatException('exportUploadLength');
      _record(id, 'upload-written', bytes: received);
      phase = 'transport-checksum';
      _record(id, 'checksum-start', phase: phase, bytes: received);
      final digest = await compute(_stagedChecksum, file.path);
      if (digest != checksum) {
        throw const FormatException('exportUploadChecksum');
      }
      if (_closed || !identical(_slots[id], slot)) {
        throw StateError('exportUploadClosed');
      }
      _record(id, 'upload-complete', bytes: received);
      slot.file = file;
      slot.bytes = received;
      slot.checksum = checksum;
      directory = null; // Slot now owns cleanup.
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({'id': id, 'bytes': received, 'sha256': checksum}),
      );
    } catch (error, stack) {
      slot.failure = (error: error, stack: stack, phase: phase);
      _record(id, 'upload-failed', phase: phase, bytes: received, error: error);
      request.response.statusCode = HttpStatus.badRequest;
    } finally {
      await handle?.close();
      if (directory != null) await directory.delete(recursive: true);
      slot.receiving = false;
    }
  }

  File completed(int id, int bytes, String checksum) {
    final slot = _slots[id];
    if (_closed ||
        slot?.file == null ||
        slot!.bytes != bytes ||
        slot.checksum != checksum) {
      throw StateError('exportUploadIncomplete');
    }
    return slot.file!;
  }

  Future<void> release(int id) async {
    final slot = _slots.remove(id);
    final file = slot?.file;
    if (file != null) {
      try {
        await file.parent.delete(recursive: true);
      } on FileSystemException catch (error) {
        _record(id, 'upload-cleanup-error', phase: 'cleanup', error: error);
      }
    }
    _record(id, 'upload-released', phase: 'cleanup');
  }

  Future<void> close() async {
    _closed = true;
    for (final id in _slots.keys.toList()) {
      await release(id);
    }
    final directory = _sourceDirectory;
    if (directory != null) {
      try {
        await directory.delete(recursive: true);
      } on FileSystemException {
        /* Already disposed / OS cache cleanup. */
      }
    }
  }
}

typedef WordUploadFailure = ({Object error, StackTrace stack, String phase});

class _Upload {
  WordUploadFailure? failure;
  bool receiving = false;
  File? file;
  int bytes = 0;
  String? checksum;
}

Future<String> _stagedChecksum(String path) async =>
    (await sha256.bind(File(path).openRead()).first).toString();
