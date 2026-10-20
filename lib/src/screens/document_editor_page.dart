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

class DocumentEditorPage extends StatefulWidget {
  const DocumentEditorPage({
    required this.item,
    this.initialMode,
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

  Future<void> _open() async {
    final path = _path;
    if (path == null) {
      setState(() {
        _loading = false;
        _error = 'This file is not available in local storage.';
      });
      return;
    }

    try {
      final draftFile = File('$path.document-app-draft.txt');
      if (await draftFile.exists()) {
        _pdfDraft = await draftFile.readAsString();
      }
      Widget viewer;
      Future<void> Function()? save;
      switch (widget.item.type) {
        case DocumentFileType.docx:
          final source = await widget.wordFileStore.read(Uri.file(path));
          _wordSourceHash = await compute(wordSourceHash, source);
          if (!mounted) return;
          final opened = await _recoverWordDraft(source);
          if (!mounted) return;
          final author = await widget.reviewIdentity.load();
          if (!mounted) return;
          final prepared = await compute(prepareDrawingDocument, opened);
          if (!mounted) return;
          _drawingObjectSources = await compute(
            readDrawingObjectSources,
            prepared.bytes,
          );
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
            );
            _offlineWord = controller;
            if (_wordRestored) controller.markRestored();
            controller.contentChanges.addListener(_noteWordChange);
            controller.addListener(_wordStateChanged);
            viewer = OfflineWordSurface(
              bytes: docBytes,
              controller: controller,
            );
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
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<bool> _saveDocument() async {
    final save = _save;
    if (save == null || _saving || _wordMediaBusy) return false;
    final savedXml = _wordDocument?.documentXml;
    setState(() => _saving = true);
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              !libraryUpdated
                  ? strings.editorLibraryUpdateFailed
                  : _hasUnsavedChanges
                  ? strings.editorSnapshotSaved
                  : strings.editorSaved,
            ),
          ),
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            action: diagnostic == null
                ? null
                : SnackBarAction(
                    label: WordLocalizations.of(
                      context,
                    ).wordCopySaveDiagnostics,
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: diagnostic));
                    },
                  ),
            content: Text(
              [
                WordLocalizations.of(context).editorSaveFailed,
                if (_wordSaver?.failureDetail case final String phase)
                  WordLocalizations.of(context).wordSaveFailureCode(phase),
              ].join(' '),
            ),
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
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
    if (_hasUnsavedChanges) {
      _exitPromptOpen = true;
      final choice = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Unsaved changes'),
          content: const Text(
            'Save your changes before leaving this document?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Keep editing'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, 'discard'),
              child: const Text('Discard and exit'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, 'save'),
              child: const Text('Save and exit'),
            ),
          ],
        ),
      );
      _exitPromptOpen = false;
      if (!mounted || choice == null) return;
      if (choice == 'discard' && _wordSaver != null) {
        setState(() => _closingWord = true);
        try {
          await _wordSaver!.settle();
          if (!_wordDraftBlocked) {
            await widget.wordDraftStore.discard(widget.item.id);
          }
        } catch (_) {
          if (mounted) setState(() => _closingWord = false);
          if (mounted) {
            _showCapability(WordLocalizations.of(context).wordDraftFailed);
          }
          return;
        }
      }
      if (choice == 'save' && (!await _saveDocument() || _hasUnsavedChanges)) {
        return;
      }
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

  Future<void> _sharePdf() async {
    final path = _path;
    if (path == null || widget.item.type != DocumentFileType.pdf) return;
    try {
      await Printing.sharePdf(
        bytes: await File(path).readAsBytes(),
        filename: widget.item.name,
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not share document: $error')),
        );
      }
    }
  }

  List<String> get _modes => switch (widget.item.type) {
    DocumentFileType.pdf => const [
      'Annotate',
      'Review',
      'Sign',
      'Insert',
      'Draw',
    ],
    DocumentFileType.docx => const ['Edit', 'Insert', 'Draw', 'Review'],
    DocumentFileType.xlsx => const ['Edit', 'Formula', 'Insert', 'Format'],
    DocumentFileType.pptx => const ['Edit', 'Insert', 'Format'],
    _ => const ['Preview'],
  };

  String _modeLabel(String m) => WordLocalizations.of(context).wordMode(m);

  void _changeWordMode(String mode) {
    setState(() {
      _mode = mode;
      if (mode == 'Draw') _isDrawingEnabled = true;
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

  void _showModeSelectionSheet() {
    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              margin: const EdgeInsets.symmetric(vertical: 8),
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            for (final m in _modes)
              ListTile(
                leading: Icon(
                  WordAppBar.modeIcon(m),
                  color: _mode == m ? const Color(0xFF1B5EBE) : Colors.black87,
                ),
                title: Text(
                  _modeLabel(m),
                  style: TextStyle(
                    fontWeight: _mode == m
                        ? FontWeight.bold
                        : FontWeight.normal,
                    color: _mode == m
                        ? const Color(0xFF1B5EBE)
                        : Colors.black87,
                  ),
                ),
                trailing: _mode == m
                    ? const Icon(Icons.check, color: Color(0xFF1B5EBE))
                    : null,
                onTap: () {
                  Navigator.pop(context);
                  _changeWordMode(m);
                },
              ),
          ],
        ),
      ),
    );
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
    if (_offlineWord != null) {
      final text = await _offlineWord!.selectionText();
      if (text.isEmpty) return;
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) _offlineWord?.deleteSelection();
    } else if (_wordDocument != null) {
      final text = _wordDocument!.selectedText;
      if (text.isEmpty) return;
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) _editWord(() => _wordDocument!.replaceSelection(''));
    }
  }

  Future<void> _handleWordCopy() async {
    final text = _offlineWord != null
        ? await _offlineWord!.selectionText()
        : _wordDocument?.selectedText ?? '';
    if (text.isNotEmpty) await Clipboard.setData(ClipboardData(text: text));
  }

  Future<void> _handleWordPaste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (!mounted || text == null || text.isEmpty) return;
    if (_offlineWord != null) {
      _offlineWord!.paste(text);
    } else if (_wordDocument != null) {
      _editWord(() => _wordDocument!.replaceSelection(text));
    }
  }

  void _handleWordDelete() {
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
    return switch (_mode) {
      'Edit' => WordEditToolbar(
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
        onFontFamilyTap: _showFontFamilySheet,
        onFontSizeChanged: (newSize) {
          setState(() => _fontSize = newSize);
          if (_offlineWord != null) {
            _offlineWord!.setFontSize(newSize);
          } else if (_wordDocument != null) {
            _editWord(() => _wordDocument!.setFontSize(newSize.toDouble()));
          }
        },
        onAlignmentChanged: (newAlign) {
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
        },
        onToggleBold: () {
          if (_offlineWord != null) {
            setState(() => _offlineWord!.isBold = !_offlineWord!.isBold);
            _offlineWord!.toggleBold();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleBold);
          }
        },
        onToggleItalic: () {
          if (_offlineWord != null) {
            setState(() => _offlineWord!.isItalic = !_offlineWord!.isItalic);
            _offlineWord!.toggleItalic();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleItalic);
          }
        },
        onToggleUnderline: () {
          if (_offlineWord != null) {
            setState(
              () => _offlineWord!.isUnderline = !_offlineWord!.isUnderline,
            );
            _offlineWord!.toggleUnderline();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleUnderline);
          }
        },
        onToggleStrikethrough: () {
          if (_offlineWord != null) {
            setState(
              () => _offlineWord!.isStrikethrough =
                  !_offlineWord!.isStrikethrough,
            );
            _offlineWord!.toggleStrikethrough();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleStrikethrough);
          }
        },
        onFontColorTap: _showFontColorSheet,
        onHighlightColorTap: _showHighlightColorSheet,
        onCut: _handleWordCut,
        onPaste: _handleWordPaste,
        onCopy: _handleWordCopy,
        onDelete: _handleWordDelete,
        onBulletList: () {
          if (_offlineWord != null) {
            setState(() {
              _offlineWord!.isBulletList = !_offlineWord!.isBulletList;
              if (_offlineWord!.isBulletList) {
                _offlineWord!.isOrderedList = false;
              }
            });
            _offlineWord!.toggleBulletList();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleBulletList);
          }
        },
        onNumberedList: () {
          if (_offlineWord != null) {
            setState(() {
              _offlineWord!.isOrderedList = !_offlineWord!.isOrderedList;
              if (_offlineWord!.isOrderedList) {
                _offlineWord!.isBulletList = false;
              }
            });
            _offlineWord!.toggleNumberedList();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.toggleNumberedList);
          }
        },
        onIndentDecrease: () {
          if (_offlineWord != null) {
            _offlineWord!.decreaseIndent();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.decreaseIndent);
          }
        },
        onIndentIncrease: () {
          if (_offlineWord != null) {
            _offlineWord!.increaseIndent();
          } else if (_wordDocument != null) {
            _editWord(_wordDocument!.increaseIndent);
          }
        },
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
        onInsertPageBreak: _handleInsertPageBreak,
        onInsertImage: _handleInsertImage,
        onInsertCamera: (Platform.isAndroid || Platform.isIOS)
            ? () => _runWordMedia(() => _wordMedia.image(camera: true))
            : null,
        onReplaceImage: () =>
            _runWordMedia(() => _wordMedia.image(replace: true)),
        onResizeImage: () => _runWordMedia(_wordMedia.resizeImage),
        onInsertTable: () => _runWordMedia(_wordMedia.insertTable),
        onTableAction: (action) =>
            _runWordMedia(() => _wordMedia.tableAction(action)),
        onTableMenuOpened: () => _offlineWord?.preserveSelection(),
        onTableMenuCancelled: () => _offlineWord?.clearPreservedSelection(),
      ),
      'Draw' => WordDrawToolbar(
        onInsert: _drawingModel.strokes.isEmpty ? null : _insertDrawingObjects,
        isDrawingEnabled: _isDrawingEnabled,
        drawColor: _drawColor,
        strokeWidth: _strokeWidth,
        onToggleDraw: () =>
            setState(() => _isDrawingEnabled = !_isDrawingEnabled),
        onColorTap: _showDrawColorSheet,
        onThicknessTap: _showStrokeThicknessSheet,
        onDelete: () {
          _drawingModel.deleteSelected();
          _commitDrawing();
        },
        onClear: () {
          setState(() {
            _drawingModel.clear();
            _drawingHistory.commit();
          });
        },
      ),
      'Review' => WordReviewToolbar(
        markupMode: _review.markupMode,
        onMarkupMode: _offlineWord == null
            ? null
            : (mode) => _runReview('markupMode', {'mode': mode}),
        hasSelection: _review.changes.any(
          (e) => e.id == _review.activeChangeId,
        ),
        hasChanges: _review.changes.isNotEmpty,
        hasComments: _review.comments.isNotEmpty,
        onPreviousChange: () => _navigateChange(-1),
        onNextChange: () => _navigateChange(1),
        onAcceptAll: () => _runReview('acceptAll'),
        onRejectAll: () => _runReview('rejectAll'),
        trackChanges: _review.tracking,
        showChanges: _review.showChanges,
        onToggleTrackChanges: () =>
            _runReview('tracking', {'enabled': !_review.tracking}),
        onToggleShowChanges: () =>
            _runReview('showChanges', {'enabled': !_review.showChanges}),
        onAccept: () => _decideReview(true),
        onReject: () => _decideReview(false),
        onComment: _handleAddComment,
        onPrevious: () => _navigateComment(-1),
        onNext: () => _navigateComment(1),
        onAuthor: _handleAuthorInfo,
      ),
      _ => const SizedBox.shrink(),
    };
  }

  Future<void> _showFontFamilySheet() async {
    await _offlineWord?.preserveSelection();
    if (!mounted) return;
    try {
      final font = await showWordFontMenu(
        context,
        anchorKey: _wordFontFamilyKey,
        selectedFont:
            _offlineWord?.fontFamily ??
            _wordDocument?.fontFamily ??
            _selectedFont,
      );
      if (!mounted || font == null) return;
      setState(() => _selectedFont = font);
      if (_offlineWord != null) {
        _offlineWord!.setFontFamily(font);
      } else if (_wordDocument != null) {
        _editWord(() => _wordDocument!.setFontFamily(font));
      }
    } finally {
      _offlineWord?.clearPreservedSelection();
    }
  }

  Future<void> _showWordColorPalette(WidgetBuilder builder) {
    final box =
        _wordToolbarKey.currentContext!.findRenderObject()! as RenderBox;
    final top = box.localToGlobal(Offset(0, box.size.height)).dy + 4;
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black26,
      transitionDuration: AppMotion.resolve(context, AppMotion.enter),
      pageBuilder: (context, animation, secondaryAnimation) {
        final media = MediaQuery.of(context);
        final availableHeight =
            (media.size.height -
                    media.viewInsets.bottom -
                    media.padding.bottom -
                    top -
                    12)
                .clamp(0.0, media.size.height);
        return wordPopupContent(
          context,
          (context) => Stack(
            children: [
              Positioned(
                top: top,
                left: 12,
                right: 12,
                child: Align(
                  alignment: Alignment.topLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 420,
                      maxHeight: availableHeight,
                    ),
                    child: Material(
                      key: const ValueKey('word-color-palette'),
                      elevation: 8,
                      color: Theme.of(context).colorScheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      clipBehavior: Clip.antiAlias,
                      child: SingleChildScrollView(child: builder(context)),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showFontColorSheet() async {
    await _offlineWord?.preserveSelection();
    if (!mounted) return;
    final currentColor = _offlineWord != null
        ? _parseHexColor(_offlineWord!.fontColor, Colors.black)
        : _parseHexColor(_wordDocument?.fontColor ?? '000000', Colors.black);
    final strings = WordLocalizations.of(context);
    final palette = [
      (strings.wordUi('black'), Colors.black, '#000000'),
      (strings.wordUi('darkGray'), Color(0xFF424242), '#424242'),
      (strings.wordUi('red'), Color(0xFFE53935), '#E53935'),
      (strings.wordUi('blue'), Color(0xFF1E88E5), '#1E88E5'),
      (strings.wordUi('green'), Color(0xFF43A047), '#43A047'),
      (strings.wordUi('orange'), Color(0xFFFB8C00), '#FB8C00'),
      (strings.wordUi('purple'), Color(0xFF8E24AA), '#8E24AA'),
    ];
    await _showWordColorPalette(
      (context) => SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.wordUi('fontColor'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final (label, color, hex) in palette)
                    InkWell(
                      key: ValueKey('word-color-$label'),
                      onTap: () {
                        Navigator.pop(context);
                        setState(() => _fontColor = color);
                        if (_offlineWord != null) {
                          _offlineWord!.setFontColor(hex);
                        } else if (_wordDocument != null) {
                          _editWord(() => _wordDocument!.setFontColor(hex));
                        }
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: currentColor == color
                                ? Colors.blue.shade900
                                : Colors.black12,
                            width: currentColor == color ? 3 : 1,
                          ),
                        ),
                        child: currentColor == color
                            ? const Icon(
                                Icons.check,
                                size: 20,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    _offlineWord?.clearPreservedSelection();
  }

  Future<void> _showHighlightColorSheet() async {
    await _offlineWord?.preserveSelection();
    if (!mounted) return;
    final currentColor = _offlineWord != null
        ? _parseHighlightColor(_offlineWord!.highlightColor, Colors.transparent)
        : wordHighlightColor(_wordDocument?.highlightColor) ??
              Colors.transparent;
    final strings = WordLocalizations.of(context);
    final palette = [
      (strings.wordUi('noColor'), Colors.transparent, '', 'none'),
      (strings.wordUi('yellow'), Color(0xFFFFFF00), '#FFFF00', 'yellow'),
      (strings.wordUi('brightGreen'), Color(0xFF00FF00), '#00FF00', 'green'),
      (strings.wordUi('cyan'), Color(0xFF00FFFF), '#00FFFF', 'cyan'),
      (strings.wordUi('pink'), Color(0xFFFF00FF), '#FF00FF', 'magenta'),
      (
        strings.wordUi('darkYellow'),
        Color(0xFF808000),
        '#808000',
        'darkYellow',
      ),
    ];
    await _showWordColorPalette(
      (context) => SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                strings.wordUi('highlightColor'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final (label, color, hex, val) in palette)
                    InkWell(
                      key: ValueKey('word-color-$label'),
                      onTap: () {
                        Navigator.pop(context);
                        setState(() => _highlightColor = color);
                        if (_offlineWord != null) {
                          _offlineWord!.setHighlightColor(hex);
                        } else if (_wordDocument != null) {
                          _editWord(
                            () => _wordDocument!.setHighlightColor(val),
                          );
                        }
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: color == Colors.transparent
                              ? Colors.grey.shade100
                              : color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: currentColor == color
                                ? Colors.blue.shade900
                                : Colors.black12,
                            width: currentColor == color ? 3 : 1,
                          ),
                        ),
                        child: color == Colors.transparent
                            ? (currentColor == color
                                  ? const Icon(
                                      Icons.check,
                                      size: 20,
                                      color: Colors.black87,
                                    )
                                  : const Icon(
                                      Icons.format_color_reset_outlined,
                                      size: 18,
                                      color: Colors.black54,
                                    ))
                            : (currentColor == color
                                  ? const Icon(
                                      Icons.check,
                                      size: 20,
                                      color: Colors.black87,
                                    )
                                  : null),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    _offlineWord?.clearPreservedSelection();
  }

  void _showDrawColorSheet() {
    const palette = [
      Color(0xFFEF4444),
      Color(0xFF2563EB),
      Color(0xFF16A34A),
      Color(0xFF000000),
      Color(0xFFF97316),
      Color(0xFF8B5CF6),
    ];
    _showWordColorPalette(
      (context) => SafeArea(
        top: false,
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                WordLocalizations.of(context).wordUi('drawColor'),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final color in palette)
                    InkWell(
                      onTap: () {
                        Navigator.pop(context);
                        setState(() => _drawColor = color);
                      },
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _drawColor == color
                                ? Colors.blue.shade900
                                : Colors.black12,
                            width: _drawColor == color ? 3 : 1,
                          ),
                        ),
                        child: _drawColor == color
                            ? const Icon(
                                Icons.check,
                                size: 20,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showStrokeThicknessSheet() {
    const sizes = [2.0, 3.5, 5.0, 7.0, 10.0];
    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (context) => wordPopupContent(
        context,
        (context) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Độ dày nét vẽ',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                for (final s in sizes)
                  ListTile(
                    title: Row(
                      children: [
                        Container(
                          width: 120,
                          height: s,
                          decoration: BoxDecoration(
                            color: _drawColor,
                            borderRadius: BorderRadius.circular(s / 2),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Text('${s.toStringAsFixed(1)} pt'),
                      ],
                    ),
                    trailing: _strokeWidth == s
                        ? const Icon(Icons.check, color: Color(0xFF1B5EBE))
                        : null,
                    onTap: () {
                      Navigator.pop(context);
                      setState(() => _strokeWidth = s);
                    },
                  ),
              ],
            ),
          ),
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
      case 'view':
      case 'page':
        await _goToWordPage();
      case 'print':
        await _printDocument();
      case 'share':
        await _outputWord(WordOutputAction.share);
      case 'download':
        await _outputWord(WordOutputAction.download);
      case 'info':
        _showDocumentDetails();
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
    final current = info.currentPage.clamp(1, total);

    final targetPage = await showDialog<int>(
      context: context,
      builder: (dialogContext) => wordPopupContent(
        dialogContext,
        (_) => _WordGoToPageDialog(
          currentPage: current,
          totalPages: total,
          strings: strings,
        ),
      ),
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

  Future<void> _showEditorMenu() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            _menuItem('Save', Icons.save_outlined, 'save'),
            _menuItem('Save as', Icons.save_alt_outlined, 'saveAs'),
            _menuItem(
              'Convert to PDF',
              Icons.picture_as_pdf_outlined,
              'convert',
            ),
            _menuItem('Go to page', Icons.find_in_page_outlined, 'page'),
            _menuItem('Print', Icons.print_outlined, 'print'),
            _menuItem('Share', Icons.ios_share_outlined, 'share'),
            _menuItem('File info', Icons.info_outline, 'info'),
            _menuItem(
              'Delete',
              Icons.delete_outline,
              'delete',
              destructive: true,
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'save':
        await _saveDocument();
      case 'saveAs':
        await _saveAs();
      case 'convert':
        await _convertToPdf();
      case 'page':
        if (widget.item.type == DocumentFileType.docx) {
          await _goToWordPage();
        } else {
          _showCapability(
            'Page navigation is provided by the document viewer.',
          );
        }
      case 'print':
        await _printDocument();
      case 'share':
        await _sharePdf();
      case 'info':
        _showDocumentDetails();
      case 'delete':
        await _deleteDocument();
    }
  }

  ListTile _menuItem(
    String label,
    IconData icon,
    String value, {
    bool destructive = false,
  }) {
    return ListTile(
      leading: Icon(icon, color: destructive ? Colors.red : null),
      title: Text(
        label,
        style: destructive ? const TextStyle(color: Colors.red) : null,
      ),
      onTap: () => Navigator.pop(context, value),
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
      final name = await TextInputDialog.show(
        context,
        title: strings.editorSaveAs,
        initialText: strings.editorCopyName(widget.item.name),
        confirmLabel: strings.save,
        cancelLabel: strings.cancel,
      );
      if (!mounted || name == null || name.trim().isEmpty) return;
      final FileItem item;
      if (_wordSaver != null) {
        item = await _wordSaver!.exclusive(
          (snapshot) => widget.wordFileStore.saveAs(
            service,
            bytes: snapshot.bytes,
            name: name,
          ),
        );
      } else {
        item = await service.importBytes(
          bytes: await File(path).readAsBytes(),
          name: name,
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
      if (mounted) _showCapability(strings.editorSaveFailed);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _printDocument() async {
    final path = _path;
    if (path == null) {
      _showCapability('Document path is unavailable.');
      return;
    }
    if (widget.item.type == DocumentFileType.docx) {
      await _convertWordToPdf(print: true);
      return;
    }
    if (widget.item.type != DocumentFileType.pdf) {
      _showCapability(
        'Printing is currently available for PDF and Word documents.',
      );
      return;
    }
    await Printing.layoutPdf(onLayout: (_) async => File(path).readAsBytes());
  }

  Future<void> _convertToPdf() async {
    if (widget.item.type == DocumentFileType.docx) {
      await _convertWordToPdf();
      return;
    }
    if (widget.item.type == DocumentFileType.pdf) {
      _showCapability('This document is already a PDF.');
      return;
    }
    if (widget.item.type != DocumentFileType.docx &&
        widget.item.type != DocumentFileType.xlsx &&
        widget.item.type != DocumentFileType.pptx) {
      _showCapability('This file type cannot be converted offline.');
      return;
    }
    final service = LocalDocumentLibrary.instance.fileService;
    if (service == null) {
      _showCapability('Local storage is unavailable.');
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
    } catch (error) {
      if (mounted) _showCapability('Could not convert this file: $error');
    }
  }

  Future<void> _deleteDocument() async {
    final confirmed = await showDialog<bool>(
      context: context,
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

  void _showCapability(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleContextAction(String action) async {
    if (widget.item.type == DocumentFileType.pdf) {
      _handlePdfContextAction(action);
      return;
    }
    final document = _wordDocument;
    if (document != null && _mode == 'Edit') {
      switch (action) {
        case 'Bold':
          _editWord(document.toggleBold);
          return;
        case 'Italic':
          _editWord(document.toggleItalic);
          return;
        case 'Underline':
          _editWord(document.toggleUnderline);
          return;
      }
    }
    final spreadsheet = _spreadsheetDocument;
    if (spreadsheet != null && _mode == 'Formula') {
      final formula = switch (action) {
        'SUM' => '=SUM(A1:B1)',
        'AVERAGE' => '=AVERAGE(A1:B1)',
        'COUNT' => '=COUNT(A1:B1)',
        'IF' => '=IF(A1>0,1,0)',
        _ => null,
      };
      if (formula != null) {
        spreadsheet.setFormula('A1', formula);
        _refreshViewer();
        return;
      }
    }
    final presentation = _presentationDocument;
    if (presentation != null && _mode == 'Insert' && action == 'Text') {
      final parts = presentation.slidePartNames;
      if (parts.isEmpty) {
        _showCapability('This presentation has no editable slides.');
        return;
      }
      final value = await TextInputDialog.show(
        context,
        title: 'Insert text box',
        hintText: 'Enter text',
        maxLines: 4,
        confirmLabel: 'Insert',
      );
      if (!mounted || value == null || value.trim().isEmpty) return;
      presentation.appendSlideText(parts.first, value.trim());
      _refreshViewer();
      return;
    }
    if (document != null && _mode == 'Insert' && action == 'Text') {
      final value = await TextInputDialog.show(
        context,
        title: 'Insert text',
        hintText: 'Enter text',
        maxLines: 4,
        confirmLabel: 'Insert',
      );
      if (!mounted || value == null || value.trim().isEmpty) return;
      _editWord(() => document.appendPlainText(value.trim()));
      return;
    }
    _showCapability('$action is not available for this document yet.');
  }

  void _handleTopAction(String action) {
    if (action == 'Export is available from More.') {
      _saveDocument();
      return;
    }
    _showCapability(action);
  }

  Future<void> _handlePdfContextAction(String action) async {
    final pdf = _pdfEditor;
    if (pdf == null) {
      _handlePdfAction(action);
      return;
    }

    switch (action) {
      case 'Highlight':
        pdf.setMarkupType(PdfMarkupType.highlight);
        final applied = await pdf.applyMarkupToSelection(
          type: PdfMarkupType.highlight,
        );
        if (!applied && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Hãy bôi đen (chọn) đoạn chữ trên PDF cần highlight trước.',
              ),
              duration: Duration(seconds: 2),
            ),
          );
        } else if (applied && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Đã highlight đoạn chữ đã chọn.'),
              duration: Duration(seconds: 1),
            ),
          );
        }
        return;

      case 'Underline':
        pdf.setMarkupType(PdfMarkupType.underline);
        final applied = await pdf.applyMarkupToSelection(
          type: PdfMarkupType.underline,
        );
        if (!applied && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Hãy bôi đen đoạn chữ trên PDF cần gạch chân trước.',
              ),
              duration: Duration(seconds: 2),
            ),
          );
        }
        return;

      case 'Strikeout':
        pdf.setMarkupType(PdfMarkupType.strikeThrough);
        final applied = await pdf.applyMarkupToSelection(
          type: PdfMarkupType.strikeThrough,
        );
        if (!applied && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Hãy bôi đen đoạn chữ trên PDF trước.'),
              duration: Duration(seconds: 2),
            ),
          );
        }
        return;

      case 'Delete':
      case 'Clear':
        if (pdf.hasSelection) {
          final previous = List<PdfMarkup>.from(pdf.markups);
          final removed = await pdf.removeMarkupsInSelection();
          if (removed && mounted) {
            ScaffoldMessenger.of(context).clearSnackBars();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('Đã xoá đánh dấu trên đoạn chữ đã chọn.'),
                action: SnackBarAction(
                  label: 'Hoàn tác',
                  onPressed: () => pdf.restoreMarkups(previous),
                ),
                duration: const Duration(seconds: 4),
              ),
            );
            return;
          }
        }

        if (pdf.markups.isNotEmpty) {
          final previous = List<PdfMarkup>.from(pdf.markups);
          final count = pdf.markups.length;
          pdf.clearAllMarkups();
          if (mounted) {
            ScaffoldMessenger.of(context).clearSnackBars();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  count == 1
                      ? 'Đã xoá đánh dấu.'
                      : 'Đã xoá tất cả $count đánh dấu trên tài liệu.',
                ),
                action: SnackBarAction(
                  label: 'Hoàn tác',
                  onPressed: () => pdf.restoreMarkups(previous),
                ),
                duration: const Duration(seconds: 4),
              ),
            );
          }
        } else {
          _handlePdfAction('Delete');
        }
        return;

      default:
        _handlePdfAction(action);
    }
  }

  Future<void> _handlePdfAction(String action) async {
    if (action == 'Delete') {
      setState(() => _pdfDraft = null);
      final path = _path;
      if (path != null) {
        final file = File('$path.document-app-draft.txt');
        if (await file.exists()) await file.delete();
      }
      return;
    }
    final value = await TextInputDialog.show(
      context,
      title: '$action draft',
      initialText: _pdfDraft == null
          ? ''
          : _pdfDraft!.split(': ').skip(1).join(': '),
      hintText: action == 'New signature'
          ? 'Type your signature'
          : 'Enter draft content',
      maxLines: 4,
      confirmLabel: 'Save draft',
    );
    if (!mounted || value == null || value.isEmpty) return;
    final draft = '$action: $value';
    setState(() => _pdfDraft = draft);
    final path = _path;
    if (path != null) {
      await File(
        '$path.document-app-draft.txt',
      ).writeAsString(draft, flush: true);
    }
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

  void _showDocumentDetails() {
    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.item.name,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text('${widget.item.sizeBytes} bytes'),
              Text(widget.item.type.name.toUpperCase()),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      ),
    );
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
                  icon: const Icon(Icons.arrow_back),
                ),
                actions: [
                  if (widget.item.type == DocumentFileType.pdf)
                    IconButton(
                      tooltip: 'Share',
                      onPressed: _sharePdf,
                      icon: const Icon(Icons.ios_share_outlined),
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
                        : const Icon(Icons.save_outlined),
                  ),
                  IconButton(
                    tooltip: 'More',
                    onPressed: _showEditorMenu,
                    icon: const Icon(Icons.more_horiz),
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
                              leading: const Icon(Icons.edit_note_outlined),
                              title: const Text('Local PDF draft'),
                              subtitle: Text(_pdfDraft!),
                              trailing: IconButton(
                                tooltip: 'Delete draft',
                                onPressed: () => _handlePdfAction('Delete'),
                                icon: const Icon(Icons.delete_outline),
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

class _EditorToolbar extends StatelessWidget {
  const _EditorToolbar({
    required this.accent,
    required this.canSave,
    required this.canUndo,
    required this.canRedo,
    required this.onUndo,
    required this.onRedo,
    required this.mode,
    required this.modes,
    required this.onModeChanged,
    required this.onAction,
  });

  final Color accent;
  final bool canSave;
  final bool canUndo;
  final bool canRedo;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final String mode;
  final List<String> modes;
  final ValueChanged<String?> onModeChanged;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final selectedMode = modes.contains(mode)
        ? mode
        : (modes.isEmpty ? null : modes.first);
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      color: Theme.of(context).colorScheme.surface,
      child: Row(
        children: [
          IconButton(
            tooltip: 'Undo',
            onPressed: canUndo ? onUndo : null,
            icon: const Icon(Icons.undo_outlined),
          ),
          IconButton(
            tooltip: 'Redo',
            onPressed: canRedo ? onRedo : null,
            icon: const Icon(Icons.redo_outlined),
          ),
          const Spacer(),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: selectedMode,
              borderRadius: AppRadius.button,
              items: [
                for (final item in modes)
                  DropdownMenuItem(value: item, child: Text(item)),
              ],
              onChanged: onModeChanged,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          IconButton(
            tooltip: canSave ? 'Export' : 'Preview',
            onPressed: () => onAction(
              canSave ? 'Export is available from More.' : 'Preview only',
            ),
            icon: Icon(
              canSave ? Icons.ios_share_outlined : Icons.visibility_outlined,
            ),
          ),
        ],
      ),
    );
  }
}

class _ContextToolbar extends StatelessWidget {
  const _ContextToolbar({
    required this.mode,
    required this.accent,
    required this.onAction,
    this.pdfEditor,
  });

  final String mode;
  final Color accent;
  final ValueChanged<String> onAction;
  final PdfEditorController? pdfEditor;

  Widget _buildAnnotateButton({
    required BuildContext context,
    required String label,
    required IconData icon,
    required bool isSelected,
    required Color activeColor,
    required VoidCallback onPressed,
  }) {
    final theme = Theme.of(context);
    final isYellow = activeColor == const Color(0xFFFFEB3B);
    final effectiveIconColor = isSelected
        ? (isYellow ? Colors.amber.shade900 : activeColor)
        : theme.colorScheme.onSurfaceVariant;
    final effectiveBgColor = isSelected
        ? (label == 'Highlight'
              ? activeColor.withValues(alpha: 0.28)
              : theme.colorScheme.secondaryContainer)
        : null;

    return FilledButton.tonalIcon(
      style: FilledButton.styleFrom(
        backgroundColor: effectiveBgColor,
        foregroundColor: isSelected
            ? (label == 'Highlight' && isYellow ? Colors.amber.shade900 : null)
            : null,
        side: isSelected
            ? BorderSide(
                color: effectiveIconColor.withValues(alpha: 0.6),
                width: 1.5,
              )
            : null,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        minimumSize: const Size(0, 36),
        visualDensity: VisualDensity.compact,
      ),
      onPressed: onPressed,
      icon: Icon(icon, color: effectiveIconColor, size: 18),
      label: Text(
        label,
        style: TextStyle(
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAnnotate = mode == 'Annotate' && pdfEditor != null;

    if (isAnnotate) {
      final selectedType = pdfEditor!.selectedType;
      final selectedColor = pdfEditor!.selectedColor;
      final theme = Theme.of(context);

      return Material(
        color: theme.colorScheme.surface,
        elevation: 1,
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: theme.dividerColor.withValues(alpha: 0.15),
              ),
            ),
          ),
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 6,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Hàng 1: Các chức năng highlight, underline, strikeout
              SizedBox(
                height: 38,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildAnnotateButton(
                        context: context,
                        label: 'Highlight',
                        icon: Icons.highlight,
                        isSelected: selectedType == PdfMarkupType.highlight,
                        activeColor: selectedColor,
                        onPressed: () {
                          pdfEditor!.setMarkupType(PdfMarkupType.highlight);
                          onAction('Highlight');
                        },
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _buildAnnotateButton(
                        context: context,
                        label: 'Underline',
                        icon: Icons.format_underlined,
                        isSelected: selectedType == PdfMarkupType.underline,
                        activeColor: accent,
                        onPressed: () {
                          pdfEditor!.setMarkupType(PdfMarkupType.underline);
                          onAction('Underline');
                        },
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      _buildAnnotateButton(
                        context: context,
                        label: 'Strikeout',
                        icon: Icons.format_strikethrough,
                        isSelected: selectedType == PdfMarkupType.strikeThrough,
                        activeColor: accent,
                        onPressed: () {
                          pdfEditor!.setMarkupType(PdfMarkupType.strikeThrough);
                          onAction('Strikeout');
                        },
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              // Hàng 2: Chọn màu sắc và nút xóa
              SizedBox(
                height: 38,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Icon(
                        Icons.palette_outlined,
                        size: 16,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Màu:',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 8),
                      for (final option in PdfHighlightPalette.options) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 3),
                          child: Tooltip(
                            message: 'Màu ${option.name}',
                            child: InkWell(
                              onTap: () {
                                pdfEditor!.setColor(option.color);
                                if (pdfEditor!.hasSelection) {
                                  pdfEditor!.applyMarkupToSelection(
                                    type: pdfEditor!.selectedType,
                                    color: option.color,
                                  );
                                }
                              },
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: option.color,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: selectedColor == option.color
                                        ? theme.colorScheme.onSurface
                                        : Colors.black26,
                                    width: selectedColor == option.color
                                        ? 2.5
                                        : 1,
                                  ),
                                  boxShadow: selectedColor == option.color
                                      ? [
                                          BoxShadow(
                                            color: option.color.withValues(
                                              alpha: 0.6,
                                            ),
                                            blurRadius: 4,
                                            spreadRadius: 1,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: selectedColor == option.color
                                    ? const Icon(
                                        Icons.check,
                                        size: 16,
                                        color: Colors.black87,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(width: 10),
                      Container(
                        width: 1,
                        height: 20,
                        color: theme.dividerColor.withValues(alpha: 0.3),
                      ),
                      const SizedBox(width: 10),
                      Tooltip(
                        message: pdfEditor!.hasSelection
                            ? 'Xóa đánh dấu đoạn đã chọn'
                            : (pdfEditor!.markups.isNotEmpty
                                  ? 'Xóa tất cả (${pdfEditor!.markups.length}) đánh dấu'
                                  : 'Xóa tất cả đánh dấu'),
                        child: FilledButton.tonalIcon(
                          style: FilledButton.styleFrom(
                            foregroundColor: theme.colorScheme.error,
                            backgroundColor: theme.colorScheme.errorContainer
                                .withValues(alpha: 0.45),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 32),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => onAction('Delete'),
                          icon: Icon(
                            pdfEditor!.hasSelection
                                ? Icons.backspace_outlined
                                : Icons.delete_sweep_outlined,
                            size: 16,
                          ),
                          label: Text(
                            pdfEditor!.hasSelection
                                ? 'Xóa đoạn chọn'
                                : 'Xóa tất cả',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final actions = switch (mode) {
      'Insert' => ['Text', 'Image', 'Link', 'Table'],
      'Draw' => ['Pen', 'Color', 'Thickness', 'Erase'],
      'Annotate' => ['Highlight', 'Underline', 'Strikeout', 'Delete'],
      'Sign' => ['New signature', 'History'],
      'Formula' => ['SUM', 'AVERAGE', 'COUNT', 'IF'],
      'Format' => ['Width', 'Height', 'Merge', 'Number'],
      'Review' => ['Comment', 'Previous', 'Next', 'Accept', 'Reject'],
      _ => ['Cut', 'Copy', 'Bold', 'Italic', 'Underline'],
    };

    IconData iconFor(String action) => switch (action) {
      'Highlight' => Icons.highlight,
      'Underline' => Icons.format_underlined,
      'Strikeout' => Icons.format_strikethrough,
      'Delete' => Icons.backspace_outlined,
      'Text' => Icons.text_fields,
      'Image' => Icons.image_outlined,
      'Pen' => Icons.edit_outlined,
      'Bold' => Icons.format_bold,
      'Italic' => Icons.format_italic,
      'Comment' => Icons.comment_outlined,
      _ => Icons.tune_outlined,
    };

    return SizedBox(
      height: 66,
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        child: ListView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: 10,
          ),
          scrollDirection: Axis.horizontal,
          children: [
            for (final action in actions) ...[
              Padding(
                padding: const EdgeInsets.only(right: AppSpacing.xs),
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: () => onAction(action),
                  icon: Icon(iconFor(action), color: accent, size: 18),
                  label: Text(action),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WordGoToPageDialog extends StatefulWidget {
  const _WordGoToPageDialog({
    required this.currentPage,
    required this.totalPages,
    required this.strings,
  });

  final int currentPage;
  final int totalPages;
  final WordLocalizations strings;

  @override
  State<_WordGoToPageDialog> createState() => _WordGoToPageDialogState();
}

class _WordGoToPageDialogState extends State<_WordGoToPageDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final initial = '${widget.currentPage}';
    _controller = TextEditingController(text: initial)
      ..selection = TextSelection(baseOffset: 0, extentOffset: initial.length);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final parsed = int.tryParse(_controller.text.trim());
    if (parsed == null || parsed < 1 || parsed > widget.totalPages) {
      setState(() {
        _errorText = widget.strings.wordGoToPageInvalid(widget.totalPages);
      });
      return;
    }
    FocusScope.of(context).unfocus();
    Navigator.of(context).pop(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(strings.wordGoToPageTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.wordGoToPageSubtitle(widget.currentPage, widget.totalPages),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('word-go-to-page-input'),
            controller: _controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.go,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: InputDecoration(
              labelText: strings.wordGoToPageHint(widget.totalPages),
              errorText: _errorText,
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (_) {
              if (_errorText != null) {
                setState(() => _errorText = null);
              }
            },
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            FocusScope.of(context).unfocus();
            Navigator.of(context).pop();
          },
          child: Text(strings.cancel),
        ),
        FilledButton(
          key: const ValueKey('word-go-to-page-confirm'),
          onPressed: _submit,
          child: Text(strings.wordGoToPageAction),
        ),
      ],
    );
  }
}
