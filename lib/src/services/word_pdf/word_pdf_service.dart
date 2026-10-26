import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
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
typedef WordPdfCorrelationCallback = void Function(String id);

String _wordPdfSnapshotHash(Uint8List bytes) =>
    sha256.convert(bytes).toString();

/// Converts an immutable, complete DOCX. It has no editor/file-library access
/// and cannot save the source, change a revision, selection, or undo history.
class WordPdfService {
  const WordPdfService();
  static const _channel = MethodChannel('document_app/word_pdf');
  static const _cacheVersion = 'superdoc-1.47.2-word-pdf-v2';
  static const _maxCachedPdfBytes = 8 * 1024 * 1024;
  static bool _busy = false;
  static String? _cachedSnapshotKey;
  static Uint8List? _cachedPdf;
  static int _cachedPageCount = 0;

  Future<Uint8List> convert(
    Uint8List snapshot, {
    WordPdfCancellation? cancellation,
    WordPdfMetrics? onMetrics,
    WordPdfCorrelationCallback? onCorrelationId,
    WordPdfProgressCallback? onProgress,
  }) async {
    if (_busy) throw StateError('pdfBusy');
    _busy = true;
    final watch = Stopwatch()..start();
    final id = '${DateTime.now().microsecondsSinceEpoch}';
    onCorrelationId?.call(id);
    final cancel = cancellation ?? WordPdfCancellation();
    final bytes = Uint8List.fromList(snapshot);
    try {
      cancel.check();
      onProgress?.call(const WordPdfProgress(WordPdfStage.preparing));
      final hashWatch = Stopwatch()..start();
      final digest = bytes.length < 256 * 1024
          ? _wordPdfSnapshotHash(bytes)
          : await compute(_wordPdfSnapshotHash, bytes);
      final snapshotKey = '$_cacheVersion:$digest';
      final cached = _cachedSnapshotKey == snapshotKey ? _cachedPdf : null;
      final hashMs = hashWatch.elapsedMilliseconds;
      debugPrint(
        '[WordPdfPerf] id=$id phase=snapshot_hash ms=$hashMs bytes=${bytes.lengthInBytes} cacheHit=${cached != null ? 1 : 0}',
      );
      if (cached != null) {
        cancel.check();
        onProgress?.call(const WordPdfProgress(WordPdfStage.validating));
        cancel.check();
        onMetrics?.call({
          'cacheHit': 1,
          'snapshotHashMs': hashMs,
          'pages': _cachedPageCount,
          'totalMs': watch.elapsedMilliseconds,
        });
        return Uint8List.fromList(cached);
      }
      _cachedSnapshotKey = null;
      _cachedPdf = null;
      _cachedPageCount = 0;
      onMetrics?.call({'cacheHit': 0, 'snapshotHashMs': hashMs});

      Uint8List output;
      var pageCount = 0;
      var validatedByNativeAssembler = false;
      if (Platform.isAndroid || Platform.isIOS) {
        final native = await _native(bytes, id, cancel, onMetrics, onProgress);
        output = native.$1;
        pageCount = native.$2;
        validatedByNativeAssembler = true;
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
      if (!validatedByNativeAssembler) {
        pageCount = await compute(validateWordPdf, output);
      }
      cancel.check();
      if (output.lengthInBytes <= _maxCachedPdfBytes) {
        _cachedSnapshotKey = snapshotKey;
        _cachedPdf = Uint8List.fromList(output);
        _cachedPageCount = pageCount;
      }
      onMetrics?.call({'totalMs': watch.elapsedMilliseconds});
      return output;
    } finally {
      _busy = false;
    }
  }

  Future<(Uint8List, int)> _native(
    Uint8List bytes,
    String id,
    WordPdfCancellation cancel,
    WordPdfMetrics? metrics,
    WordPdfProgressCallback? progress,
  ) async {
    final prepareWatch = Stopwatch()..start();
    final prepared = await compute(prepareWordPdfDocument, bytes);
    final prepareMs = prepareWatch.elapsedMilliseconds;
    debugPrint(
      '[WordPdfPerf] id=$id phase=prepare_document ms=$prepareMs bytes=${bytes.lengthInBytes}',
    );
    cancel.check();
    final server = OfflineWordServer(prepared.bytes, ink: prepared.ink);
    void Function()? unlisten;
    Future<void>? aborting;
    try {
      final serverWatch = Stopwatch()..start();
      await server.start();
      final serverStartMs = serverWatch.elapsedMilliseconds;
      debugPrint('[WordPdfPerf] id=$id phase=server_start ms=$serverStartMs');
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
            'url': server.uri.resolve('pdf.html?cid=$id').toString(),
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
      debugPrint(
        '[WordPdfPerf] id=$id phase=native_round_trip ms=$nativeElapsedMs',
      );
      cancel.check();
      final pages = (result?['pages'] as List?)?.cast<Uint8List>();
      if (pages == null || pages.isEmpty) {
        throw const FormatException('pdfEmptyOutput');
      }
      progress?.call(const WordPdfProgress(WordPdfStage.validating));
      cancel.check();
      final watch = Stopwatch()..start();
      final assembly = await compute(assembleWordPdfPagesWithMetrics, pages);
      final output = assembly['bytes']! as Uint8List;
      final assemblyIsolateMs = watch.elapsedMilliseconds;
      final phases = <String, num>{
        'prepareMs': prepareMs,
        'serverStartMs': serverStartMs,
        'nativeElapsedMs': nativeElapsedMs,
        'layoutMs': (result?['layoutMs'] as num?) ?? 0,
        'renderMs': (result?['renderMs'] as num?) ?? 0,
        'assemblyIsolateMs': assemblyIsolateMs,
        'pageValidationMs': assembly['pageValidationMs']! as int,
        'mergeMs': assembly['mergeMs']! as int,
        'outputValidationMs': assembly['outputValidationMs']! as int,
        'outputBytes': output.lengthInBytes,
        'pages': pages.length,
      };
      for (final key in const [
        'webViewCreateMs',
        'webViewSetupMs',
        'webViewAttachMs',
        'loadInitiatedMs',
        'pageStartedMs',
        'pageFinishedMs',
        'webReadyMs',
        'pageFileReadMs',
        'pageWebPrepTotalMs',
        'pagePrintLayoutTotalMs',
        'pagePrintWriteTotalMs',
      ]) {
        final value = result?[key];
        if (value is num) phases['native_$key'] = value;
      }
      final pageMetrics = result?['pageMetrics'];
      if (pageMetrics is List) {
        debugPrint(
          '[WordPdfPerf] id=$id phase=page_details metrics=$pageMetrics',
        );
      }
      debugPrint(
        '[WordPdfPerf] id=$id phase=assembly isolateMs=$assemblyIsolateMs pageValidationMs=${phases['pageValidationMs']} mergeMs=${phases['mergeMs']} outputValidationMs=${phases['outputValidationMs']} bytes=${output.lengthInBytes} pages=${pages.length}',
      );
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
        'assetMaxLoadMs',
        'assetTransferBytes',
        'assetResourceCount',
        'fontsJsLoadMs',
        'fontsJsTransferBytes',
      ]) {
        final value = result?['web_$key'];
        if (value is num) phases['web_$key'] = value;
      }
      debugPrint(
        '[WordPdfPerf] id=$id phase=web_detail metrics=${phases.entries.where((entry) => entry.key.startsWith('web_')).toList()}',
      );
      metrics?.call(phases);
      debugPrint(
        '[WordPdfPerf] id=$id phase=complete totalNativeMs=$nativeElapsedMs totalMs=${prepareMs + serverStartMs + nativeElapsedMs + assemblyIsolateMs}',
      );
      return (output, pages.length);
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
