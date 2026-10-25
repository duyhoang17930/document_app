import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'word_export_inbox.dart';
import '../persistence/word_snapshot_builder.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../drawing/word_drawing_model.dart';

import '../word_review.dart';

part 'offline_word_export_diagnostics.dart';
part 'offline_word_review.dart';
part 'offline_word_session.dart';

class WordExport {
  const WordExport(this.bytes, this.revision, {this.path});
  final String? path;
  final Uint8List bytes;
  final int revision;
}

/// Transport contract between the bundled DOCX engine and native file storage.
class OfflineWordController extends ChangeNotifier {
  OfflineWordController({
    Uint8List? sourceBytes,
    this.initialAuthor = 'User',
    this.languageCode = 'en',
    bool initiallyEditing = true,
  }) : _editing = initiallyEditing,
       _sourceBytes = sourceBytes == null
           ? null
           : Uint8List.fromList(sourceBytes);

  bool _editing;
  bool _modeChanging = false;
  bool _modeCertain = true;
  bool get modeCertain => _modeCertain;
  void _notifySession() => notifyListeners();
  bool get editing => _editing;
  bool get canEdit =>
      _modeCertain && _editing && !_modeChanging && !_disposed && ready;
  bool canUndo = false, canRedo = false;
  int _editEpoch = 0, _modeId = 0, _searchId = 0;
  final Map<int, Completer<bool>> _modeRequests = {};
  final Map<int, Completer<({int count, int index})>> _searchRequests = {};
  final String initialAuthor;
  final String languageCode;
  Uint8List? _sourceBytes;
  String? _sourcePath;
  bool _processingExport = false;
  bool _disposed = false;
  Future<void> Function(String)? _execute;
  Completer<WordExport>? _export;
  final exportInbox = WordExportInbox();
  String get diagnosticSession => exportInbox.diagnosticSession;
  Uri? _exportBase;
  int? _jsPendingId;
  void Function(String)? _onExportPhase;
  Future<WordSnapshotEdits> Function(int)? _captureSnapshotEdits;
  Future<WordSnapshotEdits>? _snapshotEdits;
  bool _snapshotBoundarySeen = false;
  bool? _snapshotTracking;
  int? _editorSnapshotRevision;
  Future<BytesBuilder> _legacyBytes = Future.value(BytesBuilder(copy: false));
  int _chunkCount = 0;
  int _legacyPendingChunks = 0;
  int _receivedBytes = 0;
  Timer? _phaseDeadline, _totalDeadline;
  Duration _responseTimeout = const Duration(seconds: 60);
  String? _deadlinePhase;

  void _armExportDeadline(String phase, Completer<WordExport> pending) {
    if (_deadlinePhase == phase) return;
    _deadlinePhase = phase;
    _phaseDeadline?.cancel();
    final limit = phase == 'transport' && _responseTimeout.inSeconds >= 30
        ? const Duration(seconds: 30)
        : _responseTimeout;
    _phaseDeadline = Timer(limit, () {
      if (!pending.isCompleted) {
        pending.completeError(TimeoutException('Word export $phase'));
      }
    });
  }

  final List<Map<String, Object>> _exportTrace = [];
  Stopwatch? _exportWatch;
  String _exportPhase = 'idle';
  List<Map<String, Object>> get exportTrace => List.unmodifiable(_exportTrace);
  bool get isExporting => _processingExport || _jsPendingId != null;
  int _requestId = 0;
  int _selectionRequestId = 0;
  final Map<int, Completer<String>> _selectionRequests = {};
  final Map<int, Completer<bool>> _mediaRequests = {};
  int _mediaRequestId = 0;
  final Map<int, Completer<bool>> _reviewRequests = {};
  int _reviewRequestId = 0;
  WordReviewState reviewState = const WordReviewState();
  bool? _reviewTrackingOverride;
  int _pageRequestId = 0;
  final Map<int, Completer<({int currentPage, int pageCount})>>
  _pageInfoRequests = {};
  final Map<int, Completer<bool>> _pageNavRequests = {};
  List<String> pagePreviewTexts = [];
  final Map<int, String> _pagePreviewTextByNumber = {};
  final Map<int, Uint8List> pagePreviewImages = {};
  int _thumbnailGeneration = -1;
  bool pagePreviewsFailed = false;
  Future<void> setPagePreviewsEnabled(bool value) async {
    if (_disposed || !ready || _execute == null) return;
    await _execute!('window.wordEditor.setPagePreviewsEnabled($value)');
  }

