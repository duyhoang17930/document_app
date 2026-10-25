import 'dart:io';
import 'dart:convert';
import 'dart:async';
import 'package:document_app/engines/docx/src/persistence/word_save_coordinator.dart';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'package:document_app/engines/docx/src/persistence/word_snapshot_builder.dart';
import 'package:flutter/foundation.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_preview.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';

import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/engines/docx/src/web/offline_word_surface.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';

import '../services/local_document_library.dart';
import '../services/word_keyboard.dart';
import '../services/word_review_identity.dart';
import '../services/word_output_service.dart';
import '../services/word_print_service.dart';
import 'word_search_sheet.dart';
import '../services/word_pdf/word_pdf_service.dart';
import '../services/word_pdf/word_pdf_publisher.dart';
import '../services/offline_document_tool_service.dart';
import '../l10n/word_localizations.dart';
import 'non_word_document_editor_page.dart';
import 'word_editor_ui.dart';
import 'word_asset_icon.dart';
import 'word_page_indicator.dart';
import '../l10n/app_localizations.dart';
import 'word_document_dialogs.dart';
import 'word_draw_settings.dart';
import 'word_color_sheet.dart';
import 'word_page_rail.dart';
import 'word_font_menu.dart';
import 'word_popup_theme.dart';
import 'word_media_actions.dart';
import 'word_pdf_dialog_session.dart';
import 'word_print_sheet.dart';
import 'word_review_panel.dart';

part 'word_editor_persistence.dart';
part 'word_editor_recovery.dart';
part 'word_editor_output.dart';
part 'word_editor_pdf.dart';
part 'word_editor_review.dart';
part 'word_editor_session.dart';

class DocumentEditorPage extends StatefulWidget {
  const DocumentEditorPage({
    required this.item,
    this.initialMode,
    this.initialPdfPassword,
    this.wordFileStore = const DocxFileStore(),
    this.saveAsFiles,
    this.wordImagePicker = pickWordImage,
    this.wordDraftStore = const WordDraftStore(),
    this.wordAutosaveConfig = const WordAutosaveConfig(),
    this.wordOutput = const WordOutputService(),
    this.reviewIdentity = const WordReviewIdentity(),
    this.wordPdf = const WordPdfService(),
    this.wordPdfPublisher = const WordPdfPublisher(),
    this.wordPrint = const WordPrintService(),
    super.key,
  });

  final WordPrintService wordPrint;
  final WordReviewIdentity reviewIdentity;
  final FileItem item;
  final String? initialMode;
  final String? initialPdfPassword;
  final DocxFileStore wordFileStore;
  final FileService? saveAsFiles;
  final WordImagePicker wordImagePicker;
  final WordDraftStore wordDraftStore;
  final WordAutosaveConfig wordAutosaveConfig;
  final WordOutputService wordOutput;
  final WordPdfService wordPdf;
  final WordPdfPublisher wordPdfPublisher;

  @override
  State<DocumentEditorPage> createState() => _DocumentEditorPageState();
}

