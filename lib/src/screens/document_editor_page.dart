import 'dart:io';
import 'dart:convert';
import 'dart:async';
import 'package:document_app/engines/docx/src/persistence/word_save_coordinator.dart';
import 'package:document_app/engines/docx/src/persistence/word_draft_store.dart';
import 'package:document_app/engines/docx/src/persistence/word_snapshot_builder.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_object.dart';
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
import '../services/word_review_identity.dart';
import '../services/word_output_service.dart';
import '../services/word_pdf/word_pdf_service.dart';
import '../services/word_pdf/word_pdf_publisher.dart';
import '../services/offline_document_tool_service.dart';
import '../services/document_printing.dart';
import '../l10n/word_localizations.dart';
import 'non_word_document_editor_page.dart';
import 'word_editor_ui.dart';
import 'word_font_menu.dart';
import 'word_popup_theme.dart';
import 'word_media_actions.dart';
import 'word_pdf_dialog_session.dart';
import 'word_review_panel.dart';

part 'word_editor_persistence.dart';
part 'word_editor_recovery.dart';
part 'word_editor_output.dart';
part 'word_editor_pdf.dart';
part 'word_editor_review.dart';
part 'word_editor_lifecycle_actions.dart';
part 'word_editor_toolbar_actions.dart';
part 'word_editor_format_controls.dart';
part 'word_editor_document_actions.dart';
part 'word_editor_page_widgets.dart';

class DocumentEditorArgs {
  const DocumentEditorArgs({required this.item, this.pdfPassword});