  Future<void> refreshPagePreviews() async {
    if (_disposed || !ready || _execute == null) return;
    await _execute!('window.wordEditor.pagePreviews()');
  }

  int pageCount = 1;
  int currentPage = 1;
  int _revision = 0;
  int _savedRevision = 0;
  final ChangeNotifier contentChanges = ChangeNotifier();
  int get revision => _revision;
  Map<String, dynamic>? lastExportMetrics;
  void markRestored() => _savedRevision = -1;
  List<WordDrawingAnchor> drawingAnchors = [];
  String? _drawingInk;

  void setDrawingInk(String ink) {
    if (_disposed || _drawingInk == ink) return;
    _drawingInk = ink;
    _sendDrawingInk();
  }

  void _sendDrawingInk() {
    if (_disposed || !ready || _execute == null || _drawingInk == null) return;
    unawaited(
      _execute!('window.wordEditor.setDrawingInk($_drawingInk)').catchError((
        Object _,
      ) {
        if (_disposed) return;
        error = 'Could not display Word drawing.';
        notifyListeners();
      }),
    );
  }

  String? commandNotice;
  bool ready = false;
  String? error;
  bool get isDirty => _revision != _savedRevision;

  // Active selection and formatting state
  bool isBold = false;
  bool isItalic = false;
  bool isUnderline = false;
  bool isStrikethrough = false;
  bool isBulletList = false;
  bool isOrderedList = false;
  String fontFamily = 'Calibri';
  int fontSize = 12;
  String fontColor = '#000000';
  String highlightColor = '';
  String alignment = 'left';
  bool isInTable = false;
  bool hasSelectedImage = false;
  double imageWidth = 100;
  double imageHeight = 100;

  void attach(Future<void> Function(String) execute, {Uri? exportBase}) {
    _execute = execute;
    _exportBase = exportBase;
  }

