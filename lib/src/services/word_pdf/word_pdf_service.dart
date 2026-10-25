import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:document_app/engines/docx/src/web/offline_word_server.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import '../office_pdf_exporter.dart';

import 'word_pdf_cancel.dart';
import 'word_pdf_codec.dart';
import 'word_pdf_desktop.dart';
import 'word_pdf_prepare.dart';
import 'word_pdf_progress.dart';
export 'word_pdf_cancel.dart';
export 'word_pdf_progress.dart';

typedef WordPdfMetrics = void Function(Map<String, num> metrics);

/// Converts an immutable, complete DOCX. It has no editor/file-library access
/// and cannot save the source, change a revision, selection, or undo history.
class WordPdfService {
  const WordPdfService();
  static const _channel = MethodChannel('document_app/word_pdf');
  static bool _busy = false;

  Future<Uint8List> convert(
    Uint8List snapshot, {
    WordPdfCancellation? cancellation,
    WordPdfMetrics? onMetrics,
    WordPdfProgressCallback? onProgress,
  }) async {
    if (_busy) throw StateError('pdfBusy');
    _busy = true;
    final watch = Stopwatch()..start();
    final cancel = cancellation ?? WordPdfCancellation();
    final bytes = Uint8List.fromList(snapshot);
    try {
      cancel.check();
      onProgress?.call(const WordPdfProgress(WordPdfStage.preparing));
      Uint8List output;
      if (Platform.isAndroid || Platform.isIOS) {
        output = await _native(bytes, cancel, onMetrics, onProgress);
      } else {
        onProgress?.call(const WordPdfProgress(WordPdfStage.rendering));
        cancel.check();
        final watch = Stopwatch()..start();
        final renderBytes = await compute(prepareWordPdfReview, bytes);
        cancel.check();
        try {
          output = await renderWordPdfDesktop(renderBytes, cancel);
        } on UnsupportedError {
          // LibreOffice is optional on desktop. Keep DOCX to PDF usable on
          // Windows and clean desktop environments through the bundled
          // exporter when the external renderer is unavailable.
          cancel.check();
          output = await OfficePdfExporter.word(
            DocxDocument(OoxmlPackage.open(renderBytes)),
          );
        }
        onMetrics?.call({'renderMs': watch.elapsedMilliseconds});
      }
      cancel.check();
      onProgress?.call(const WordPdfProgress(WordPdfStage.validating));
      await compute(validateWordPdf, output);
      cancel.check();
      onMetrics?.call({'totalMs': watch.elapsedMilliseconds});
      return output;
    } finally {
      _busy = false;
    }
  }

  Future<Uint8List> _native(
    Uint8List bytes,
    WordPdfCancellation cancel,
    WordPdfMetrics? metrics,
    WordPdfProgressCallback? progress,
  ) async {
    final prepareWatch = Stopwatch()..start();
    final prepared = await compute(prepareWordPdfDocument, bytes);
    final prepareMs = prepareWatch.elapsedMilliseconds;
    cancel.check();
    final server = OfflineWordServer(prepared.bytes, ink: prepared.ink);
    final id = '${DateTime.now().microsecondsSinceEpoch}';
    void Function()? unlisten;
    Future<void>? aborting;
    try {
      final serverWatch = Stopwatch()..start();
      await server.start();
      final serverStartMs = serverWatch.elapsedMilliseconds;
      cancel.check();
      Future<void> abort() async {
        try {
          await _channel
              .invokeMethod<void>('cancel', {'id': id})
              .timeout(const Duration(seconds: 2));
        } catch (_) {
          /* Cleanup cannot replace the render failure. */
        }
      }

      _channel.setMethodCallHandler((call) async {
        if (call.method != 'progress' || cancel.isCancelled) return;
        final update = WordPdfProgress.fromNative(call.arguments, id);
        if (update != null) progress?.call(update);
      });
      unlisten = cancel.listen(() {
        aborting ??= abort();
      });
      progress?.call(const WordPdfProgress(WordPdfStage.rendering));
      cancel.check();
      final nativeWatch = Stopwatch()..start();
      final render = _channel
          .invokeMapMethod<String, dynamic>('render', {
            'id': id,
            'url': server.uri.resolve('pdf.html').toString(),
          })
          .timeout(
            const Duration(minutes: 3),
            onTimeout: () async {
              await abort();
              throw TimeoutException('pdfTimeout');
            },
          );
      // A cancel request is not proof that native rendering has stopped. Wait
      // for its result/error (or bounded timeout), then discard any late bytes.
      final result = await render;
      final nativeElapsedMs = nativeWatch.elapsedMilliseconds;
      cancel.check();
      final pages = (result?['pages'] as List?)?.cast<Uint8List>();
      if (pages == null || pages.isEmpty) {
        throw const FormatException('pdfEmptyOutput');
      }
      progress?.call(const WordPdfProgress(WordPdfStage.validating));
      cancel.check();
      final watch = Stopwatch()..start();
      final output = await compute(assembleWordPdfPages, pages);
      final phases = <String, num>{
        'prepareMs': prepareMs,
        'serverStartMs': serverStartMs,
        'nativeElapsedMs': nativeElapsedMs,
        'layoutMs': (result?['layoutMs'] as num?) ?? 0,
        'renderMs': (result?['renderMs'] as num?) ?? 0,
        'mergeMs': watch.elapsedMilliseconds,
        'pages': pages.length,
      };
      for (final key in const [
        'documentFetchMs',
        'documentBlobMs',
        'constructionMs',
        'superdocReadyMs',
        'printPrepMs',
        'layoutWaitMs',
        'fontWaitMs',
        'imageDecodeMs',
        'snapshotMs',
      ]) {
        final value = result?['web_$key'];
        if (value is num) phases['web_$key'] = value;
      }
      metrics?.call(phases);
      return output;
    } on PlatformException catch (error) {
      if (error.code == 'pdfCancelled' || cancel.isCancelled) {
        throw const WordPdfCancelled();
      }
      rethrow;
    } finally {
      unlisten?.call();
      await aborting;
      _channel.setMethodCallHandler(null);
      await server.close();
    }
  }
}
