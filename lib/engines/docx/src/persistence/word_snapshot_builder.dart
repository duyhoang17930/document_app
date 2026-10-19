import 'dart:io';
import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:xml/xml.dart';
import '../docx_document.dart';
import '../docx_export_preserver.dart';
import '../docx_preservation_failure.dart';
import '../docx_validation.dart';
import '../drawing/docx_drawing_codec.dart';
import '../drawing/word_drawing_object.dart';
import 'word_draft_store.dart';

class WordSnapshotEdits {
  const WordSnapshotEdits(this.ink, this.previews, this.sources, this.stamps);
  final String ink;
  final List<DrawingPreview> previews;
  final Map<String, String> sources;
  final Map<String, int> stamps;
}

class WordSnapshotInput {
  const WordSnapshotInput({
    this.path,
    this.bytes,
    this.source,
    this.sourcePath,
    this.tracking,
    this.edits,
  });
  final String? path, sourcePath;
  final Uint8List? bytes, source;
  final bool? tracking;
  final WordSnapshotEdits? edits;
}

class WordSnapshotResult {
  const WordSnapshotResult(this.bytes, this.metrics);
  final Uint8List bytes;
  final Map<String, int> metrics;
}

/// Worker entry point. Read staging inside the worker, never decode a full
/// bridge string or materialize the raw upload on Flutter's UI isolate.
Future<WordSnapshotResult> buildWordSnapshot(
  WordSnapshotInput input, {
  void Function(String)? onPhase,
}) async {
  final watch = Stopwatch()..start();
  final metrics = <String, int>{};
  var phase = 'input-validation';
  onPhase?.call(phase);
  try {
    final bytes = input.bytes ?? await File(input.path!).readAsBytes();
    // The exporter projection can omit an opaque source part while retaining
    // its relationship. Verify ZIP/CRC and XML syntax before preservation;
    // check all references on the fully reconstructed final candidate below.
    final exportContext = PreservationContext()..operation = 'export-open';
    final package = exportContext.run(
      () => OoxmlPackage.open(
        bytes,
        verify: true,
        diagnostics: exportContext.opening,
      ),
    );
    for (final required in [
      '[Content_Types].xml',
      'word/document.xml',
      '_rels/.rels',
    ]) {
      if (!package.partNames.contains(required)) {
        throw const FormatException('Invalid DOCX envelope');
      }
    }
    for (final name in package.partNames) {
      if (name.endsWith('.xml') || name.endsWith('.rels')) {
        package.readXml(name);
      }
    }
    metrics['inputBytes'] = bytes.length;
    metrics['parts'] = package.partNames.length;
    metrics['uncompressedBytes'] = package.uncompressedBytes;
    metrics['inputValidationMs'] = watch.elapsedMilliseconds;
    phase = 'preservation';
    onPhase?.call(phase);
    if (input.source != null || input.sourcePath != null) {
      final sourceBytes =
          input.source ?? await File(input.sourcePath!).readAsBytes();
      final context = PreservationContext()..operation = 'source-open';
      preserveDocxExportPackage(
        context.run(
          () => OoxmlPackage.open(
            sourceBytes,
            verify: true,
            diagnostics: context.opening,
          ),
        ),
        package,
      );
    }
    metrics['preservationEndMs'] = watch.elapsedMilliseconds;
    phase = 'snapshot';
    onPhase?.call(phase);
    if (input.tracking != null) {
      DocxDocument(package).setTrackChanges(input.tracking!);
    }
    final edits = input.edits;
    if (edits != null) {
      encodeDrawingPackage(package, edits.ink, edits.previews);
      writeDrawingObjectSourcesPackage(package, edits.sources);
      stampWordPackage(package, edits.stamps);
    }
    metrics['mutationsEndMs'] = watch.elapsedMilliseconds;
    phase = 'encode';
    onPhase?.call(phase);
    final unchanged =
        input.source == null &&
        input.sourcePath == null &&
        input.tracking == null &&
        edits == null;
    final output = unchanged ? bytes : package.encode();
    metrics['encodeEndMs'] = watch.elapsedMilliseconds;
    phase = 'validation';
    onPhase?.call(phase);
    validateDocxBytes(output); // Final candidate, not just the original export.
    metrics['totalMs'] = watch.elapsedMilliseconds;
    metrics['outputBytes'] = output.length;
    metrics['zipEncodes'] = unchanged ? 0 : 1;
    return WordSnapshotResult(output, metrics);
  } catch (error, stack) {
    throw WordSnapshotFailure(
      phase,
      error,
      // Frames only; exception text may contain XML or paths.
      stack
          .toString()
          .split('\n')
          .where((s) => s.trimLeft().startsWith('#'))
          .take(12)
          .join('\n'),
    );
  }
}

/// Deterministic package errors should wait for an edit/manual retry rather
/// than repeatedly exporting the same invalid structure in the background.
class WordSnapshotFailure extends StateError {
  WordSnapshotFailure(this.phase, this.cause, this.frames)
    : super('Word snapshot failed in $phase');
  final Object cause;
  String get errorType => cause.runtimeType.toString();
  PreservationFailure? get preservationFailure =>
      cause is PreservationFailure ? cause as PreservationFailure : null;
  String? get failureCode =>
      preservationFailure?.code ??
      switch (cause) {
        FileSystemException() => 'file-io',
        TimeoutException() => 'timeout',
        FileTooLargeFailure() => 'resource-limit',
        CorruptFileFailure() => 'corrupt-package',
        XmlParserException() => 'xml-parse',
        FormatException() => 'invalid-format',
        _ => null,
      };
  final String phase, frames;
  bool get deterministic =>
      cause is! FileSystemException &&
      cause is! TimeoutException &&
      const {
        'input-validation',
        'preservation',
        'snapshot',
        'validation',
      }.contains(phase);
  @override
  String toString() => 'WordSnapshotFailure($phase, $errorType)';
}

/// Bounded, killable worker: timing out cannot leave a package worker using RAM
/// indefinitely. It owns only the disposable candidate, never the source file.
Future<WordSnapshotResult> runWordSnapshot(
  WordSnapshotInput input, {
  void Function(String)? onPhase,
  Duration timeout = const Duration(minutes: 2),
}) async {
  final port = ReceivePort();
  Isolate? worker;
  var closed = false;
  try {
    final result = Completer<WordSnapshotResult>();
    port.listen((dynamic message) {
      final values = message as List;
      if (values[0] == 'phase') {
        onPhase?.call(values[1] as String);
      } else if (!result.isCompleted && values[0] == 'ok') {
        result.complete(values[1] as WordSnapshotResult);
      } else if (!result.isCompleted) {
        result.completeError(
          values[1] as Object,
          StackTrace.fromString(values[2] as String),
        );
      }
    });
    unawaited(
      Isolate.spawn(_snapshotWorker, (port.sendPort, input)).then<void>(
        (started) {
          if (closed) {
            started.kill(priority: Isolate.immediate);
          } else {
            worker = started;
          }
        },
        onError: (Object error, StackTrace stack) {
          if (!closed && !result.isCompleted) {
            result.completeError(error, stack);
          }
        },
      ),
    );
    return await result.future.timeout(timeout);
  } finally {
    closed = true;
    worker?.kill(priority: Isolate.immediate);
    port.close();
  }
}

Future<void> _snapshotWorker((SendPort, WordSnapshotInput) args) async {
  try {
    final result = await buildWordSnapshot(
      args.$2,
      onPhase: (phase) => args.$1.send(['phase', phase]),
    );
    args.$1.send(['ok', result]);
  } catch (error, stack) {
    args.$1.send(['error', error, stack.toString()]);
  }
}