  void receive(String message) {
    if (_disposed) return;
    final wasReady = ready;
    final wasDirty = isDirty;
    final previousError = error;
    try {
      final data = jsonDecode(message) as Map<String, dynamic>;
      switch (data['type']) {
        case 'pageThumbnailsReset':
          pagePreviewsFailed = false;
          _thumbnailGeneration = data['generation'] as int;
          pagePreviewImages.clear();
          notifyListeners();
          return;
        case 'pageThumbnailError':
          pagePreviewsFailed = true;
          notifyListeners();
          return;
        case 'pageThumbnailMetric':
          final phase = data['phase'];
          final elapsedMs = data['elapsedMs'];
          if (phase is String && elapsedMs is num && elapsedMs.isFinite) {
            if (phase == 'current-page-complexity') {
              debugPrint(
                '[WordPagePreview] $phase nodes=${data['nodes']} '
                'images=${data['images']} imagePixels=${data['imagePixels']}',
              );
              return;
            }
            debugPrint(
              '[WordPagePreview] $phase elapsedMs=${elapsedMs.round()}',
            );
          }
          return;
        case 'pageThumbnail':
          if (data['generation'] != _thumbnailGeneration) return;
          final page = data['page'] as int;
          if (page < 1) return;
          pagePreviewImages[page] = base64Decode(data['content'] as String);
          notifyListeners();
          return;
        case 'pagePreviews':
          final count = (data['pageCount'] as num?)?.toInt();
          if (count != null && count > 0) pageCount = count;
          for (final entry in (data['pages'] as List).whereType<Map>()) {
            final number = (entry['page'] as num?)?.toInt();
            if (number != null && number > 0 && number <= pageCount) {
              _pagePreviewTextByNumber[number] = entry['text'] as String? ?? '';
            }
          }
          pagePreviewTexts = List.generate(
            pageCount,
            (index) => _pagePreviewTextByNumber[index + 1] ?? '',
          );
          notifyListeners();
          return;
        case 'modeResult':
          if (data['id'] == 0 &&
              data['epoch'] == _editEpoch &&
              data['success'] == true) {
            _modeCertain = true;
            _editing = data['editable'] == true;
            notifyListeners();
          }
          _modeRequests.remove(data['id'])?.complete(data['success'] == true);
          return;
        case 'searchResult':
          _searchRequests.remove(data['id'])?.complete((
            count: data['count'] as int,
            index: data['index'] as int,
          ));
          return;
        case 'reviewState':
          reviewState = WordReviewState.fromJson(
            Map<String, dynamic>.from(data['state'] as Map),
          );
          _reviewTrackingOverride = reviewState.tracking;
          notifyListeners();
          return;
        case 'reviewResult':
          _reviewRequests.remove(data['id'])?.complete(data['success'] == true);
          return;
        case 'exportPhase':
          if (data['id'] == _requestId &&
              _export != null &&
              const {
                'composition',
                'serialize',
                'transport',
              }.contains(data['phase'])) {
            if (data['phase'] == 'serialize' &&
                data['revision'] is int &&
                !_snapshotBoundarySeen) {
              _snapshotBoundarySeen = true;
              _snapshotTracking = _reviewTrackingOverride;
              _editorSnapshotRevision = data['revision'] as int;
            }
            if (data['phase'] == 'serialize' &&
                data['revision'] is int &&
                _captureSnapshotEdits != null &&
                _snapshotEdits == null) {
              // WordBridge messages are ordered: earlier changed messages have
              // already updated Dart's revision before this immutable boundary.
              _snapshotEdits = Future.sync(
                () => _captureSnapshotEdits!(data['revision'] as int),
              );
              unawaited(
                _snapshotEdits!.then<void>(
                  (_) {},
                  onError: (Object _, StackTrace __) {},
                ),
              );
            }
            _armExportDeadline(data['phase'] as String, _export!);
            _traceExport(data['phase'] as String);
            _onExportPhase?.call(data['phase'] as String);
          }
          return;
        case 'exportSettled':
          if (data['id'] == _jsPendingId &&
              data['session'] == exportInbox.session) {
            _jsPendingId = null;
            if (!_processingExport) notifyListeners();
          }
          return;
        case 'exportMetrics':
          if (data['id'] == _requestId) {
            lastExportMetrics = {
              ...?lastExportMetrics,
              'requestId': _requestId,
              for (final key in ['jsExportMs', 'bytes'])
                if (data[key] is num) key: data[key],
              if (data['totalMs'] is num) 'jsTotalMs': data['totalMs'],
            };
          }
          return;
        case 'commandNotice':
          commandNotice = data['code'] as String?;
          notifyListeners();
          return;
        case 'startupMetric':
          final phase = data['phase'];
          final elapsedMs = data['elapsedMs'];
          const startupPhases = {
            'module_started',
            'fetch_started',
            'fetch_completed',
            'document_blob_ready',
            'superdoc_constructed',
            'superdoc_ready',
            'editor_ready',
          };
          if (phase is String &&
              startupPhases.contains(phase) &&
              elapsedMs is num &&
              elapsedMs.isFinite &&
              elapsedMs >= 0) {
            debugPrint(
              '[WordEditorStartup] $phase elapsedMs=${elapsedMs.round()}',
            );
          }
          return;
        case 'ready':
          ready = true;
          error = null;
          _pagePreviewTextByNumber.clear();
          pagePreviewTexts = [];
          pagePreviewImages.clear();
          _thumbnailGeneration = -1;
          pagePreviewsFailed = false;
          _sendDrawingInk();
        case 'changed':
          final next = data['revision'] as int;
          if (next != _revision) {
            _revision = next;
            contentChanges.notifyListeners();
          }
        case 'error':
          final message =
              data['message'] as String? ?? 'Could not open Word document.';
          if (RegExp(
            r'^ResizeObserver loop (completed with undelivered notifications\.?|limit exceeded\.?)$',
          ).hasMatch(message)) {
            return;
          }
          error = message;
        case 'drawingLayout':
          final count = (data['pageCount'] as num?)?.toInt();
          if (count != null && count > 0) pageCount = count;
          drawingAnchors = (data['anchors'] as List).map((value) {
            final a = value as Map<String, dynamic>;
            final scale = (a['scale'] as num).toDouble();
            if (!scale.isFinite || scale <= 0) {
              throw const FormatException('Invalid drawing scale');
            }
            return WordDrawingAnchor(
              a['id'] as String,
              Rect.fromLTWH(
                (a['left'] as num).toDouble(),
                (a['top'] as num).toDouble(),
                (a['width'] as num).toDouble(),
                (a['height'] as num).toDouble(),
              ),
              scale,
              hitBounds: a['hitBounds'] == null
                  ? null
                  : Rect.fromLTWH(
                      (a['hitBounds']['left'] as num).toDouble(),
                      (a['hitBounds']['top'] as num).toDouble(),
                      (a['hitBounds']['width'] as num).toDouble(),
                      (a['hitBounds']['height'] as num).toDouble(),
                    ),
              page: a['page'] as int?,
              position: a['position'] as int? ?? 0,
              endPosition: a['endPosition'] as int?,
              pageBounds: a['pageBounds'] == null
                  ? null
                  : Rect.fromLTWH(
                      (a['pageBounds']['left'] as num).toDouble(),
                      (a['pageBounds']['top'] as num).toDouble(),
                      (a['pageBounds']['width'] as num).toDouble(),
                      (a['pageBounds']['height'] as num).toDouble(),
                    ),
            );
          }).toList();
          final maxAnchorPage = drawingAnchors
              .map((a) => (a.page ?? 0) + 1)
              .fold<int>(1, (prev, p) => p > prev ? p : prev);
          if (maxAnchorPage > pageCount) pageCount = maxAnchorPage;
          notifyListeners();
          return;
        case 'pageInfo':
          final previousPage = currentPage;
          final previousCount = pageCount;
          final count = (data['pageCount'] as num?)?.toInt();
          final current = (data['currentPage'] as num?)?.toInt();
          if (count != null && count > 0) pageCount = count;
          if (current != null && current > 0) {
            currentPage = current.clamp(1, pageCount);
          }
          _pageInfoRequests.remove(data['id'])?.complete((
            currentPage: currentPage,
            pageCount: pageCount,
          ));
          if (previousPage != currentPage || previousCount != pageCount) {
            notifyListeners();
          }
          return;
        case 'pageNavResult':
          final count = (data['pageCount'] as num?)?.toInt();
          final current = (data['currentPage'] as num?)?.toInt();
          if (count != null && count > 0) pageCount = count;
          if (current != null && current > 0) {
            currentPage = current.clamp(1, pageCount);
          }
          _pageNavRequests
              .remove(data['id'])
              ?.complete(data['success'] == true);
          notifyListeners();
          return;
        case 'selectionClipboard':
          unawaited(_selectionClipboard(data));
          return;
        case 'selectionState':
          canUndo = data['state']['canUndo'] == true;
          canRedo = data['state']['canRedo'] == true;
          final s = data['state'] as Map<String, dynamic>?;
          if (s != null) {
            isInTable = s['inTable'] as bool? ?? false;
            hasSelectedImage = s['hasSelectedImage'] as bool? ?? false;
            imageWidth = (s['imageWidth'] as num?)?.toDouble() ?? 100;
            imageHeight = (s['imageHeight'] as num?)?.toDouble() ?? 100;
            isBold = s['isBold'] as bool? ?? false;
            isItalic = s['isItalic'] as bool? ?? false;
            isUnderline = s['isUnderline'] as bool? ?? false;
            isStrikethrough = s['isStrike'] as bool? ?? false;
            isBulletList = s['isBulletList'] as bool? ?? false;
            isOrderedList = s['isOrderedList'] as bool? ?? false;
            fontFamily = s['fontFamily'] as String? ?? 'Calibri';
            fontSize = (s['fontSize'] as num?)?.toInt() ?? 12;
            fontColor = s['fontColor'] as String? ?? '#000000';
            highlightColor = s['highlightColor'] as String? ?? '';
            alignment = s['textAlign'] as String? ?? 'left';
            notifyListeners();
          }
          return;
        case 'selectionText':
          _selectionRequests
              .remove(data['id'])
              ?.complete(data['text'] as String? ?? '');
          return;
        case 'mediaResult':
          _mediaRequests.remove(data['id'])?.complete(data['success'] == true);
          return;
        case 'exportChunk':
          // Compatibility for embedded clients/tests predating binary upload.
          // The production WebView supplies exportBase and never accepts bytes
          // on its bridge. Decode bounded legacy chunks off the UI isolate.
          if (data['id'] == _requestId &&
              _export != null &&
              _exportBase == null) {
            final chunk = data['content'] as String;
            final chunkRequestId = _requestId;
            final chunkPending = _export!;
            if (chunk.length > 512 * 1024 || ++_legacyPendingChunks > 8) {
              throw const FormatException('legacyExportBackpressure');
            }
            _chunkCount++;
            _legacyBytes = _legacyBytes.then((builder) async {
              if (_disposed || _requestId != chunkRequestId) return builder;
              final decoded = await compute(base64Decode, chunk);
              if (_disposed || _requestId != chunkRequestId) return builder;
              _receivedBytes += decoded.length;
              if (_receivedBytes > exportInbox.maxBytes) {
                throw const FormatException('legacyExportTooLarge');
              }
              builder.add(decoded);
              _legacyPendingChunks--;
              return builder;
            });
            // Observe now, even if a malformed client never sends done.
            unawaited(
              _legacyBytes.then<void>(
                (_) {},
                onError: (Object e, StackTrace st) {
                  if (_requestId == chunkRequestId &&
                      !chunkPending.isCompleted) {
                    chunkPending.completeError(e, st);
                  }
                },
              ),
            );
          }
          return;
        case 'exportDone':
          if (data['id'] == _requestId && _export != null) {
            if (_exportBase != null) {
              if (data['session'] != exportInbox.session) return;
              final file = exportInbox.completed(
                _requestId,
                data['bytes'] as int,
                data['sha256'] as String,
              );
              _receivedBytes = data['bytes'] as int;
              _traceExport('received');
              _export!.complete(
                WordExport(
                  Uint8List(0),
                  data['revision'] as int,
                  path: file.path,
                ),
              );
            } else {
              final pending = _export!;
              final revision = data['revision'] as int;
              unawaited(
                _legacyBytes.then<void>(
                  (builder) {
                    if (!pending.isCompleted) {
                      pending.complete(
                        WordExport(builder.takeBytes(), revision),
                      );
                    }
                  },
                  onError: (Object e, StackTrace st) {
                    if (!pending.isCompleted) pending.completeError(e, st);
                  },
                ),
              );
            }
            _export = null;
          }
          return;
        case 'exportError':
          if (data['id'] == _requestId && _export != null) {
            final failure = exportInbox.failureFor(_requestId);
            if (failure != null) {
              _onExportPhase?.call(failure.phase);
              _traceExport(failure.phase, exception: failure.error);
            }
            _export!.completeError(
              failure?.error ?? StateError(data['message'] as String),
              failure?.stack,
            );
            _export = null;
          }
          return;
      }
      // Keep the revision current synchronously for export/save, but rebuild
      // Flutter only when visible state changes, not on every keystroke.
      if (ready != wasReady || isDirty != wasDirty || error != previousError) {
        notifyListeners();
      }
    } catch (exception) {
      final pending = _export;
      if (pending != null) {
        _export = null;

        pending.completeError(exception);
        return;
      }
      error = 'Invalid response from Word editor: $exception';
      notifyListeners();
    }
  }

