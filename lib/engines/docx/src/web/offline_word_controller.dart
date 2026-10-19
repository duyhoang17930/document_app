import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import '../drawing/word_drawing_model.dart';

import '../docx_export_preserver.dart';
import '../docx_validation.dart';
import '../word_review.dart';
import '../docx_document.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';

part 'offline_word_export_diagnostics.dart';
part 'offline_word_review.dart';

class WordExport {
  const WordExport(this.bytes, this.revision);
  final Uint8List bytes;
  final int revision;
}

/// Transport contract between the bundled DOCX engine and native file storage.
class OfflineWordController extends ChangeNotifier {
  OfflineWordController({Uint8List? sourceBytes, this.initialAuthor = 'User'})
    : _sourceBytes = sourceBytes == null
          ? null
          : Uint8List.fromList(sourceBytes);

  final String initialAuthor;
  final Uint8List? _sourceBytes;
  bool _processingExport = false;
  bool _disposed = false;
  Future<void> Function(String)? _execute;
  Completer<WordExport>? _export;
  final List<String> _chunks = [];
  final List<Map<String, Object>> _exportTrace = [];
  Stopwatch? _exportWatch;
  String _exportPhase = 'idle';
  List<Map<String, Object>> get exportTrace => List.unmodifiable(_exportTrace);
  bool get isExporting => _processingExport;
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

  void attach(Future<void> Function(String) execute) => _execute = execute;