  final FileItem item;
  final String? pdfPassword;
}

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
    super.key,
  });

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
  void _setEditorState(VoidCallback update) => setState(update);

  String? _wordPreviewInk;
  List<DrawingPreview> _wordPreviews = [];
  WordSaveCoordinator<_WordSnapshot>? _wordSaver;
  @visibleForTesting
  WordSaveCoordinator<WordSaveSnapshot>? get wordSaveCoordinator => _wordSaver;
  String _wordSourceHash = '';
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
  bool _allowExit = false;
  bool _exitPromptOpen = false;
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

  WordMediaActions get _wordMedia => WordMediaActions(
    context: context,
    native: _wordDocument,
    web: _offlineWord,
    edit: _editWordStructure,
    pickImage: widget.wordImagePicker,
  );

  Future<void> _runWordMedia(Future<void> Function() action) async {
    if (_wordMediaBusy || _capturingWord || _loading) return;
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
  String _mode = 'Edit';
  String? _pdfDraft;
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
    _mode = _modes.contains(widget.initialMode)
        ? widget.initialMode!
        : _modes.first;
    _drawingModel.addListener(_syncDrawingInk);
    _drawingModel.visualChanges.addListener(_previewDrawingInk);
    _open();
  }

  bool _drawingPreviewPending = false;
  void _previewDrawingInk() {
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
    if (_loading || _saving || _capturingWord || _wordMediaBusy) return;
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
        _showCapability(reviewStrings(context).wordPageBreakUnavailable);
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
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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

  Color _accent(BuildContext context) => switch (widget.item.type) {
    DocumentFileType.docx => DocumentSemanticColor.word.resolve(
      Theme.of(context).colorScheme,
    ),
    DocumentFileType.xlsx => DocumentSemanticColor.sheet.resolve(
      Theme.of(context).colorScheme,
    ),
    DocumentFileType.pptx => DocumentSemanticColor.slide.resolve(
      Theme.of(context).colorScheme,
    ),
    DocumentFileType.pdf => DocumentSemanticColor.pdf.resolve(
      Theme.of(context).colorScheme,
    ),
    _ => Theme.of(context).colorScheme.primary,
  };

  @override
  Widget build(BuildContext context) {
    if (widget.item.type != DocumentFileType.docx) {
      return NonWordDocumentEditorPage(
        item: widget.item,
        initialMode: widget.initialMode,
        initialPdfPassword: widget.initialPdfPassword,
      );
    }
    final accent = _accent(context);
    final isWord = widget.item.type == DocumentFileType.docx;

    return PopScope(
      canPop:
          _allowExit ||
          (!isWord && !_hasUnsavedChanges && !_saving && !_wordMediaBusy),
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _requestExit();
      },
      child: Scaffold(
        appBar: isWord
            ? WordAppBar(
                textScale: MediaQuery.textScalerOf(context).scale(1),
                isSaving: _saving || _wordMediaBusy || _closingWord,
                isEditingBlocked: _wordMediaBusy || _closingWord,
                mode: _mode,
                modes: _modes,
                onBack: _saving ? () {} : _requestExit,
                canUndo: _mode == 'Draw'
                    ? _drawingHistory.history.canUndo
                    : _offlineWord != null
                    ? true
                    : _history.canUndo,
                canRedo: _mode == 'Draw'
                    ? _drawingHistory.history.canRedo
                    : _offlineWord != null
                    ? true
                    : _history.canRedo,
                onUndo: _mode == 'Draw'
                    ? () => setState(_drawingHistory.undo)
                    : _offlineWord != null
                    ? () => _offlineWord!.undo()
                    : _undo,
                onRedo: _mode == 'Draw'
                    ? () => setState(_drawingHistory.redo)
                    : _offlineWord != null
                    ? () => _offlineWord!.redo()
                    : _redo,
                onModeChanged: _changeWordMode,
                onSelectMode: _showModeSelectionSheet,
                onToggleFit: _goToWordPage,
                onMore: () async {
                  final action = await WordMoreMenu.show(context);
                  if (action != null) _handleWordMoreAction(action);
                },
                documentName: widget.item.name,
                hasUnsavedChanges: _hasUnsavedChanges,
              )
            : AppBar(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                title: Text(
                  '${widget.item.name}${_hasUnsavedChanges ? ' *' : ''}',
                ),
                leading: IconButton(
                  tooltip: 'Back',
                  onPressed: _saving ? null : _requestExit,
                  icon: const AppIconifyMaterial(Icons.arrow_back),
                ),
                actions: [
                  if (widget.item.type == DocumentFileType.pdf)
                    IconButton(
                      tooltip: 'Share',
                      onPressed: _sharePdf,
                      icon: const AppIconifyMaterial(Icons.ios_share_outlined),
                    ),
                  IconButton(
                    tooltip: 'Save',
                    onPressed:
                        _save == null ||
                            _saving ||
                            (_offlineWord != null && !_offlineWord!.ready)
                        ? null
                        : _saveDocument,
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const AppIconifyMaterial(Icons.save_outlined),
                  ),
                  IconButton(
                    tooltip: 'More',
                    onPressed: _showEditorMenu,
                    icon: const AppIconifyMaterial(Icons.more_horiz),
                  ),
                ],
              ),
        body: Column(
          children: [
            if (isWord)
              Semantics(
                liveRegion: true,
                child: SizedBox(
                  height: 22,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 3,
                    ),
                    child: Text(
                      _wordSaveStatus ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      key: const ValueKey('word-save-status'),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                ),
              ),
            if (isWord)
              IgnorePointer(
                ignoring: _loading || _wordMediaBusy,
                child: KeyedSubtree(
                  key: _wordToolbarKey,
                  child: EditorChromeTransition(child: _buildWordToolbar()),
                ),
              )
            else if (_offlineWord == null) ...[
              _EditorToolbar(
                accent: accent,
                canSave: _save != null,
                canUndo: _history.canUndo,
                canRedo: _history.canRedo,
                onUndo: _undo,
                onRedo: _redo,
                mode: _mode,
                modes: _modes,
                onModeChanged: (value) {
                  if (value != null) setState(() => _mode = value);
                },
                onAction: _handleTopAction,
              ),
              _ContextToolbar(
                mode: _mode,
                accent: accent,
                onAction: _handleContextAction,
                pdfEditor: _pdfEditor,
              ),
            ],
            if (isWord && _mode == 'Review' && !_loading && _error == null)
              IgnorePointer(
                ignoring: _wordMediaBusy || _saving || _capturingWord,
                child: WordReviewPanel(
                  state: _review,
                  onEditComment: _editReviewComment,
                  onDeleteComment: (id) =>
                      _runReview('deleteComment', {'id': id}),
                  onChange: (id) => _runReview('selectChange', {'id': id}),
                  onComment: (id) => _runReview('selectComment', {'id': id}),
                ),
              ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Text(_error!, textAlign: TextAlign.center),
                      ),
                    )
                  : Column(
                      children: [
                        if (_pdfDraft != null)
                          Card(
                            margin: const EdgeInsets.fromLTRB(
                              AppSpacing.md,
                              AppSpacing.sm,
                              AppSpacing.md,
                              0,
                            ),
                            child: ListTile(
                              leading: const AppIconifyMaterial(
                                Icons.edit_note_outlined,
                              ),
                              title: const Text('Local PDF draft'),
                              subtitle: Text(_pdfDraft!),
                              trailing: IconButton(
                                tooltip: 'Delete draft',
                                onPressed: () => _handlePdfAction('Delete'),
                                icon: const AppIconifyMaterial(
                                  Icons.delete_outline,
                                ),
                              ),
                            ),
                          ),
                        Expanded(
                          child: Stack(
                            children: [
                              Positioned.fill(
                                child: Padding(
                                  padding: isWord
                                      ? EdgeInsets.zero
                                      : const EdgeInsets.all(AppSpacing.md),
                                  child: IgnorePointer(
                                    ignoring:
                                        (!isWord && _saving) || _wordMediaBusy,
                                    child: _viewer,
                                  ),
                                ),
                              ),
                              if (isWord)
                                Positioned.fill(
                                  child: WordDrawingOverlay(
                                    paintStoredInk: false,
                                    isDrawMode: _mode == 'Draw',
                                    isDrawingEnabled: _isDrawingEnabled,
                                    drawColor: _drawColor,
                                    strokeWidth: _strokeWidth,
                                    drawingModel: _drawingModel,
                                    onDrawingChanged: _commitDrawing,
                                    anchors:
                                        _offlineWord?.drawingAnchors ??
                                        _drawingAnchors,
                                    enabled: !_wordMediaBusy && !_loading,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