  Future<void> preserveSelection() async {
    if (ready) await _execute?.call('window.wordEditor.preserveSelection()');
  }

  Future<void> _selectionClipboard(Map<String, dynamic> data) async {
    final id = data['id'];
    final action = data['action'];
    if (id is! int || !{'cut', 'copy', 'paste'}.contains(action)) return;
    final epoch = _editEpoch;
    var text = '', success = false;
    try {
      if (canEdit && !isExporting) {
        if (action == 'paste') {
          text = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
        } else {
          final selected = data['text'];
          if (selected is! String || selected.isEmpty) return;
          await Clipboard.setData(ClipboardData(text: selected));
        }
        success = canEdit && !isExporting && epoch == _editEpoch;
      }
    } catch (_) {
      // Clipboard denial must leave the selected text and document intact.
    } finally {
      if (!_disposed && ready) {
        try {
          await _execute?.call(
            'window.wordEditor.completeSelectionClipboard($id,${jsonEncode(text)},$success)',
          );
        } catch (_) {
          /* A closing WebView needs no clipboard acknowledgement. */
        }
      }
    }
  }

  Future<bool> mediaAction(
    String action, [
    Map<String, Object?> payload = const {},
  ]) async {
    if (_disposed || !ready || _execute == null) {
      throw StateError('Word editor is not ready.');
    }
    if (!canEdit) return false;
    final epoch = _editEpoch;
    final id = ++_mediaRequestId;
    final pending = Completer<bool>();
    _mediaRequests[id] = pending;
    final result = pending.future.timeout(const Duration(seconds: 15));
    try {
      final responses = await Future.wait<dynamic>([
        result,
        Future<void>.microtask(
          () => _execute!(
            'window.wordEditor.mediaAction($id,${jsonEncode(action)},${jsonEncode(payload)},$epoch)',
          ),
        ),
      ], eagerError: true);
      return responses.first as bool;
    } finally {
      _mediaRequests.remove(id);
    }
  }

