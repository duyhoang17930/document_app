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
import 'zip_archive_page.dart';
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
import '../services/document_thumbnail_service.dart';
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
part 'document_editor_word_actions.dart';
part 'document_editor_word_toolbar.dart';
part 'document_editor_word_output_actions.dart';
part 'document_editor_word_save.dart';
part 'document_editor_word_open.dart';

class DocumentEditorPage extends StatefulWidget {
  const DocumentEditorPage({
    required this.item,
    this.initialMode,
    this.initialPdfPassword,
    this.fileService,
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
  final SandboxFileService? fileService;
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
      debugPrint(
        '[WordPageRail] visible elapsedMs=${watch.elapsedMilliseconds}',
      );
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

  Future<SandboxFileService?> _storageFiles() async {
    final injected = widget.fileService;
    if (injected != null) return injected;
    final library = LocalDocumentLibrary.instance;
    return library.fileService ?? await library.initializeForDisplay();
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

  @override
  Widget build(BuildContext context) {
    if (widget.item.type == DocumentFileType.zip ||
        (widget.item.type == DocumentFileType.unknown &&
            DocumentFileType.fromFileName(widget.item.name) ==
                DocumentFileType.zip)) {
      return ZipArchivePage(item: widget.item, fileService: widget.fileService);
    }
    if (widget.item.type != DocumentFileType.docx) {
      return NonWordDocumentEditorPage(
        item: widget.item,
        fileService: widget.fileService,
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
        showPageRailToggle: MediaQuery.sizeOf(context).width < 600,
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
                                right: _wordPageRailVisible && !_wordFullScreen
                                    ? 60
                                    : 0,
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
                                          shadowColor: Colors.black.withValues(
                                            alpha: .08,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              11,
                                            ),
                                            side: BorderSide(
                                              color: Colors.black.withValues(
                                                alpha: .05,
                                              ),
                                            ),
                                          ),
                                          child: InkWell(
                                            key: const ValueKey(
                                              'word-floating-rail-button',
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              11,
                                            ),
                                            onTap: _toggleWordPageRail,
                                            child: Padding(
                                              padding: const EdgeInsets.all(7),
                                              child: WordAssetIcon(
                                                'home/filter-sort',
                                                color: WordUi.activeColor(
                                                  context,
                                                ),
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