  void receive(String message) {
    if (_disposed) return;
    final wasReady = ready;
    final wasDirty = isDirty;
    final previousError = error;
    try {
      final data = jsonDecode(message) as Map<String, dynamic>;
      switch (data['type']) {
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
            _traceExport(data['phase'] as String);
          }
          return;
        case 'exportMetrics':
          lastExportMetrics = data;
          return;
        case 'commandNotice':
          commandNotice = data['code'] as String?;
          notifyListeners();
          return;
        case 'ready':
          ready = true;
          error = null;
          _sendDrawingInk();
        case 'changed':
          final next = data['revision'] as int;
          if (next != _revision) {
            _revision = next;
            contentChanges.notifyListeners();
          }
        case 'error':
          error = data['message'] as String? ?? 'Could not open Word document.';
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
          final visibleAnchor = drawingAnchors
              .where(
                (a) =>
                    a.page != null &&
                    a.pageBounds != null &&
                    a.pageBounds!.bottom > 40 &&
                    a.pageBounds!.top < 360,
              )
              .firstOrNull;
          if (visibleAnchor?.page != null) {
            currentPage = (visibleAnchor!.page! + 1).clamp(1, pageCount);
          }
          notifyListeners();
          return;
        case 'pageInfo':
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
        case 'selectionState':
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
          if (data['id'] == _requestId && _export != null) {
            _chunks.add(data['content'] as String);
          }
          return;
        case 'exportDone':
          if (data['id'] == _requestId && _export != null) {
            _traceExport('received');
            _export!.complete(
              WordExport(base64Decode(_chunks.join()), data['revision'] as int),
            );
            _export = null;
            _chunks.clear();
          }
          return;
        case 'exportError':
          if (data['id'] == _requestId && _export != null) {
            _export!.completeError(StateError(data['message'] as String));
            _export = null;
            _chunks.clear();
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
        _chunks.clear();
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

  Future<bool> mediaAction(
    String action, [
    Map<String, Object?> payload = const {},
  ]) async {
    if (_disposed || !ready || _execute == null) {
      throw StateError('Word editor is not ready.');
    }
    final id = ++_mediaRequestId;
    final pending = Completer<bool>();
    _mediaRequests[id] = pending;
    final result = pending.future.timeout(const Duration(seconds: 15));
    try {
      final responses = await Future.wait<dynamic>([
        result,
        Future<void>.microtask(
          () => _execute!(
            'window.wordEditor.mediaAction($id,${jsonEncode(action)},${jsonEncode(payload)})',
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

  Future<bool> goToPage(int pageNumber) async {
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
          () => _execute!('window.wordEditor.goToPage($id,$pageNumber)'),
        ),
      ], eagerError: true);
      return responses.first as bool;
    } finally {
      _pageNavRequests.remove(id);
    }
  }

  // Formatting and editing commands
  void toggleBold() => _execute?.call('window.wordEditor.toggleBold()');
  void toggleItalic() => _execute?.call('window.wordEditor.toggleItalic()');
  void toggleUnderline() =>
      _execute?.call('window.wordEditor.toggleUnderline()');
  void toggleStrikethrough() =>
      _execute?.call('window.wordEditor.toggleStrike()');
  void setFontFamily(String family) =>
      _execute?.call('window.wordEditor.setFontFamily(${jsonEncode(family)})');
  void setFontSize(int size) =>
      _execute?.call('window.wordEditor.setFontSize($size)');
  void setFontColor(String hex) =>
      _execute?.call('window.wordEditor.setFontColor(${jsonEncode(hex)})');
  void setHighlightColor(String color) =>
      _execute?.call('window.wordEditor.setHighlight(${jsonEncode(color)})');
  void setAlignment(String align) =>
      _execute?.call('window.wordEditor.setTextAlign(${jsonEncode(align)})');
  void toggleBulletList() =>
      _execute?.call('window.wordEditor.toggleBulletList()');
  void toggleNumberedList() =>
      _execute?.call('window.wordEditor.toggleOrderedList()');
  void decreaseIndent() => _execute?.call('window.wordEditor.decreaseIndent()');
  void increaseIndent() => _execute?.call('window.wordEditor.increaseIndent()');
  void undo() => _execute?.call('window.wordEditor.undo()');
  void redo() => _execute?.call('window.wordEditor.redo()');
  void cut() => _execute?.call('window.wordEditor.cut()');
  void copy() => _execute?.call('window.wordEditor.copy()');
  void paste([String? text]) => _execute?.call(
    'window.wordEditor.paste(${text != null ? jsonEncode(text) : ""})',
  );
  void deleteSelection() =>
      _execute?.call('window.wordEditor.deleteSelection()');
  void insertText(String text) =>
      _execute?.call('window.wordEditor.insertText(${jsonEncode(text)})');

  Future<WordExport> exportDocument({void Function(String)? onPhase}) async {
    onPhase?.call('export');
    if (_disposed || !ready || _execute == null) {
      throw StateError('Word editor is not ready.');
    }
    if (_processingExport) throw StateError('An export is already running.');
    _processingExport = true;
    _exportWatch = Stopwatch()..start();
    final pending = Completer<WordExport>();
    _export = pending;
    _chunks.clear();
    final id = ++_requestId;
    _traceExport('requested');
    // Attach the timeout/error listener before JavaScript can respond.
    final result = pending.future.timeout(const Duration(seconds: 60));
    try {
      final execution = Future<void>.microtask(
        () => _execute!('window.wordEditor.exportDocument($id)'),
      );
      final outcomes = await Future.wait<dynamic>([
        result,
        execution,
      ], eagerError: true);
      final exported = outcomes.first as WordExport;
      onPhase?.call('preservation');
      _traceExport('preservation');
      final source = _sourceBytes;
      var preserved = source == null
          ? exported.bytes
          : await compute(preserveDocxExport, (source, exported.bytes));
      final tracking = _reviewTrackingOverride;
      if (tracking != null) {
        preserved = await compute(_persistReviewTracking, (
          preserved,
          tracking,
        ));
      }
      onPhase?.call('validation');
      _traceExport('validation');
      await compute(validateDocxBytes, preserved);
      if (_disposed) throw StateError('Word editor was closed.');
      _traceExport('completed');
      return WordExport(preserved, exported.revision);
    } catch (exception, stack) {
      _traceExport('failed', exception: exception);
      if (!pending.isCompleted) pending.completeError(exception, stack);
      rethrow;
    } finally {
      if (identical(_export, pending)) _export = null;
      _chunks.clear();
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
    contentChanges.dispose();
    ready = false;
    _execute = null;
    for (final request in _selectionRequests.values) {
      request.completeError(StateError('Word editor was closed.'));
    }
    _selectionRequests.clear();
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