  void clearPreservedSelection() =>
      _execute?.call('window.wordEditor.clearPreservedSelection()');

  Future<String> selectionText() async {
    if (!ready || _execute == null) return '';
    final id = ++_selectionRequestId;
    final pending = Completer<String>();
    _selectionRequests[id] = pending;
    final response = pending.future.timeout(const Duration(seconds: 5));
    try {
      final results = await Future.wait<dynamic>([
        response,
        Future<void>.microtask(
          () => _execute!('window.wordEditor.selectionText($id)'),
        ),
      ], eagerError: true);
      return results.first as String;
    } finally {
      _selectionRequests.remove(id);
    }
  }

  Future<void> dismissKeyboard() async {
    if (_disposed || !ready || _execute == null) return;
    await _execute!('window.wordEditor.dismissKeyboard()');
  }

  Future<({int currentPage, int pageCount})> getPageInfo() async {
    if (_disposed || !ready || _execute == null) {
      return (currentPage: currentPage, pageCount: pageCount);
    }
    final id = ++_pageRequestId;
    final pending = Completer<({int currentPage, int pageCount})>();
    _pageInfoRequests[id] = pending;
    try {
      final responses = await Future.wait<dynamic>([
        pending.future.timeout(const Duration(seconds: 3)),
        Future<void>.microtask(
          () => _execute!('window.wordEditor.pageInfo($id)'),
        ),
      ], eagerError: true);
      return responses.first as ({int currentPage, int pageCount});
    } catch (_) {
      return (currentPage: currentPage, pageCount: pageCount);
    } finally {
      _pageInfoRequests.remove(id);
    }
  }