class _DocumentEditorPageState extends State<DocumentEditorPage>
    with WidgetsBindingObserver {
  String? _wordPreviewInk;
  List<DrawingPreview> _wordPreviews = [];
  WordSaveCoordinator<_WordSnapshot>? _wordSaver;
  @visibleForTesting
  WordSaveCoordinator<WordSaveSnapshot>? get wordSaveCoordinator => _wordSaver;
  String _wordSourceHash = '';
  Uint8List? _wordSourceBytes;
  int _wordSourceRevision = 0;
  final String _wordSession =
      UniqueKey().toString() + DateTime.now().microsecondsSinceEpoch.toString();
  bool _wordRestored = false, _wordDraftBlocked = false, _capturingWord = false;
  Object? _lastWordState;
  String _drawingInkSnapshot = '{"version":1,"strokes":[]}';
  String? _wordRecoveryMessage;
  WordDraft? _recoveredWordDraft;
  void _wordPersistenceChanged() {
    if (mounted) setState(() {});
  }

  Widget? _viewer;
  Future<void> Function()? _save;
  String? _error;
  bool _loading = true;
  bool _saving = false;
  bool _savingWordFile = false;
  bool _allowExit = false;
  bool _exitPromptOpen = false;
  bool _wordSavePromptOpen = false;
  bool _closingWord = false;
  String? _savedWordXml;
  bool? _savedReviewTracking;
  Object? _reviewCacheKey;
  WordReviewState? _reviewCache;
  OfflineWordController? _offlineWord;
  PdfEditorController? _pdfEditor;
  final GlobalKey _wordToolbarKey = GlobalKey();
  final GlobalKey _wordFontFamilyKey = GlobalKey();
  final GlobalKey<WordEditorSurfaceState> _wordSurfaceKey =
      GlobalKey<WordEditorSurfaceState>();
  bool _wordMediaBusy = false;
  void _setReviewBusy(bool value) {
    if (mounted) setState(() => _wordMediaBusy = value);
  }

  WordPdfDialogSession<Object>? _wordPdfDialog;

  WordMediaActions get _wordMedia {
    final epoch = _wordModeEpoch;
    return WordMediaActions(
      context: context,
      native: _wordDocument,
      web: _offlineWord,
      edit: _editWordStructure,
      pickImage: widget.wordImagePicker,
      isCurrent: () => _canMutateWord && epoch == _wordModeEpoch,
    );
  }

  Future<void> _runWordMedia(Future<void> Function() action) async {
    if (!_canMutateWord || _wordMediaBusy || _capturingWord || _loading) return;
    setState(() => _wordMediaBusy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        _showCapability(
          WordLocalizations.of(context).wordMedia(
            error is StateError && error.message == 'complexTable'
                ? 'complexTable'
                : 'mediaFailed',
          ),
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _wordMediaBusy = false);
    }
  }

  void _editWordStructure(
    VoidCallback change, {
    bool preserveSelection = false,
  }) {
    if (!_canMutateWord) return;
    final document = _wordDocument!;
    final before = document.package.snapshot();
    final selected = document.selectedParagraphIndex;
    final selection = document.selectionRange;
    final image = document.selectedImageId;
    try {
      change();
      ensureDrawingParagraphIds(document.package);
    } catch (_) {
      document.package.restore(before);
      document.selectText(
        selected,
        preserveSelection ? selection.$1 : 0,
        preserveSelection ? selection.$2 : 0,
      );
      document.selectedImageId = image;
      rethrow;
    }
    final after = document.package.snapshot();
    final nextSelected = document.selectedParagraphIndex;
    final nextSelection = document.selectionRange;
    final nextImage = document.selectedImageId;
    void restore(
      OoxmlSnapshot parts,
      int paragraph,
      String? id,
      (int, int) range,
    ) {
      document.package.restore(parts);
      document.selectText(
        document.paragraphs.isEmpty
            ? 0
            : paragraph.clamp(0, document.paragraphs.length - 1),
        preserveSelection ? range.$1 : 0,
        preserveSelection ? range.$2 : 0,
      );
      document.selectedImageId = id;
    }

    _history.execute(
      CallbackEditCommand(
        onApply: () => restore(after, nextSelected, nextImage, nextSelection),
        onUndo: () => restore(before, selected, image, selection),
      ),
    );
    _refreshViewer();
  }

  bool get _hasUnsavedChanges =>
      _wordRestored ||
      _drawingHistory.isDirty ||
      (_offlineWord?.isDirty ?? false) ||
      (_pdfEditor?.isDirty ?? false) ||
      (_wordDocument != null &&
          (_wordDocument!.documentXml != _savedWordXml ||
              _wordDocument!.trackChanges != _savedReviewTracking));
  VoidCallback _leaseAction(int epoch, VoidCallback action) => () {
    if (_canMutateWord && epoch == _wordModeEpoch) action();
  };
  VoidCallback? _leaseOptional(int epoch, VoidCallback? action) =>
      action == null ? null : _leaseAction(epoch, action);
  ValueChanged<T> _leaseValue<T>(int epoch, ValueChanged<T> action) => (value) {
    if (_canMutateWord && epoch == _wordModeEpoch) action(value);
  };
  void _updateWorkspace(VoidCallback update) => setState(update);
  bool _readingWord = true, _switchingWordMode = false;
  bool _wordFullScreen = false;
  bool _wordPageRailVisible = false;
  bool _wordPageRailTransitioning = false;
  bool _wordSearchVisible = false;
  bool _isWordReflow = false;

  void _toggleWordReflow() {
    setState(() => _isWordReflow = !_isWordReflow);
    if (_offlineWord != null) {
      _offlineWord!.setZoomMode(_isWordReflow ? 'fit-width' : 'fit-page');
    }
  }

  Future<void> _toggleWordPageRail() async {
    if (_wordPageRailTransitioning || _loading || _saving) return;
    _wordPageRailTransitioning = true;
    final watch = Stopwatch()..start();
    try {
      // Both renderers already publish page metrics as the user scrolls.
      // Avoid a bridge round-trip here so the rail opens on the current frame.
      final page = _offlineWord?.currentPage ?? _nativePageInfo.currentPage;
      FocusManager.instance.primaryFocus?.unfocus();
      unawaited(_offlineWord?.dismissKeyboard());
      setState(() => _wordPageRailVisible = !_wordPageRailVisible);
      debugPrint('[WordPageRail] visible elapsedMs=${watch.elapsedMilliseconds}');
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      if (_offlineWord != null) {
        await _offlineWord!.setPagePreviewsEnabled(_wordPageRailVisible);
        await _offlineWord!.goToPage(page, afterResize: true);
      } else {
        await _wordSurfaceKey.currentState?.goToPage(page);
        _refreshNativePageInfo();
      }
      debugPrint(
        '[WordPageRail] layout-restored elapsedMs=${watch.elapsedMilliseconds}',
      );
    } finally {
      _wordPageRailTransitioning = false;
    }
  }

  Future<void> _selectWordRailPage(int page) async {
    if (_loading || _saving || _wordMediaBusy) return;
    final ok = _offlineWord != null
        ? await _offlineWord!.goToPage(page)
        : (await _wordSurfaceKey.currentState?.goToPage(page) ?? false);
    if (mounted && ok) {
      _refreshNativePageInfo();
      unawaited(_offlineWord?.refreshPagePreviews());
    }
  }

  ({int currentPage, int pageCount}) _nativePageInfo = (
    currentPage: 1,
    pageCount: 1,
  );

  void _refreshNativePageInfo() {
    final info = _wordSurfaceKey.currentState?.getPageInfo();
    if (mounted && info != null && info != _nativePageInfo) {
      setState(() => _nativePageInfo = info);
    }
  }

  Future<void> _toggleWordFullScreen() async {
    if (_wordSearchVisible) _closeWordSearch();
    if (_wordFullScreen) {
      setState(() => _wordFullScreen = false);
      return;
    }
    if (_loading ||
        _saving ||
        _wordMediaBusy ||
        _switchingWordMode ||
        _capturingWord) {
      return;
    }
    if (!_readingWord) await _finishWordEditing(saveChanges: false);
    if (!mounted || !_readingWord || _switchingWordMode) return;
    FocusManager.instance.primaryFocus?.unfocus();
    await _offlineWord?.dismissKeyboard();
    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    if (mounted) setState(() => _wordFullScreen = true);
  }

  int _wordModeEpoch = 0;
  bool _fontSheetOpen = false;
  Completer<void>? _fontKeyboardHidden;
  String _mode = 'Edit';
  final CommandHistory _history = CommandHistory();
  VoidCallback? _undo;
  VoidCallback? _redo;
  DocxDocument? _wordDocument;
  SpreadsheetDocument? _spreadsheetDocument;
  PresentationDocument? _presentationDocument;
  Widget Function()? _rebuildViewer;

  // Word editor specific state matching requirement images
  String _selectedFont = 'Aptos';
  int _fontSize = 12;
  String _wordAlignment = 'left';
  Color _fontColor = Colors.black87;
  Color _highlightColor = const Color(0xFFFFEB3B);
  Color _drawColor = const Color(0xFFEF4444);
  double _strokeWidth = 3.5;
  bool _isDrawingEnabled = false;
  final WordDrawingModel _drawingModel = WordDrawingModel();
  late final WordDrawingHistory _drawingHistory = WordDrawingHistory(
    _drawingModel,
  );
  List<WordDrawingAnchor> _drawingAnchors = [];
  Map<String, String> _drawingObjectSources = {};

  void _drawingLayoutChanged(List<WordDrawingAnchor> anchors) {
    if (!mounted) return;
    bool same(WordDrawingAnchor a, WordDrawingAnchor b) =>
        a.id == b.id &&
        a.bounds == b.bounds &&
        a.scale == b.scale &&
        a.pageBounds == b.pageBounds &&
        a.position == b.position;
    _refreshNativePageInfo();
    if (anchors.length == _drawingAnchors.length &&
        anchors.indexed.every((e) => same(e.$2, _drawingAnchors[e.$1]))) {
      return;
    }
    setState(() => _drawingAnchors = anchors);
  }

  void _commitDrawing() {
    if (!mounted) return;
    setState(_drawingHistory.commit);
  }

  Future<void> _insertDrawingObjects() async {
    // Vectors are already document objects. Finishing switches to selection;
    // raster previews are generated only from the captured save snapshot.
    setState(() => _isDrawingEnabled = false);
  }

  String? get _path {
    final location = widget.item.location;
    return location is SandboxLocation ? location.path : null;
  }

  @override
  void initState() {
    super.initState();
    if (widget.item.type != DocumentFileType.docx) return;
    WidgetsBinding.instance.addObserver(this);
    _readingWord = !_modes.contains(widget.initialMode);
    _mode = _modes.contains(widget.initialMode)
        ? widget.initialMode!
        : _modes.first;
    _drawingModel.addListener(_syncDrawingInk);
    _drawingModel.visualChanges.addListener(_previewDrawingInk);
    _open();
  }

  String? _uiDrawingSelection;
  bool _drawingPreviewPending = false;
  void _previewDrawingInk() {
    if (_uiDrawingSelection != _drawingModel.selectedId) {
      _uiDrawingSelection = _drawingModel.selectedId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    }
    if (_offlineWord == null ||
        (_mode == 'Draw' && _isDrawingEnabled) ||
        _drawingPreviewPending) {
      return;
    }
    _drawingPreviewPending = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _drawingPreviewPending = false;
      if (mounted) _offlineWord?.setDrawingInk(_drawingModel.encode());
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _syncDrawingInk() {
    _drawingInkSnapshot = _drawingModel.encode();
    _offlineWord?.setDrawingInk(_drawingInkSnapshot);
    _noteWordChange();
  }

  Future<void> _handleInsertPageBreak() async {
    if (!_canMutateWord ||
        _loading ||
        _saving ||
        _capturingWord ||
        _wordMediaBusy) {
      return;
    }
    try {
      final web = _offlineWord;
      if (web != null) {
        // The command response confirms the model transaction, not merely JS execution.
        if (!await web.mediaAction('insertPageBreak')) {
          if (mounted) {
            _showCapability(reviewStrings(context).wordPageBreakUnavailable);
          }
        }
      } else if (_wordDocument != null) {
        if (_wordSurfaceKey.currentState?.isComposing == true) return;
        _editWordStructure(
          _wordDocument!.insertPageBreak,
          preserveSelection: true,
        );
      }
    } catch (_) {
      if (mounted) {
        _showCapability(
          reviewStrings(context).wordPageBreakUnavailable,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  void _wordStateChanged() {
    final notice = _offlineWord?.commandNotice;
    if (notice != null) {
      _offlineWord!.commandNotice = null;
      if (mounted && notice == 'pageBreakUnavailable') {
        _showCapability(reviewStrings(context).wordPageBreakUnavailable);
      }
    }
    _offlineWord?.setDrawingInk(_drawingModel.encode());
    if (mounted) setState(() {});
  }

  void _pdfStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      final saver = _wordSaver;
      if (saver != null && !_wordDraftBlocked) {
        unawaited(saver.flushDraft().catchError((Object _) {}));
      }
    }
  }

  @override
  void didChangeMetrics() {
    _checkFontKeyboardHidden();
  }

  void _checkFontKeyboardHidden() {
    final pending = _fontKeyboardHidden;
    if (pending == null || pending.isCompleted) return;
    // TextInput.hide only acknowledges the request. Wait for the final inset
    // update and its layout frame before starting the sheet animation.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted &&
          identical(pending, _fontKeyboardHidden) &&
          !pending.isCompleted &&
          View.of(context).viewInsets.bottom == 0) {
        pending.complete();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final pending = _fontKeyboardHidden;
    if (pending != null && !pending.isCompleted) pending.complete();
    _wordPdfDialog?.dispose();
    _wordSaver?.dispose();
    _offlineWord?.contentChanges.removeListener(_noteWordChange);
    _drawingModel.removeListener(_syncDrawingInk);
    _drawingModel.visualChanges.removeListener(_previewDrawingInk);
    _drawingModel.dispose();
    _offlineWord?.removeListener(_wordStateChanged);
    _offlineWord?.dispose();
    _pdfEditor?.removeListener(_pdfStateChanged);
    _pdfEditor?.dispose();
    super.dispose();
  }

  Future<void> _open({
    Uint8List? sourceOverride,
    bool recoverDraft = true,
  }) async {
    final path = _path;
    if (path == null) {
      AppAnnouncementBar.show(
        context,
        message: AppLocalizations.of(context).actionFailed,
        kind: AppAnnouncementKind.error,
      );
      setState(() {
        _loading = false;
        _error = 'This file is not available in local storage.';
      });
      return;
    }

    final wordOpenWatch = Stopwatch()..start();
    void logWordOpen(String phase) {
      debugPrint(
        '[WordOpen] $phase elapsedMs=${wordOpenWatch.elapsedMilliseconds}',
      );
    }

    try {
      Widget viewer;
      Future<void> Function()? save;
      switch (widget.item.type) {
        case DocumentFileType.docx:
          final source =
              sourceOverride ?? await widget.wordFileStore.read(Uri.file(path));
          _wordSourceBytes = source;
          logWordOpen('source_read bytes=${source.length}');
          _wordSourceHash = source.length < 64 * 1024
              ? wordSourceHash(source)
              : await compute(wordSourceHash, source);
          logWordOpen('source_hashed');
          if (!mounted) return;
          final opened = recoverDraft
              ? await _recoverWordDraft(source)
              : source;
          logWordOpen('draft_recovery_checked');
          if (!mounted) return;
          final author = await widget.reviewIdentity.load();
          logWordOpen('review_identity_loaded');
          if (!mounted) return;
          final prepared = await compute(prepareDrawingDocument, opened);
          logWordOpen(
            'drawing_document_prepared bytes=${prepared.bytes.length}',
          );
          if (!mounted) return;
          _drawingObjectSources = prepared.sources;
          logWordOpen('drawing_sources_read');
          if (!mounted) return;
          if (prepared.ink != null) _drawingHistory.load(prepared.ink!);
          if (Platform.isAndroid || Platform.isIOS) {
            // The WebView owns the mobile document. Do not also unzip/parse
            // the entire DOCX on Flutter's UI isolate before loading it.

            final docBytes = prepared.bytes;
            if (!mounted) return;
            final controller = OfflineWordController(
              sourceBytes: docBytes,
              initialAuthor: author,
              languageCode: Localizations.localeOf(context).languageCode,
              initiallyEditing: !_readingWord,
            );
            _offlineWord = controller;
            if (_wordRestored) controller.markRestored();
            controller.contentChanges.addListener(_noteWordChange);
            controller.addListener(_wordStateChanged);
            viewer = OfflineWordSurface(
              bytes: docBytes,
              controller: controller,
            );
            logWordOpen('webview_surface_created');
            _startWordPersistence();
            save = () => _wordSaver!.save();
            break;
          }
          final model = DocxDocument(
            await compute(validatedDocxPackage, prepared.bytes),
          );
          if (!mounted) return;
          _wordDocument = model;
          model.reviewAuthor = author;
          _savedWordXml = model.documentXml;
          _savedReviewTracking = model.trackChanges;
          late Widget Function() rebuild;
          rebuild = () => WordEditorSurface(
            key: _wordSurfaceKey,
            document: model,
            readOnly: _readingWord,
            onInsertPageBreak: _handleInsertPageBreak,
            onDrawingLayout: _drawingLayoutChanged,
            drawingModel: _drawingModel,
            onDrawingObjectMove: (id, delta) {
              model.selectedImageId = id;
              _editWordStructure(
                () => model.moveSelectedDrawing(delta.dx, delta.dy),
              );
            },
            onSelectionChanged: () {
              if (mounted) setState(() {});
            },
            onEdit: (before, after) {
              var alreadyApplied = true;
              _history.execute(
                CallbackEditCommand(
                  // The paragraph editor already applied this edit. History
                  // executes on registration, so avoid restoring the same XML.
                  onApply: () {
                    if (alreadyApplied) {
                      alreadyApplied = false;
                    } else {
                      model.restoreXml(after);
                    }
                  },
                  onUndo: () => model.restoreXml(before),
                ),
              );
              if (mounted) setState(() => _viewer = rebuild());
              _noteWordChange();
            },
          );
          _undo = () {
            if (_history.undo() && mounted) setState(() => _viewer = rebuild());
            _noteWordChange();
          };
          _redo = () {
            if (_history.redo() && mounted) setState(() => _viewer = rebuild());
            _noteWordChange();
          };
          _rebuildViewer = rebuild;
          viewer = rebuild();
          _startWordPersistence();
          save = () => _wordSaver!.save();
        case DocumentFileType.xlsx:
        case DocumentFileType.pptx:
        case DocumentFileType.pdf:
        case DocumentFileType.image:
        case DocumentFileType.unknown:
          throw const UnsupportedFileFailure('Word editor requires DOCX');
      }
      if (!mounted) return;
      setState(() {
        _viewer = viewer;
        _save = save;
        _loading = false;
      });
      if (widget.item.type == DocumentFileType.docx) {
        logWordOpen('flutter_viewer_attached');
      }
    } catch (_) {
      if (widget.item.type == DocumentFileType.docx) {
        logWordOpen('failed');
      }
      if (!mounted) return;
      AppAnnouncementBar.show(
        context,
        message: AppLocalizations.of(context).actionFailed,
        kind: AppAnnouncementKind.error,
      );
      setState(() {
        _loading = false;
        _error = AppLocalizations.of(context).actionFailed;
      });
    }
  }

  Future<bool> _saveDocument() async {
    final save = _save;
    if (save == null || _saving || _wordMediaBusy) return false;
    final savedXml = _wordDocument?.documentXml;
    setState(() {
      _saving = true;
      _savingWordFile = true;
    });
    try {
      await save();
      if (mounted && widget.item.type != DocumentFileType.docx) {
        setState(() => _savedWordXml = savedXml);
      }
      final libraryUpdated =
          widget.item.type != DocumentFileType.docx ||
          await _updateSavedWordMetadata();
      if (mounted) {
        final strings = WordLocalizations.of(context);
        AppAnnouncementBar.show(
          context,
          message: !libraryUpdated
              ? strings.editorLibraryUpdateFailed
              : _hasUnsavedChanges
              ? strings.editorSnapshotSaved
              : strings.editorSaved,
          kind: libraryUpdated
              ? AppAnnouncementKind.success
              : AppAnnouncementKind.warning,
        );
      }
      return true;
    } catch (error) {
      if (mounted) {
        final saver = _wordSaver;
        final web = _offlineWord;
        final diagnostic = saver == null
            ? null
            : jsonEncode({
                'version': 1,
                ...saver.failureDiagnostic,
                if (web != null) 'exportSessionId': web.diagnosticSession,
                if (web != null && web.exportTrace.isNotEmpty)
                  'requestId': web.exportTrace.last['requestId'],
              });
        AppAnnouncementBar.show(
          context,
          message: [
            WordLocalizations.of(context).editorSaveFailed,
            if (_wordSaver?.failureDetail case final String phase)
              WordLocalizations.of(context).wordSaveFailureCode(phase),
          ].join(' '),
          kind: AppAnnouncementKind.error,
          actionLabel: diagnostic == null
              ? null
              : WordLocalizations.of(context).wordCopySaveDiagnostics,
          onAction: diagnostic == null
              ? null
              : () async {
                  await Clipboard.setData(ClipboardData(text: diagnostic));
                },
        );
      }
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _savingWordFile = false;
        });
      }
    }
  }

  Future<bool> _updateSavedWordMetadata() async {
    try {
      final library = LocalDocumentLibrary.instance;
      final existing = await library.repository.findById(widget.item.id);
      if (existing == null) return true;
      final stat = await File(_path!).stat();
      await library.repository.save(
        existing.copyWith(sizeBytes: stat.size, modifiedAt: stat.modified),
      );
      await library.persistMetadata();
      return true;
    } catch (error) {
      _wordSaver?.record('post-commit-metadata-error', {
        'errorType': error.runtimeType.toString(),
      });
      // The document has committed. Report a library error without inviting
      // the user to discard a successfully saved document.
      return false;
    }
  }

  Future<void> _requestExit() async {
    if (_saving || _wordMediaBusy || _exitPromptOpen || _closingWord) return;
    if (!_readingWord) {
      if (_hasUnsavedChanges) {
        _exitPromptOpen = true;
        final choice = await WordSaveChangesDialog.show(context);
        _exitPromptOpen = false;
        if (!mounted || choice == null) return;
        if (choice == WordSaveChoice.save) {
          await _finishWordEditing();
        } else {
          await _discardWordEdits();
        }
      } else {
        await _finishWordEditing();
      }
      return;
    }
    if (!mounted) return;
    if (_wordSaver != null && !_hasUnsavedChanges && !_wordDraftBlocked) {
      setState(() => _closingWord = true);
      try {
        await _wordSaver!.flushDraft();
      } catch (_) {
        /* Source is already valid. */
      }
      if (!mounted) return;
    }
    setState(() {
      _allowExit = true;
      _closingWord = false;
    });
    // PopScope must rebuild before programmatically popping the route.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pop();
    });
  }

  void _editWord(VoidCallback edit) {
    if (!_canMutateWord) return;
    final document = _wordDocument!;
    final before = document.documentXml;
    edit();
    final after = document.documentXml;
    if (before == after) {
      if (mounted) setState(() {});
      return;
    }
    _history.execute(
      CallbackEditCommand(
        onApply: () => document.restoreXml(after),
        onUndo: () => document.restoreXml(before),
      ),
    );
    _refreshViewer();
  }

  List<String> get _modes => switch (widget.item.type) {
    DocumentFileType.pdf => const [
      'Annotate',
      'Review',
      'Sign',
      'Insert',
      'Draw',
    ],
    DocumentFileType.docx => const [
      'Edit',
      'Paragraph',
      'Insert',
      'Draw',
      'Review',
    ],
    DocumentFileType.xlsx => const ['Edit', 'Formula', 'Insert', 'Format'],
    DocumentFileType.pptx => const ['Edit', 'Insert', 'Format'],
    _ => const ['Preview'],
  };

  void _changeWordMode(String mode) {
    if (!_canMutateWord ||
        !_modes.contains(mode) ||
        _wordMediaBusy ||
        _saving) {
      return;
    }
    setState(() {
      _wordModeEpoch++;
      _mode = mode;
      _isDrawingEnabled = mode == 'Draw';
    });
    if (mode == 'Draw') {
      FocusManager.instance.primaryFocus?.unfocus();
      unawaited(_hideWordKeyboard());
    }
  }

  Future<void> _hideWordKeyboard() async {
    try {
      // WebView owns its own text focus. Let its normal blur handling commit
      // pending input rather than synthesizing IME events or reloading it.
      await _offlineWord?.dismissKeyboard();
    } catch (_) {
      // Still dismiss the platform keyboard if the WebView is unavailable.
    }
    if (!mounted || _mode != 'Draw') return;
    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
  }

  Color _parseHexColor(String hex, Color fallback) {
    try {
      final clean = hex.replaceAll('#', '').trim();
      if (clean.length == 6) {
        return Color(int.parse('FF$clean', radix: 16));
      } else if (clean.length == 8) {
        return Color(int.parse(clean, radix: 16));
      }
    } catch (_) {}
    return fallback;
  }

  Color _parseHighlightColor(String color, Color fallback) {
    if (color.isEmpty || color == 'none') return Colors.transparent;
    if (color.startsWith('#')) return _parseHexColor(color, fallback);
    return wordHighlightColor(color) ?? fallback;
  }

  Future<void> _handleWordCut() async {
    if (!_canMutateWord) return;
    final epoch = _wordModeEpoch;
    if (_offlineWord != null) {
      final text = await _offlineWord!.selectionText();
      if (text.isEmpty) return;
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted && _canMutateWord && epoch == _wordModeEpoch) {
        _offlineWord?.deleteSelection();
      }
    } else if (_wordDocument != null) {
      final text = _wordDocument!.selectedText;
      if (text.isEmpty) return;
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted && epoch == _wordModeEpoch) {
        _editWord(() => _wordDocument!.replaceSelection(''));
      }
    }
  }

  Future<void> _handleWordCopy() async {
    final text = _offlineWord != null
        ? await _offlineWord!.selectionText()
        : _wordDocument?.selectedText ?? '';
    if (text.isNotEmpty) await Clipboard.setData(ClipboardData(text: text));
  }

  Future<void> _handleWordPaste() async {
    if (!_canMutateWord) return;
    final epoch = _wordModeEpoch;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (!mounted ||
        !_canMutateWord ||
        epoch != _wordModeEpoch ||
        text == null ||
        text.isEmpty) {
      return;
    }
    if (_offlineWord != null) {
      _offlineWord!.paste(text);
    } else if (_wordDocument != null) {
      _editWord(() => _wordDocument!.replaceSelection(text));
    }
  }

  void _handleWordDelete() {
    if (!_canMutateWord) return;
    if (_mode == 'Draw') {
      _drawingModel.deleteSelected();
      _commitDrawing();
      return;
    }
    if (_offlineWord != null) {
      _offlineWord!.deleteSelection();
    } else if (_wordDocument?.selectedImage != null) {
      _editWordStructure(_wordDocument!.deleteSelectedImage);
    } else if (_wordDocument != null &&
        _wordDocument!.selectedText.isNotEmpty) {
      _editWord(() => _wordDocument!.replaceSelection(''));
    }
  }

  Widget _buildWordToolbar() {
    final epoch = _wordModeEpoch;
    return switch (_mode) {
      'Edit' || 'Paragraph' => WordEditToolbar(
        enabled: _canMutateWord,
        onSelectionMenuOpened: _leaseAction(
          epoch,
          () => _offlineWord?.preserveSelection(),
        ),
        onSelectionMenuClosed: () => _offlineWord?.clearPreservedSelection(),
        paragraphTools: _mode == 'Paragraph',
        fontFamilyKey: _wordFontFamilyKey,
        selectedFont: _offlineWord?.fontFamily.isNotEmpty == true
            ? _offlineWord!.fontFamily
            : _wordDocument?.fontFamily ?? _selectedFont,
        fontSize:
            _offlineWord?.fontSize ??
            _wordDocument?.fontSize.round() ??
            _fontSize,
        alignment:
            _offlineWord?.alignment ??
            _wordDocument?.alignment ??
            _wordAlignment,
        isBold: _offlineWord?.isBold ?? _wordDocument?.isBold ?? false,
        isItalic: _offlineWord?.isItalic ?? _wordDocument?.isItalic ?? false,
        isUnderlined:
            _offlineWord?.isUnderline ?? _wordDocument?.isUnderlined ?? false,
        isStrikethrough:
            _offlineWord?.isStrikethrough ??
            _wordDocument?.isStrikethrough ??
            false,
        isBulletList:
            _offlineWord?.isBulletList ?? _wordDocument?.isBulletList ?? false,
        isNumberedList:
            _offlineWord?.isOrderedList ??
            _wordDocument?.isNumberedList ??
            false,
        fontColor: _offlineWord != null
            ? _parseHexColor(_offlineWord!.fontColor, _fontColor)
            : _parseHexColor(_wordDocument?.fontColor ?? "000000", _fontColor),
        highlightColor: _offlineWord != null
            ? _parseHighlightColor(
                _offlineWord!.highlightColor,
                _highlightColor,
              )
            : wordHighlightColor(_wordDocument?.highlightColor) ??
                  Colors.transparent,
        onFontFamilyTap: _leaseAction(epoch, _showFontFamilySheet),
        onFontSizeChanged: _leaseValue<int>(epoch, (newSize) {
          setState(() => _fontSize = newSize);
          if (_offlineWord != null) {
            _offlineWord!.setFontSize(newSize);
          } else if (_wordDocument != null) {
            _editWord(() => _wordDocument!.setFontSize(newSize.toDouble()));
          }
        }),
        onAlignmentChanged: _leaseValue<String>(epoch, (newAlign) {
          setState(() {
            _wordAlignment = newAlign;
            if (_offlineWord != null) {
              _offlineWord!.alignment = newAlign;
            }
          });
          if (_offlineWord != null) {
            _offlineWord!.setAlignment(newAlign);
          } else if (_wordDocument != null) {
            _editWord(() => _wordDocument!.setAlignment(newAlign));
          }
        }),
        onToggleBold: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.toggleBold();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleBold);
          }
        }),
        onToggleItalic: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.toggleItalic();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleItalic);
          }
        }),
        onToggleUnderline: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.toggleUnderline();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleUnderline);
          }
        }),
        onToggleStrikethrough: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.toggleStrikethrough();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleStrikethrough);
          }
        }),
        onFontColorTap: _leaseAction(epoch, _showFontColorSheet),
        onHighlightColorTap: _leaseAction(epoch, _showHighlightColorSheet),
        onCut: _leaseAction(epoch, _handleWordCut),
        onPaste: _leaseAction(epoch, _handleWordPaste),
        onCopy: _leaseAction(epoch, _handleWordCopy),
        onDelete: _leaseAction(epoch, _handleWordDelete),
        onBulletList: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.toggleBulletList();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleBulletList);
          }
        }),
        onNumberedList: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.toggleNumberedList();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleNumberedList);
          }
        }),
        onIndentDecrease: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.decreaseIndent();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.decreaseIndent);
          }
        }),
        onIndentIncrease: _leaseAction(epoch, () {
          if (_offlineWord != null) {
            _offlineWord!.increaseIndent();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.increaseIndent);
          }
        }),
      ),
      'Insert' => WordInsertToolbar(
        enabled:
            !_wordMediaBusy &&
            !_capturingWord &&
            !_loading &&
            (_offlineWord?.ready ?? true),
        hasSelectedImage:
            _offlineWord?.hasSelectedImage ??
            (_wordDocument?.selectedImage != null),
        isInTable: _offlineWord?.isInTable ?? _wordDocument?.isInTable ?? false,
        onInsertPageBreak: _leaseAction(epoch, _handleInsertPageBreak),
        onInsertImage: _leaseAction(epoch, _handleInsertImage),
        onInsertCamera: _leaseOptional(
          epoch,
          (Platform.isAndroid || Platform.isIOS)
              ? () => _runWordMedia(() => _wordMedia.image(camera: true))
              : null,
        ),
        onReplaceImage: _leaseAction(
          epoch,
          () => _runWordMedia(() => _wordMedia.image(replace: true)),
        ),
        onResizeImage: _leaseAction(
          epoch,
          () => _runWordMedia(_wordMedia.resizeImage),
        ),
        onInsertTable: _leaseAction(
          epoch,
          () => _runWordMedia(_wordMedia.insertTable),
        ),
        onTableAction: _leaseValue<String>(
          epoch,
          (action) => _runWordMedia(() => _wordMedia.tableAction(action)),
        ),
        onTableMenuOpened: _leaseAction(
          epoch,
          () => _offlineWord?.preserveSelection(),
        ),
        onTableMenuCancelled: _leaseAction(
          epoch,
          () => _offlineWord?.clearPreservedSelection(),
        ),
      ),
      'Draw' => WordDrawToolbar(
        onInsert: _leaseOptional(
          epoch,
          _drawingModel.strokes.isEmpty ? null : _insertDrawingObjects,
        ),
        isDrawingEnabled: _isDrawingEnabled,
        drawColor: _drawColor,
        strokeWidth: _strokeWidth,
        onToggleDraw: _leaseAction(
          epoch,
          () => setState(() => _isDrawingEnabled = !_isDrawingEnabled),
        ),
        onColorTap: _leaseAction(epoch, _showDrawColorSheet),
        onThicknessTap: _leaseAction(epoch, _showStrokeThicknessSheet),
        onDelete: _drawingModel.selected == null
            ? null
            : _leaseAction(epoch, () {
                _drawingModel.deleteSelected();
                _commitDrawing();
              }),
        onClear: _drawingModel.strokes.isEmpty
            ? null
            : _leaseAction(epoch, () {
                setState(() {
                  _drawingModel.clear();
                  _drawingHistory.commit();
                });
              }),
      ),
      'Review' => WordReviewToolbar(
        markupMode: _review.markupMode,
        onMarkupMode: _offlineWord == null
            ? null
            : _leaseValue<String>(
                epoch,
                (mode) => _runReview('markupMode', {'mode': mode}),
              ),
        hasSelection: _review.changes.any(
          (e) => e.id == _review.activeChangeId,
        ),
        hasChanges: _review.changes.isNotEmpty,
        hasComments: _review.comments.isNotEmpty,
        onPreviousChange: _leaseAction(epoch, () => _navigateChange(-1)),
        onNextChange: _leaseAction(epoch, () => _navigateChange(1)),
        onAcceptAll: _leaseAction(epoch, () => _runReview('acceptAll')),
        onRejectAll: _leaseAction(epoch, () => _runReview('rejectAll')),
        trackChanges: _review.tracking,
        showChanges: _review.showChanges,
        onToggleTrackChanges: _leaseAction(
          epoch,
          () => _runReview('tracking', {'enabled': !_review.tracking}),
        ),
        onToggleShowChanges: _leaseAction(
          epoch,
          () => _runReview('showChanges', {'enabled': !_review.showChanges}),
        ),
        onAccept: _leaseAction(epoch, () => _decideReview(true)),
        onReject: _leaseAction(epoch, () => _decideReview(false)),
        onComment: _leaseAction(epoch, _handleAddComment),
        onPrevious: _leaseAction(epoch, () => _navigateComment(-1)),
        onNext: _leaseAction(epoch, () => _navigateComment(1)),
        onAuthor: _leaseAction(epoch, _handleAuthorInfo),
      ),
      _ => const SizedBox.shrink(),
    };
  }

  Future<void> _showFontFamilySheet() async {
    if (!_canMutateWord || _fontSheetOpen) return;
    _fontSheetOpen = true;
    final epoch = _wordModeEpoch;
    try {
      await _offlineWord?.preserveSelection();
      if (!mounted) return;
      // Request native IME control before blur/unfocus starts its default
      // closing animation. Both entry paths then share the same sheet motion.
      await hideWordKeyboardImmediately();
      if (!mounted) return;
      FocusManager.instance.primaryFocus?.unfocus();
      // Let actual keyboard insets gate the sheet, without waiting for the
      // WebView bridge acknowledgement after the keyboard has already closed.
      unawaited(
        _offlineWord?.dismissKeyboard().catchError((Object _) {
          // The platform hide below still runs if the WebView is unavailable.
        }),
      );
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      if (!mounted) return;
      final keyboardHidden = Completer<void>();
      _fontKeyboardHidden = keyboardHidden;
      _checkFontKeyboardHidden();
      await keyboardHidden.future;
      _fontKeyboardHidden = null;
      if (!mounted || !_canMutateWord || epoch != _wordModeEpoch) return;
      final font = await showWordFontMenu(
        context,
        selectedFont:
            _offlineWord?.fontFamily ??
            _wordDocument?.fontFamily ??
            _selectedFont,
      );
      if (!mounted ||
          !_canMutateWord ||
          epoch != _wordModeEpoch ||
          font == null) {
        return;
      }
      setState(() => _selectedFont = font);
      if (_offlineWord != null) {
        _offlineWord!.setFontFamily(font);
      } else if (_wordDocument != null) {
        _editWord(() => _wordDocument!.setFontFamily(font));
      }
      await Future.wait<void>([
        SystemChannels.textInput.invokeMethod<void>('TextInput.hide'),
        if (_offlineWord != null) _offlineWord!.dismissKeyboard(),
      ]);
    } finally {
      _fontSheetOpen = false;
      _offlineWord?.clearPreservedSelection();
    }
  }

  Future<void> _hideKeyboard() async {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    FocusScope.of(context).unfocus();
    await Future.wait<void>([
      hideWordKeyboardAnimated(durationMs: 100),
      if (_offlineWord != null) _offlineWord!.dismissKeyboard(),
    ]);
  }

  Future<void> _showFontColorSheet() async {
    if (!_canMutateWord) return;
    final epoch = _wordModeEpoch;
    final hadKeyboard = MediaQuery.of(context).viewInsets.bottom > 0;

    // 1. Preserve selection FIRST while WebView still has focus
    await _offlineWord?.preserveSelection();
    if (!mounted) return;

    // 2. Hide software keyboard immediately and wait ~0.1s if keyboard was open
    await _hideKeyboard();
    if (hadKeyboard) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }

    if (!mounted || !_canMutateWord || epoch != _wordModeEpoch) return;

    final currentColor = _offlineWord != null
        ? _parseHexColor(_offlineWord!.fontColor, _fontColor)
        : _parseHexColor(_wordDocument?.fontColor ?? '000000', _fontColor);

    await showWordFontColorSheet(
      context,
      currentColor: currentColor,
      onColorChanged: (color) {
        if (!_canMutateWord || epoch != _wordModeEpoch) return;
        final hex = editorColorHex(color);
        setState(() => _fontColor = color);
        if (_offlineWord != null) {
          _offlineWord!.setFontColor(hex);
        } else if (_wordDocument != null) {
          _editWord(() => _wordDocument!.setFontColor(hex));
        }
      },
    );
  }

  Future<void> _showHighlightColorSheet() async {
    if (!_canMutateWord) return;
    final epoch = _wordModeEpoch;
    final hadKeyboard = MediaQuery.of(context).viewInsets.bottom > 0;

    // 1. Preserve selection FIRST while WebView still has focus
    await _offlineWord?.preserveSelection();
    if (!mounted) return;

    // 2. Hide software keyboard immediately and wait ~0.1s if keyboard was open
    await _hideKeyboard();
    if (hadKeyboard) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }

    if (!mounted || !_canMutateWord || epoch != _wordModeEpoch) return;

    final currentColor = _offlineWord != null
        ? _parseHighlightColor(_offlineWord!.highlightColor, _highlightColor)
        : (wordHighlightColor(_wordDocument?.highlightColor) ?? _highlightColor);

    await showWordHighlightColorSheet(
      context,
      currentColor: currentColor,
      onColorChanged: (color) {
        if (!_canMutateWord || epoch != _wordModeEpoch) return;
        final value = _colorToHighlightName(color);
        setState(() => _highlightColor = color);
        if (_offlineWord != null) {
          _offlineWord!.setHighlightColor(
            color == Colors.transparent ? '' : editorColorHex(color),
          );
        } else if (_wordDocument != null) {
          _editWord(() => _wordDocument!.setHighlightColor(value));
        }
      },
    );
  }

  String _colorToHighlightName(Color color) {
    if (color == Colors.transparent) return 'none';
    return switch (color.toARGB32()) {
      0xFFFFFF00 => 'yellow',
      0xFF00FF00 => 'green',
      0xFF00FFFF => 'cyan',
      0xFFFF00FF => 'magenta',
      0xFF808000 => 'darkYellow',
      0xFFFF0000 => 'red',
      0xFF0000FF => 'blue',
      0xFF008000 => 'darkGreen',
      0xFF800000 => 'darkRed',
      0xFF000080 => 'darkBlue',
      0xFF008080 => 'darkCyan',
      0xFF800080 => 'darkMagenta',
      0xFF808080 => 'darkGray',
      0xFFC0C0C0 => 'lightGray',
      0xFF000000 => 'black',
      _ => 'none',
    };
  }

  void _showDrawColorSheet() => _showDrawSettingsSheet();
  void _showStrokeThicknessSheet() => _showDrawSettingsSheet();

  void _showDrawSettingsSheet() {
    if (!_canMutateWord) return;
    final epoch = _wordModeEpoch;
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(_offlineWord?.dismissKeyboard());
    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      isScrollControlled: true,
      backgroundColor: Colors.white,
      barrierColor: Colors.black.withValues(alpha: .14),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      clipBehavior: Clip.antiAlias,
      builder: (context) => wordPopupContent(
        context,
        (_) => WordDrawSettings(
          color: _drawColor,
          width: _strokeWidth,
          onColor: (color) {
            if (_canMutateWord && epoch == _wordModeEpoch) {
              setState(() => _drawColor = color);
            }
          },
          onWidth: (width) {
            if (_canMutateWord && epoch == _wordModeEpoch) {
              setState(() => _strokeWidth = width);
            }
          },
        ),
      ),
    );
  }

  Future<void> _handleInsertImage() async {
    await _runWordMedia(() => _wordMedia.image());
  }

  Future<void> _handleWordMoreAction(String action) async {
    switch (action) {
      case 'save':
        await _saveDocument();
      case 'saveAs':
        await _saveAs();
      case 'convert':
        await _convertToPdf();
      case 'page':
        await _goToWordPage();
      case 'print':
        await _printDocument();
      case 'share':
        await _outputWord(WordOutputAction.share);
      case 'download':
        await _outputWord(WordOutputAction.download);
      case 'info':
        await _showDocumentDetails();
      case 'delete':
        await _deleteDocument();
    }
  }

  Future<void> _goToWordPage() async {
    if (_loading || _saving || _wordMediaBusy || _capturingWord) return;
    final info = _offlineWord != null
        ? await _offlineWord!.getPageInfo()
        : (_wordSurfaceKey.currentState?.getPageInfo() ??
              const (currentPage: 1, pageCount: 1));
    if (!mounted) return;
    final strings = WordLocalizations.of(context);
    final total = info.pageCount.clamp(1, 100000);
    final targetPage = await WordGoToPageDialog.show(
      context,
      totalPages: total,
    );
    if (!mounted || targetPage == null) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;

    final ok = _offlineWord != null
        ? await _offlineWord!.goToPage(targetPage)
        : (await _wordSurfaceKey.currentState?.goToPage(targetPage) ?? false);
    if (!mounted) return;
    _showCapability(
      ok
          ? strings.wordGoToPageMoved(targetPage, total)
          : strings.wordGoToPageFailed,
    );
  }

  Future<void> _saveAs() async {
    if (_saving || _loading) return;
    final path = _path;
    final service =
        widget.saveAsFiles ?? LocalDocumentLibrary.instance.fileService;
    final strings = WordLocalizations.of(context);
    if (path == null || service == null) {
      _showCapability(strings.editorStorageUnavailable);
      return;
    }
    setState(() => _saving = true);
    try {
      final name = await WordSaveAsDialog.show(
        context,
        documentName: widget.item.name,
      );
      if (!mounted || name == null || name.trim().isEmpty) return;
      final fileName = name.toLowerCase().endsWith('.docx')
          ? name
          : '$name.docx';
      final FileItem item;
      if (_wordSaver != null) {
        item = await _wordSaver!.exclusive(
          (snapshot) => widget.wordFileStore.saveAs(
            service,
            bytes: snapshot.bytes,
            name: fileName,
          ),
        );
      } else {
        item = await service.importBytes(
          bytes: await File(path).readAsBytes(),
          name: fileName,
        );
      }
      var libraryUpdated = true;
      try {
        await LocalDocumentLibrary.instance.repository.save(item);
        await LocalDocumentLibrary.instance.persistMetadata();
      } catch (_) {
        libraryUpdated = false;
      }
      if (mounted) {
        _showCapability(
          libraryUpdated
              ? strings.editorSavedCopy
              : strings.editorLibraryUpdateFailed,
        );
      }
    } catch (_) {
      if (mounted) {
        _showCapability(
          strings.editorSaveFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _printDocument() async {
    final path = _path;
    if (path == null) {
      _showCapability(
        AppLocalizations.of(context).actionFailed,
        kind: AppAnnouncementKind.error,
      );
      return;
    }
    if (widget.item.type == DocumentFileType.docx) {
      await _convertWordToPdf(print: true);
      return;
    }
    if (widget.item.type != DocumentFileType.pdf) {
      _showCapability(AppLocalizations.of(context).unsupportedMessage);
      return;
    }
    try {
      await Printing.layoutPdf(onLayout: (_) async => File(path).readAsBytes());
    } catch (_) {
      if (mounted) {
        _showCapability(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  Future<void> _convertToPdf() async {
    if (widget.item.type == DocumentFileType.docx) {
      await _convertWordToPdf();
      return;
    }
    if (widget.item.type == DocumentFileType.pdf) {
      _showCapability(AppLocalizations.of(context).unsupportedMessage);
      return;
    }
    if (widget.item.type != DocumentFileType.docx &&
        widget.item.type != DocumentFileType.xlsx &&
        widget.item.type != DocumentFileType.pptx) {
      _showCapability(AppLocalizations.of(context).unsupportedMessage);
      return;
    }
    final service = LocalDocumentLibrary.instance.fileService;
    if (service == null) {
      _showCapability(AppLocalizations.of(context).editorStorageUnavailable);
      return;
    }
    try {
      if (!mounted) return;
      final bytes = await const OfflineDocumentToolService().officeToPdf(
        widget.item,
      );
      final result = await service.importBytes(
        bytes: bytes,
        name: '${widget.item.name.replaceFirst(RegExp(r'\.[^.]+$'), '')}.pdf',
      );
      await LocalDocumentLibrary.instance.repository.save(result);
      await LocalDocumentLibrary.instance.persistMetadata();
      if (mounted) context.push('/result', extra: result);
    } catch (_) {
      if (mounted) {
        _showCapability(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  Future<void> _deleteDocument() async {
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (context) => AlertDialog(
        title: const Text('Delete document?'),
        content: const Text('This file will be removed from the app.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final service = LocalDocumentLibrary.instance.fileService;
    if (service != null) await service.delete(widget.item);
    await LocalDocumentLibrary.instance.repository.delete(widget.item.id);
    await LocalDocumentLibrary.instance.persistMetadata();
    if (mounted) {
      setState(() => _allowExit = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.pop();
      });
    }
  }

  void _showCapability(
    String message, {
    AppAnnouncementKind kind = AppAnnouncementKind.info,
  }) {
    AppAnnouncementBar.show(context, message: message, kind: kind);
  }

  void _refreshViewer() {
    _noteWordChange();
    final rebuild = _rebuildViewer;
    if (!mounted) return;
    if (rebuild != null) {
      setState(() => _viewer = rebuild());
      return;
    }
    final spreadsheet = _spreadsheetDocument;
    if (spreadsheet != null) {
      setState(() => _viewer = SpreadsheetGrid(document: spreadsheet));
      return;
    }
    final presentation = _presentationDocument;
    if (presentation != null) {
      setState(() => _viewer = SlideCanvas(document: presentation));
    }
  }

  Future<void> _showDocumentDetails() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await _offlineWord?.dismissKeyboard();
    var sizeBytes = widget.item.sizeBytes;
    if (_path != null) {
      try {
        sizeBytes = await File(_path!).length();
      } on FileSystemException {
        /* Use the library metadata if unavailable. */
      }
    }
    if (!mounted) return;
    await WordFileInfoSheet.show(
      context,
      item: widget.item,
      sizeBytes: sizeBytes,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.item.type != DocumentFileType.docx) {
      return NonWordDocumentEditorPage(
        item: widget.item,
        initialMode: widget.initialMode,
        initialPdfPassword: widget.initialPdfPassword,
      );
    }
    final blocked =
        _loading ||
        _saving ||
        _wordMediaBusy ||
        _closingWord ||
        _switchingWordMode;
    final canUndo = _mode == 'Draw'
        ? _drawingHistory.history.canUndo
        : _offlineWord?.canUndo ?? _history.canUndo;
    final canRedo = _mode == 'Draw'
        ? _drawingHistory.history.canRedo
        : _offlineWord?.canRedo ?? _history.canRedo;
    void undo() {
      if (!_canMutateWord) return;
      if (_mode == 'Draw') {
        setState(_drawingHistory.undo);
      } else if (_offlineWord != null) {
        _offlineWord!.undo();
      } else {
        _undo?.call();
      }
    }

    void redo() {
      if (!_canMutateWord) return;
      if (_mode == 'Draw') {
        setState(_drawingHistory.redo);
      } else if (_offlineWord != null) {
        _offlineWord!.redo();
      } else {
        _redo?.call();
      }
    }

    Future<void> more() async {
      final action = await WordMoreMenu.show(
        context,
        canSave: _hasUnsavedChanges && !blocked,
      );
      if (mounted && action != null) await _handleWordMoreAction(action);
    }

    final strings = wordStrings(context);
    return PopScope(
      canPop: _allowExit,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          if (_wordSearchVisible) {
            _closeWordSearch();
          } else if (_wordFullScreen) {
            _toggleWordFullScreen();
          } else {
            _requestExit();
          }
        }
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: _wordFullScreen
            ? null
            : _wordSearchVisible
            ? WordSearchSheet(
                onClose: _closeWordSearch,
                onFind: (query, index) async {
                  if (_offlineWord != null) {
                    return _offlineWord!.findText(query, index);
                  }
                  return _wordSurfaceKey.currentState?.findText(query, index) ??
                      (count: 0, index: -1);
                },
              )
            : WordAppBar(
                mode: _mode,
                modes: _modes,
                readOnly: _readingWord,
                onBack: _requestExit,
                canUndo: canUndo,
                canRedo: canRedo,
                onUndo: undo,
                onRedo: redo,
                onModeChanged: _changeWordMode,
                onToggleFit: _toggleWordPageRail,
                onMore: more,
                onSearch: blocked ? null : _showWordSearch,
                onShare: blocked ? null : _showWordShareOptions,
                onSave: blocked || !_hasUnsavedChanges ? null : _saveDocument,
                onDone: blocked || _wordSavePromptOpen
                    ? null
                    : _confirmFinishWordEditing,
                isSaving: _saving || _wordMediaBusy || _closingWord,
                isEditingBlocked: blocked,
                documentName: widget.item.name,
                hasUnsavedChanges: _hasUnsavedChanges,
              ),
        bottomNavigationBar: _wordFullScreen || !_readingWord
            ? null
            : WordActionBar(
                readOnly: _readingWord,
                enabled: !blocked && _error == null,
                onView: _readingWord ? _goToWordPage : _finishWordEditing,
                onEdit: _enterWordEditing,
                onPrint: () => _convertWordToPdf(print: true),
                onShare: _showWordShareOptions,
                onFullScreen: _toggleWordFullScreen,
                onMore: more,
              ),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final status =
                _wordSaveStatus ??
                (_readingWord
                    ? strings.wordReadStatus
                    : _hasUnsavedChanges
                    ? strings.wordEditStatus
                    : strings.wordSourceSaved);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  liveRegion: true,
                  label: status,
                  child: const SizedBox.shrink(
                    key: ValueKey('word-save-status'),
                  ),
                ),
                if (!_readingWord && !_wordSearchVisible)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: (constraints.maxHeight * .45).clamp(40, 120),
                    ),
                    child: SingleChildScrollView(
                      child: IgnorePointer(
                        ignoring: blocked,
                        child: KeyedSubtree(
                          key: _wordToolbarKey,
                          child: _buildWordToolbar(),
                        ),
                      ),
                    ),
                  ),
                Expanded(
                  child: DocumentLoadingOverlay(
                    loading: _loading,
                    backgroundColor: Colors.white,
                    child: _loading
                        ? const SizedBox.expand()
                        : _error != null
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(_error!),
                            ),
                          )
                        : Stack(
                            children: [
                              Positioned.fill(
                                child: Stack(
                                  children: [
                                    Positioned.fill(
                                      child: IgnorePointer(
                                        ignoring:
                                            _wordMediaBusy ||
                                            _switchingWordMode ||
                                            !(_offlineWord?.modeCertain ??
                                                true),
                                        child: _viewer,
                                      ),
                                    ),
                                    Positioned.fill(
                                      child: WordDrawingOverlay(
                                        paintStoredInk: false,
                                        isDrawMode:
                                            !_readingWord && _mode == 'Draw',
                                        isDrawingEnabled:
                                            _isDrawingEnabled && _canMutateWord,
                                        drawColor: _drawColor,
                                        strokeWidth: _strokeWidth,
                                        drawingModel: _drawingModel,
                                        onDrawingChanged: _commitDrawing,
                                        anchors:
                                            _offlineWord?.drawingAnchors ??
                                            _drawingAnchors,
                                        enabled: _canMutateWord && !blocked,
                                      ),
                                    ),
                                    if (_wordSaver?.status ==
                                            WordDraftStatus.failed ||
                                        _wordRecoveryMessage != null)
                                      Positioned(
                                        top: 8,
                                        left: 12,
                                        right: 12,
                                        child: Material(
                                          color: const Color(0xFFFFF1D6),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.all(8),
                                            child: Text(
                                              status,
                                              maxLines: 3,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (!_readingWord && _mode == 'Review')
                                      Positioned(
                                        bottom: 8,
                                        left: 12,
                                        right: 12,
                                        child: Material(
                                          elevation:
                                              _review.comments.isEmpty &&
                                                  _review.changes.isEmpty
                                              ? 0
                                              : 3,
                                          color: WordUi.surface(context),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          child: WordReviewPanel(
                                            state: _review,
                                            onEditComment: _editReviewComment,
                                            onDeleteComment: (id) => _runReview(
                                              'deleteComment',
                                              {'id': id},
                                            ),
                                            onChange: (id) => _runReview(
                                              'selectChange',
                                              {'id': id},
                                            ),
                                            onComment: (id) => _runReview(
                                              'selectComment',
                                              {'id': id},
                                            ),
                                          ),
                                        ),
                                      ),
                                    if (_readingWord &&
                                        !_wordFullScreen &&
                                        !_wordSearchVisible &&
                                        !_wordPageRailVisible) ...[
                                      Positioned(
                                        top: 16,
                                        left: 16,
                                        child: WordPageIndicator(
                                          current:
                                              _offlineWord?.currentPage ??
                                              _nativePageInfo.currentPage,
                                          total:
                                              _offlineWord?.pageCount ??
                                              _nativePageInfo.pageCount,
                                          onTap: _toggleWordPageRail,
                                        ),
                                      ),
                                      Positioned(
                                        top: 16,
                                        right: 12,
                                        child: Material(
                                          color: WordUi.surface(context),
                                          elevation: 2,
                                          shadowColor: Colors.black.withValues(alpha: .08),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(11),
                                            side: BorderSide(
                                              color: Colors.black.withValues(alpha: .05),
                                            ),
                                          ),
                                          child: InkWell(
                                            key: const ValueKey('word-floating-rail-button'),
                                            borderRadius: BorderRadius.circular(11),
                                            onTap: _toggleWordPageRail,
                                            child: Padding(
                                              padding: const EdgeInsets.all(7),
                                              child: WordAssetIcon(
                                                'home/filter-sort',
                                                color: WordUi.activeColor(context),
                                                size: 18,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                    if (_wordFullScreen)
                                      Positioned(
                                        top:
                                            MediaQuery.paddingOf(context).top +
                                            12,
                                        right: 12,
                                        child: Material(
                                          color: WordUi.surface(context),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          elevation: 3,
                                          child: IconButton(
                                            key: const ValueKey(
                                              'word-exit-fullscreen',
                                            ),
                                            tooltip: WordLocalizations.of(
                                              context,
                                            ).wordExitFullScreen,
                                            onPressed: _toggleWordFullScreen,
                                            icon: const WordAssetIcon(
                                              'word_editor/view/fullscreen',
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              if (_wordPageRailVisible && !_wordFullScreen)
                                Positioned(
                                  top: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: WordPageRail(
                                    current:
                                        _offlineWord?.currentPage ??
                                        _nativePageInfo.currentPage,
                                    total:
                                        _offlineWord?.pageCount ??
                                        _nativePageInfo.pageCount,
                                    texts:
                                        _offlineWord?.pagePreviewTexts ??
                                        (_wordDocument?.plainText.split('\f') ??
                                            const []),
                                    images:
                                        _offlineWord?.pagePreviewImages ??
                                        const {},
                                    useImages: _offlineWord != null,
                                    imagesFailed:
                                        _offlineWord?.pagePreviewsFailed ??
                                        false,
                                    strokes: _drawingModel.strokes,
                                    anchors:
                                        _offlineWord?.drawingAnchors ??
                                        _drawingAnchors,
                                    onPage: _selectWordRailPage,
                                    onClose: _toggleWordPageRail,
                                    onFirstPage: () => _selectWordRailPage(1),
                                    onLastPage: () => _selectWordRailPage(
                                      _offlineWord?.pageCount ??
                                          _nativePageInfo.pageCount,
                                    ),
                                    isReflow: _isWordReflow,
                                    onToggleReflow: _toggleWordReflow,
                                  ),
                                ),
                            ],
                          ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