  Future<bool> goToPage(int pageNumber, {bool afterResize = false}) async {
    if (_disposed || !ready || _execute == null) {
      throw StateError('Word editor is not ready.');
    }
    final id = ++_pageRequestId;
    final pending = Completer<bool>();
    _pageNavRequests[id] = pending;
    final result = pending.future.timeout(const Duration(seconds: 10));
    try {
      final responses = await Future.wait<dynamic>([
        result,
        Future<void>.microtask(
          () => _execute!(
            'window.wordEditor.${afterResize ? 'restorePageAfterResize' : 'goToPage'}($id,$pageNumber)',
          ),
        ),
      ], eagerError: true);
      return responses.first as bool;
    } finally {
      _pageNavRequests.remove(id);
    }
  }

  Future<void> setZoomMode(String mode) async {
    if (_disposed || !ready || _execute == null) return;
    try {
      await _execute!("window.wordEditor?.setZoomMode?.('$mode')");
    } catch (_) {}
  }

  // All mutation commands carry the current edit-session epoch.
  void toggleBold() => _editCommand('toggleBold');
  void toggleItalic() => _editCommand('toggleItalic');
  void toggleUnderline() => _editCommand('toggleUnderline');
  void toggleStrikethrough() => _editCommand('toggleStrike');
  void setFontFamily(String v) => _editCommand('setFontFamily', [v]);
  void setFontSize(int v) => _editCommand('setFontSize', [v]);
  void setFontColor(String v) => _editCommand('setFontColor', [v]);
  void setHighlightColor(String v) => _editCommand('setHighlight', [v]);
  void setAlignment(String v) => _editCommand('setTextAlign', [v]);
  void toggleBulletList() => _editCommand('toggleBulletList');
  void toggleNumberedList() => _editCommand('toggleOrderedList');
  void decreaseIndent() => _editCommand('decreaseIndent');
  void increaseIndent() => _editCommand('increaseIndent');
  void undo() => _editCommand('undo');
  void redo() => _editCommand('redo');
  void cut() => _editCommand('cut');
  void copy() => _execute?.call('window.wordEditor.copy()');
  void paste([String? text]) => _editCommand('paste', [text]);
  void deleteSelection() => _editCommand('deleteSelection');
  void insertText(String text) => _editCommand('insertText', [text]);

  Future<WordExport> exportDocument({
    void Function(String)? onPhase,
    WordSnapshotEdits? edits,
    Future<WordSnapshotEdits> Function(int)? captureEdits,
    Duration responseTimeout = const Duration(seconds: 60),
  }) async {
    onPhase?.call('export');
    if (_disposed || !ready || _execute == null) {
      throw StateError('Word editor is not ready.');
    }
    if (_processingExport) throw StateError('An export is already running.');
    if (_jsPendingId != null) {
      onPhase?.call('export-settling');
      // Request an authoritative idle acknowledgement, never force-unlock JS.
      unawaited(
        _execute!(
          'window.wordEditor.exportStatus($_jsPendingId,${jsonEncode(exportInbox.session)})',
        ).timeout(const Duration(seconds: 5)).catchError((Object _) {}),
      );
      throw StateError('Previous Word export is still settling.');
    }
    final id = ++_requestId;
    final base = _exportBase;
    if (base != null) exportInbox.begin(id);
    _processingExport = true;
    _exportWatch = Stopwatch()..start();
    lastExportMetrics = null;
    final pending = Completer<WordExport>();
    _export = pending;
    _legacyBytes = Future.value(BytesBuilder(copy: false));
    _chunkCount = _legacyPendingChunks = _receivedBytes = 0;
    _onExportPhase = onPhase;
    _captureSnapshotEdits = captureEdits;
    _snapshotEdits = null;
    _snapshotTracking = _reviewTrackingOverride;
    _snapshotBoundarySeen = false;
    _editorSnapshotRevision = null;
    if (base != null) {
      _jsPendingId = id;
    }
    _traceExport('requested');
    // Attach the timeout/error listener before JavaScript can respond.
    _responseTimeout = responseTimeout;
    _deadlinePhase = null;
    _armExportDeadline('composition', pending);
    _totalDeadline = Timer(
      responseTimeout * 2 + const Duration(seconds: 30),
      () {
        if (!pending.isCompleted) {
          pending.completeError(TimeoutException('Word export total'));
        }
      },
    );
    final result = pending.future;
    try {
      final options = base == null
          ? ''
          : ',${jsonEncode({'url': base.resolve('export-$id').toString(), 'session': exportInbox.session})}';
      // A WebView platform execution future is not a JS completion signal.
      // Observe errors, but await the bounded protocol result, not both futures.
      unawaited(
        Future<void>.microtask(
          () => _execute!('window.wordEditor.exportDocument($id$options)'),
        ).catchError((Object e, StackTrace st) {
          if (!pending.isCompleted) pending.completeError(e, st);
        }),
      );
      final exported = await result;
      _phaseDeadline?.cancel();
      _totalDeadline?.cancel();
      final resolvedEdits = captureEdits == null
          ? edits
          : await (_snapshotEdits ??
                    (throw StateError('Missing Word snapshot boundary')))
                .timeout(const Duration(seconds: 30));
      onPhase?.call('preservation');
      _traceExport('preservation');
      if (base != null && _sourcePath == null && _sourceBytes != null) {
        onPhase?.call('baseline-stage');
        _traceExport('baseline-stage');
        _sourcePath = await exportInbox.stageSource(_sourceBytes!);
        _sourceBytes =
            null; // Immutable baseline now travels to workers by path.
      }
      final built = await runWordSnapshot(
        WordSnapshotInput(
          path: exported.path,
          bytes: exported.path == null ? exported.bytes : null,
          source: _sourceBytes,
          sourcePath: _sourcePath,
          tracking: _snapshotTracking,
          edits: resolvedEdits,
        ),
        onPhase: (phase) {
          _traceExport(phase);
          onPhase?.call(phase);
        },
      );
      lastExportMetrics = {...?lastExportMetrics, ...built.metrics};
      onPhase?.call('validation');
      _traceExport('validation');
      if (_disposed) throw StateError('Word editor was closed.');
      _traceExport('completed');
      return WordExport(built.bytes, exported.revision);
    } catch (exception, stack) {
      if (exception is WordSnapshotFailure) onPhase?.call(exception.phase);
      _traceExport('failed', exception: exception);
      if (!pending.isCompleted) pending.completeError(exception, stack);
      rethrow;
    } finally {
      if (identical(_export, pending)) _export = null;
      _legacyBytes = Future.value(BytesBuilder(copy: false));
      _onExportPhase = null;
      _captureSnapshotEdits = null;
      _snapshotEdits = null;
      _phaseDeadline?.cancel();
      _totalDeadline?.cancel();
      await exportInbox.release(id);
      _processingExport = false;
      _traceExport('released');
    }
  }

  void markSaved(int revision) {
    if (_disposed || revision < _savedRevision) return;
    final wasDirty = isDirty;
    _savedRevision = revision;
    if (isDirty != wasDirty) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(exportInbox.close());
    contentChanges.dispose();
    ready = false;
    _execute = null;
    for (final request in _selectionRequests.values) {
      request.completeError(StateError('Word editor was closed.'));
    }
    _selectionRequests.clear();
    for (final request in _modeRequests.values) {
      request.complete(false);
    }
    _modeRequests.clear();
    for (final request in _searchRequests.values) {
      request.complete((count: 0, index: -1));
    }
    _searchRequests.clear();
    for (final request in _mediaRequests.values) {
      request.completeError(StateError('Word editor was closed.'));
    }
    _mediaRequests.clear();
    for (final request in _reviewRequests.values) {
      request.completeError(StateError('Word editor was closed.'));
    }
    _reviewRequests.clear();
    for (final request in _pageInfoRequests.values) {
      request.completeError(StateError('Word editor was closed.'));
    }
    _pageInfoRequests.clear();
    for (final request in _pageNavRequests.values) {
      request.completeError(StateError('Word editor was closed.'));
    }
    _pageNavRequests.clear();
    if (_export != null) {
      _export!.completeError(StateError('Word editor was closed.'));
      _export = null;
    }
    super.dispose();
  }
}
