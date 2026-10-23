import 'dart:io';
import 'dart:async';
import '../editing/editor_action.dart';
import '../editing/editor_command_dispatcher.dart';
import '../editing/editor_shell.dart';
import '../l10n/app_localizations.dart';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';
import 'package:flutter/services.dart';
import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:pdf_document/pdf_document.dart';
import 'package:pdf_cos/pdf_cos.dart' show CosPasswordException;

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';

import '../services/local_document_library.dart';
import '../services/document_handoff.dart';
import '../services/document_printing.dart';
import '../services/office_pdf_exporter.dart';
import '../services/word_print_service.dart';
import 'spreadsheet_formula_dialog.dart';
import 'spreadsheet_pdf_options.dart';
import '../services/offline_document_tool_service.dart';
import '../services/signature_repository.dart';
import '../widgets/ink_capture_dialog.dart';
import '../widgets/signature_capture_dialog.dart';
import '../widgets/document_color_picker.dart';
import '../widgets/presentation_shape_picker.dart';
import 'pptx_editor_assets.dart';
import 'pptx_ribbon.dart';
import 'excel_editor_assets.dart';
import 'office_editor_ui.dart';
import 'word_document_dialogs.dart';
import 'word_print_sheet.dart';
import 'pdf_editor_assets.dart';
import '../l10n/word_localizations.dart';

part 'document_editor_loading.dart';
part 'document_editor_menu.dart';
part 'document_editor_presentation.dart';
part 'document_editor_spreadsheet.dart';
part 'document_editor_pdf.dart';

part 'document_editor_widgets.dart';

const _spreadsheetFormulaGroups = <String, List<String>>{
  'Information': ['COUNT', 'COUNTA', 'ISBLANK'],
  'Logical': ['IF', 'AND', 'OR'],
  'Lookup': ['VLOOKUP', 'HLOOKUP', 'XLOOKUP', 'INDEX', 'MATCH'],
  'Math': ['SUM', 'ROUND', 'MIN', 'MAX', 'ABS', 'MOD', 'POWER'],
  'Criteria': ['SUMIF', 'SUMIFS', 'COUNTIF', 'COUNTIFS', 'IFERROR'],
  'Text': ['LEFT', 'RIGHT', 'MID', 'LEN', 'TRIM'],
  'Statistics': ['AVERAGE', 'COUNT', 'MIN', 'MAX'],
  'Date/Time': ['TODAY', 'NOW', 'DATE'],
};

class NonWordDocumentEditorPage extends StatefulWidget {
  const NonWordDocumentEditorPage({
    required this.item,
    this.initialMode,
    this.initialPdfPassword,
    super.key,
  });

  final FileItem item;
  final String? initialMode;
  final String? initialPdfPassword;

  @override
  State<NonWordDocumentEditorPage> createState() =>
      _NonWordDocumentEditorPageState();
}

class _NonWordDocumentEditorPageState extends State<NonWordDocumentEditorPage> {
  void _updateState(VoidCallback update) => setState(update);

  Widget? _viewer;
  Future<void> Function()? _save;
  String? _error;
  bool _loading = true;
  bool _saving = false;
  bool _dispatching = false;
  bool get _isOffice =>
      widget.item.type == DocumentFileType.xlsx ||
      widget.item.type == DocumentFileType.pptx;
  String get _officeAssetRoot => widget.item.type == DocumentFileType.pptx
      ? 'assets/icons/pptx_editor'
      : 'assets/icons/excel_editor';
  bool _officePreviewMode = false;
  bool _officeFullScreen = false;
  bool _transientActionApplied = false;
  String _mode = 'Edit';
  PdfSource? _pdfSource;
  final CommandHistory _history = CommandHistory();
  VoidCallback? _undo;
  VoidCallback? _redo;
  DocxDocument? _wordDocument;
  SpreadsheetDocument? _spreadsheetDocument;
  SpreadsheetEditingSession? _spreadsheetSession;
  PresentationDocument? _presentationDocument;
  Widget Function()? _rebuildViewer;
  String _selectedSpreadsheetCell = 'A1';
  List<SpreadsheetCellStyle> _selectedSheetStyles = const [];
  Object? _sheetStyleCacheKey;
  String? _selectedPresentationSlide;
  final LocalSignatureRepository _signatureRepository =
      LocalSignatureRepository();
  List<SavedSignature> _savedPdfSignatures = const [];

  bool get _canUndo =>
      (_spreadsheetSession?.hasDraftChanges ?? false) ||
      _history.canUndo ||
      (_pdfSource?.adapter.canUndo ?? false);

  bool get _canRedo =>
      !(_spreadsheetSession?.hasDraftChanges ?? false) &&
      (_history.canRedo || (_pdfSource?.adapter.canRedo ?? false));

  bool _allowLeave = false;
  bool _leaving = false;
  bool _recovered = false;
  Timer? _draftTimer;
  Future<void> _draftWrite = Future.value();
  bool _draftBusy = false;
  bool _draftFailed = false;
  bool _cleaningDraft = false;

  Future<void> _persistDraft() async {
    if (!_dirty ||
        _saving ||
        _draftBusy ||
        _cleaningDraft ||
        _allowLeave ||
        _path == null) {
      return;
    }
    _draftBusy = true;
    try {
      // Track the complete async operation so Save/Discard can wait for it
      // before deleting recovery data, including the background encoding step.
      _draftWrite = () async {
        final bytes =
            (await _spreadsheetSession?.recoveryBytes()) ??
            _presentationDocument?.snapshot().packageBytes ??
            _pdfSource?.bytes;
        if (bytes == null) return;
        await const AtomicFileWriter().write(File('${_path!}.recovery'), bytes);
      }();
      await _draftWrite;
      _draftFailed = false;
    } catch (_) {
      if (mounted && !_draftFailed) {
        _showCapability(AppLocalizations.of(context).actionFailed);
      }
      _draftFailed = true;
    } finally {
      _draftBusy = false;
    }
  }

  Future<void> _clearDraft() async {
    _cleaningDraft = true;
    try {
      try {
        await _draftWrite;
      } catch (_) {
        /* Keep the original save independent. */
      }
      final draft = File('${_path!}.recovery');
      if (await draft.exists()) await draft.delete();
      final backup = File('${draft.path}.bak');
      if (await backup.exists()) await backup.delete();
    } finally {
      _cleaningDraft = false;
    }
  }

  bool get _dirty =>
      _recovered ||
      _history.isModified ||
      (_spreadsheetSession?.hasDraftChanges ?? false) ||
      (_pdfSource?.adapter.isModified ?? false);
  EditorKind get _kind => switch (widget.item.type) {
    DocumentFileType.xlsx => EditorKind.sheet,
    DocumentFileType.pptx => EditorKind.slide,
    _ => EditorKind.pdf,
  };
  EditorMode get _typedMode => EditorMode.values.firstWhere(
    (m) => m.command == _mode,
    orElse: () => EditorMode.edit,
  );
  bool _needsPdfPlacement(EditorAction action) => {
    EditorAction.text,
    EditorAction.image,
    EditorAction.link,
    EditorAction.stamp,
    EditorAction.attachment,
    EditorAction.note,
    EditorAction.pen,
    EditorAction.highlight,
    EditorAction.underline,
    EditorAction.strikeout,
    EditorAction.redact,
    EditorAction.newSignature,
    EditorAction.history,
  }.contains(action);

  bool _rangesOverlap(String first, String second) {
    (int, int) cell(String address) {
      final letters = RegExp(r'^[A-Z]+').stringMatch(address) ?? 'A';
      var column = 0;
      for (final code in letters.codeUnits) {
        column = column * 26 + code - 64;
      }
      return (column, int.parse(address.substring(letters.length)));
    }

    final a = first.split(':');
    final b = second.split(':');
    final a1 = cell(a.first);
    final a2 = cell(a.last);
    final b1 = cell(b.first);
    final b2 = cell(b.last);
    return a1.$1 <= b2.$1 && a2.$1 >= b1.$1 && a1.$2 <= b2.$2 && a2.$2 >= b1.$2;
  }

  Set<Object?> _sheetValues(EditorAction action) => _selectedSheetStyles
      .map((style) => _sheetStyleValue(style, action))
      .toSet();
  bool _actionSelected(EditorAction action) {
    final presentation = _presentationDocument;
    final part = _selectedPresentationSlide;
    if (presentation != null &&
        part != null &&
        presentation.slidePartNames.contains(part)) {
      if (!presentation
          .visualObjects(part)
          .any((o) => o.id == presentation.selectedObjectId)) {
        return false;
      }
      final style = presentation.textStyleFor(part);
      return switch (action) {
        EditorAction.bold => style.bold,
        EditorAction.italic => style.italic,
        EditorAction.underline => style.underline,
        EditorAction.strike => style.strikeThrough,
        EditorAction.border =>
          presentation
              .visualObjects(part)
              .any(
                (o) =>
                    o.id == presentation.selectedObjectId && o.border != null,
              ),
        _ => false,
      };
    }
    final values = _sheetValues(action);
    return values.length == 1 && values.single == true;
  }

  bool _actionMixed(EditorAction action) => _sheetValues(action).length > 1;
  String? _actionValue(EditorAction action) {
    if (_pdfSource != null) {
      if (action == EditorAction.color) {
        return editorColorHex(_pdfSource!.adapter.color);
      }
      if (action == EditorAction.thickness) {
        return _pdfSource!.adapter.strokeWidth.toString();
      }
    }
    final values = _sheetValues(action);
    if (values.length != 1 || values.single == null || values.single is bool) {
      return null;
    }
    return values.single.toString();
  }

  bool _supports(EditorAction action) {
    if (_loading || _saving || _dispatching || _save == null) return false;
    if (!editorActions(_kind, _typedMode).contains(action)) return false;
    if (_kind == EditorKind.sheet) {
      final sheet = _spreadsheetDocument;
      if (sheet == null) return false;
      if ({
        EditorAction.merge,
        EditorAction.fillDown,
        EditorAction.fillRight,
        EditorAction.sortAscending,
        EditorAction.sortDescending,
      }.contains(action)) {
        return _selectedSpreadsheetCell.contains(':');
      }
      if (action == EditorAction.unmerge) {
        return sheet.mergedRanges.any(
          (range) => _rangesOverlap(range, _selectedSpreadsheetCell),
        );
      }
      return true;
    }
    if (_kind == EditorKind.slide) {
      final presentation = _presentationDocument;
      if (presentation == null || presentation.slidePartNames.isEmpty) {
        return false;
      }
      if (_typedMode == EditorMode.edit || action == EditorAction.border) {
        final part =
            _selectedPresentationSlide ?? presentation.slidePartNames.first;
        final object = presentation
            .visualObjects(part)
            .where((item) => item.id == presentation.selectedObjectId)
            .firstOrNull;
        return object != null && object.image == null && object.editable;
      }
      if ({
        EditorAction.bringForward,
        EditorAction.sendBackward,
        EditorAction.top,
        EditorAction.bottom,
      }.contains(action)) {
        final part =
            _selectedPresentationSlide ?? presentation.slidePartNames.first;
        return presentation.canOrderSelectedObject(part, action.command);
      }
      return true;
    }
    final adapter = _pdfSource?.adapter;
    if (adapter == null) return false;
    if (_needsPdfPlacement(action) && adapter.placement == null) return false;
    if (_mode == 'Compose' && action == EditorAction.previous) {
      return adapter.activePageIndex > 0;
    }
    if (_mode == 'Compose' && action == EditorAction.next) {
      return adapter.activePageIndex + 1 < adapter.pageCount;
    }
    if (action == EditorAction.flatten) return adapter.hasAnnotations;
    if (action == EditorAction.search ||
        action == EditorAction.zoomIn ||
        action == EditorAction.zoomOut) {
      return _pdfSource!.viewer.isReady;
    }
    if (_mode != 'Compose' &&
        (action == EditorAction.previous || action == EditorAction.next)) {
      return _pdfSource!.hasSearchMatches;
    }
    if (action == EditorAction.deletePage) return adapter.pageCount > 1;
    if (action == EditorAction.apply) return adapter.hasRedactions;
    if ({
      EditorAction.delete,
      EditorAction.erase,
      EditorAction.moveSignature,
      EditorAction.resizeSignature,
    }.contains(action)) {
      return adapter.selectedAnnotation != null;
    }
    return true;
  }

  Future<void> _dispatch(EditorAction action) async {
    if (_dispatching) return;
    final supported = _supports(action);
    final result = await EditorCommandDispatcher({
      if (supported)
        action: () async {
          final state = _history.stateId;
          final pdfBytes = _pdfSource?.adapter.bytes;
          _transientActionApplied = false;
          setState(() => _dispatching = true);
          try {
            await _handleContextAction(action.command);
            return _history.stateId != state ||
                    !listEquals(pdfBytes, _pdfSource?.adapter.bytes) ||
                    _transientActionApplied
                ? EditorCommandResult.applied
                : EditorCommandResult.canceled;
          } finally {
            if (mounted) setState(() => _dispatching = false);
          }
        },
    }).dispatch(action);
    if (!mounted) return;
    if (result == EditorCommandResult.failed ||
        result == EditorCommandResult.unsupported) {
      _showCapability(
        result == EditorCommandResult.failed
            ? AppLocalizations.of(context).actionFailed
            : AppLocalizations.of(context).unsupportedMessage,
      );
    }
    setState(() {});
  }

  void _popOrHome() {
    if (!mounted) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/home');
    }
  }

  Future<void> _leave() async {
    if (_saving || _leaving) return;
    _leaving = true;
    try {
      if (_dirty) {
        final l = AppLocalizations.of(context);
        final choice = await showDialog<bool>(
          context: context,
          animationStyle: AppMotion.dialog(context),
          builder: (context) => AlertDialog(
            title: Text(l.unsavedChanges),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l.cancel),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l.discard),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(l.save),
              ),
            ],
          ),
        );
        if (choice == null || !mounted) return;
        if (choice && !await _saveDocument()) return;
        if (choice && _dirty) return;
        if (!choice) {
          _spreadsheetSession?.cancel();
          _draftTimer?.cancel();
          await _clearDraft();
        }
      }
      if (!_dirty && _path != null) await _clearDraft();
      if (!mounted) return;
      setState(() => _allowLeave = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _popOrHome();
      });
    } finally {
      if (!_allowLeave) _leaving = false;
    }
  }

  String? get _path {
    final location = widget.item.location;
    return location is SandboxLocation ? location.path : null;
  }

  @override
  void initState() {
    super.initState();
    _mode = _modes.contains(widget.initialMode)
        ? widget.initialMode!
        : _modes.first;
    // Word opens in its read-only preview unless navigation explicitly asks
    // for an editing mode. Keep Excel's launch behavior consistent.
    _officePreviewMode = _isOffice && !_modes.contains(widget.initialMode);
    _open();
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _pdfSource?.dispose();
    _spreadsheetSession?.dispose();
    super.dispose();
  }

  Future<bool> _saveDocument() async {
    final save = _save;
    if (save == null || _saving) return false;
    _spreadsheetSession?.commit();
    setState(() => _saving = true);
    final savedState = _history.stateId;
    try {
      await save();
      _history.markSaved(savedState);
      _recovered = false;
      if (!_dirty) await _clearDraft();
      await _refreshRepositoryMetadata();
      if (mounted) {
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).savedLocally,
          kind: AppAnnouncementKind.success,
        );
      }
      return true;
    } catch (error) {
      if (mounted) {
        AppAnnouncementBar.show(
          context,
          message: 'Could not save document: $error',
          kind: AppAnnouncementKind.error,
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _refreshRepositoryMetadata() async {
    final path = _path;
    if (path == null) return;
    final file = File(path);
    if (!await file.exists()) return;
    final stat = await file.stat();
    await LocalDocumentLibrary.instance.repository.save(
      widget.item.copyWith(sizeBytes: stat.size, modifiedAt: stat.modified),
    );
    await LocalDocumentLibrary.instance.persistMetadata();
  }

  Future<void> _sharePdf() async {
    final path = _path;
    if (path == null || widget.item.type != DocumentFileType.pdf) return;
    try {
      final bytes = _pdfSource?.bytes ?? await File(path).readAsBytes();
      await Printing.sharePdf(bytes: bytes, filename: widget.item.name);
    } catch (error) {
      if (mounted) {
        AppAnnouncementBar.show(
          context,
          message: 'Could not share document: $error',
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  Future<void> _printOfficeDocument() async {
    final spreadsheet = _spreadsheetDocument;
    final presentation = _presentationDocument;
    if (!_isOffice ||
        (spreadsheet == null && presentation == null) ||
        _loading ||
        _saving ||
        _dispatching) {
      return;
    }

    FocusManager.instance.primaryFocus?.unfocus();
    _spreadsheetSession?.commit();
    setState(() => _dispatching = true);
    try {
      await WordPrintSheet.show(
        context,
        preparePdf: () => spreadsheet != null
            ? OfficePdfExporter.spreadsheet(spreadsheet, preserveLayout: true)
            : OfficePdfExporter.presentation(presentation!),
        name: widget.item.name,
        service: const WordPrintService(),
      );
    } catch (error) {
      if (mounted) {
        AppAnnouncementBar.show(
          context,
          message: 'Could not prepare document for printing: $error',
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _dispatching = false);
    }
  }

  List<String> get _modes => switch (widget.item.type) {
    DocumentFileType.pdf => const [
      'Edit',
      'Annotate',
      'Sign',
      'Insert',
      'Draw',
      'Compose',
    ],
    DocumentFileType.docx => const ['Edit', 'Insert', 'Draw', 'Review'],
    DocumentFileType.xlsx => const ['Edit', 'Formula', 'Format', 'Insert'],
    DocumentFileType.pptx => const ['Edit', 'Insert', 'Format'],
    _ => const ['Preview'],
  };

  void _showCapability(String message) {
    AppAnnouncementBar.show(context, message: message);
  }

  Future<void> _goToPage() async {
    final source = _pdfSource;
    if (source == null) {
      _showCapability('Page navigation is available for PDF documents.');
      return;
    }
    final controller = TextEditingController();
    final route = DialogRoute<int>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context).goToPage),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            hintText: AppLocalizations.of(context).uiPageNumber,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, int.tryParse(controller.text)),
            child: Text(AppLocalizations.of(context).uiGo),
          ),
        ],
      ),
    );
    final page = await Navigator.of(context).push(route);
    await route.completed;
    controller.dispose();
    if (!mounted ||
        page == null ||
        page < 1 ||
        page > source.adapter.pageCount) {
      return;
    }
    await source.viewer.goToPage(pageNumber: page);
  }

  Future<void> _goToExcelPage() async {
    final spreadsheet = _spreadsheetDocument;
    if (spreadsheet == null || _loading || _dispatching) return;
    final totalPages = spreadsheet.sheets.length.clamp(1, 100000);
    final target = await WordGoToPageDialog.show(
      context,
      totalPages: totalPages,
    );
    if (!mounted || target == null) return;
    final sheet = spreadsheet.sheets[target - 1];
    _spreadsheetSession?.commit();
    _spreadsheetSession?.selectSheet(sheet.part);
    _selectedSpreadsheetCell = 'A1';
    _sheetStyleCacheKey = null;
    _refreshViewer();
    _showCapability(
      WordLocalizations.of(context).wordGoToPageMoved(target, totalPages),
    );
  }

  Future<void> _startPresentation() async {
    final document = _presentationDocument;
    if (document == null || document.slidePartNames.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            backgroundColor: Colors.black,
            body: SlideCanvas(
              document: document,
              selectedSlide: _selectedPresentationSlide,
              readOnly: true,
              presenting: true,
              onSelectionChanged: (part) => _selectedPresentationSlide = part,
            ),
          ),
        ),
      );
    } finally {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      if (mounted) _refreshViewer();
    }
  }

  Future<void> _goToPresentationPage() async {
    final document = _presentationDocument;
    if (document == null || document.slidePartNames.isEmpty || _loading) return;
    final parts = document.slidePartNames;
    final page = await WordGoToPageDialog.show(
      context,
      totalPages: parts.length,
    );
    if (!mounted || page == null || page > parts.length) return;
    _officePreviewMode = true;
    _selectedPresentationSlide = parts[page - 1];
    _refreshViewer();
  }

  Future<void> _handleContextAction(String action) async {
    if (widget.item.type == DocumentFileType.pdf) {
      await _handlePdfAction(action);
      return;
    }
    final spreadsheet = _spreadsheetDocument;
    if (spreadsheet != null) {
      await _handleSpreadsheetAction(spreadsheet, action);
      return;
    }
    final presentation = _presentationDocument;
    if (presentation != null) {
      await _handlePresentationAction(presentation, action);
      return;
    }
    final document = _wordDocument;
    if (document != null && _mode == 'Edit') {
      switch (action) {
        case 'Bold':
          document.toggleBold();
          _refreshViewer();
          return;
        case 'Italic':
          document.toggleItalic();
          _refreshViewer();
          return;
        case 'Underline':
          document.toggleUnderline();
          _refreshViewer();
          return;
      }
    }
    if (document != null && _mode == 'Insert' && action == 'Text') {
      final value = await _promptPdfText('Insert text');
      if (!mounted || value == null || value.trim().isEmpty) return;
      document.appendPlainText(value.trim());
      _refreshViewer();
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

  void _refreshViewer() {
    final rebuild = _rebuildViewer;
    if (!mounted) return;
    if (rebuild != null) {
      setState(() => _viewer = rebuild());
      return;
    }
    final spreadsheet = _spreadsheetDocument;
    if (spreadsheet != null) {
      setState(() {
        _viewer = SpreadsheetGrid(
          document: spreadsheet,
          session: _spreadsheetSession,
          readOnly: _officePreviewMode,
          onSelectionChanged: (address) =>
              _updateState(() => _selectedSpreadsheetCell = address),
        );
      });
      return;
    }
    final presentation = _presentationDocument;
    if (presentation != null) {
      setState(
        () => _viewer = SlideCanvas(
          document: presentation,
          readOnly: _officePreviewMode,
          compact: true,
          selectedSlide: _selectedPresentationSlide,
        ),
      );
    }
  }

  void _setOfficePreviewMode(bool previewMode) {
    if (_officePreviewMode == previewMode ||
        (_spreadsheetDocument == null && _presentationDocument == null)) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    _spreadsheetSession?.commit();
    final rebuild = _rebuildViewer;
    setState(() {
      _officePreviewMode = previewMode;
      if (rebuild != null) _viewer = rebuild();
    });
  }

  void _toggleOfficeFullScreen() {
    if (!_officeFullScreen) {
      FocusManager.instance.primaryFocus?.unfocus();
      _spreadsheetSession?.commit();
    }
    setState(() => _officeFullScreen = !_officeFullScreen);
  }

  Future<void> _showDocumentDetails() async {
    FocusManager.instance.primaryFocus?.unfocus();
    var sizeBytes = widget.item.sizeBytes;
    final path = _path;
    if (path != null) {
      try {
        sizeBytes = await File(path).length();
      } on FileSystemException {
        // Keep the library metadata if the file cannot be inspected.
      }
    }
    if (!mounted) return;
    await WordFileInfoSheet.show(
      context,
      item: widget.item,
      sizeBytes: sizeBytes,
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
    final presentation = _presentationDocument;
    if (presentation != null) {
      final parts = presentation.slidePartNames;
      if (!parts.contains(_selectedPresentationSlide)) {
        _selectedPresentationSlide = parts.firstOrNull;
      }
      final part = _selectedPresentationSlide;
      if (part != null &&
          !presentation
              .visualObjects(part)
              .any((o) => o.id == presentation.selectedObjectId)) {
        presentation.selectedObjectId = null;
      }
    }
    final sheet = _spreadsheetDocument;
    final styleKey = (
      sheet?.package,
      sheet?.package.revision,
      sheet?.sheetPart,
      _selectedSpreadsheetCell,
    );
    if (_sheetStyleCacheKey != styleKey) {
      _sheetStyleCacheKey = styleKey;
      _selectedSheetStyles =
          sheet?.stylesInRange(_selectedSpreadsheetCell) ?? const [];
    }
    final accent = _accent(context);
    final isWord = widget.item.type == DocumentFileType.docx;
    final isExcel = widget.item.type == DocumentFileType.xlsx;
    final isOffice = _isOffice;
    return PopScope(
      canPop: isWord || _allowLeave,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          if (isOffice && _officeFullScreen) {
            setState(() => _officeFullScreen = false);
          } else {
            _leave();
          }
        }
      },
      child: Scaffold(
        backgroundColor: isOffice ? Colors.white : null,
        appBar: isOffice && !_officeFullScreen
            ? OfficeEditorAppBar(
                assetRoot: _officeAssetRoot,
                accent: accent,
                mode: _typedMode,
                modes: [
                  for (final mode in EditorMode.values)
                    if (_modes.contains(mode.command)) mode,
                ],
                busy: _saving || _dispatching,
                previewMode: _officePreviewMode,
                canUndo: _canUndo,
                canRedo: _canRedo,
                onBack: _leave,
                onDone: () => _setOfficePreviewMode(true),
                onUndo: _canUndo ? _undo : null,
                onRedo: _canRedo ? _redo : null,
                onMode: (mode) => setState(() => _mode = mode.command),
                onSheets: isExcel
                    ? _showExcelSheetPicker
                    : _goToPresentationPage,
                onShare: _shareOfficeDocument,
                onMore: _showEditorMenu,
              )
            : _officeFullScreen
            ? null
            : isWord
            ? AppBar(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                title: Text(widget.item.name),
                leading: IconButton(
                  tooltip: 'Back',
                  onPressed: _popOrHome,
                  icon: const AppIconifyMaterial(Icons.arrow_back),
                ),
                actions: [
                  IconButton(
                    tooltip: 'Save',
                    onPressed: _save == null || _saving
                        ? null
                        : () {
                            _saveDocument();
                          },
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
              )
            : widget.item.type == DocumentFileType.image ||
                  widget.item.type == DocumentFileType.unknown
            ? AppBar(title: Text(widget.item.name))
            : EditorHeader(
                documentName: widget.item.name,
                textScale: MediaQuery.textScalerOf(context).scale(1),
                kind: _kind,
                mode: _typedMode,
                modes: [
                  for (final m in _modes)
                    for (final typed in EditorMode.values)
                      if (typed.command == m) typed,
                ],
                compact: MediaQuery.sizeOf(context).width < 600,
                toolbarAssetRoot: switch (widget.item.type) {
                  DocumentFileType.pptx => PptxEditorAssets.toolbarRoot,
                  DocumentFileType.xlsx => ExcelEditorAssets.toolbarRoot,
                  DocumentFileType.pdf => PdfEditorAssets.toolbarRoot,
                  _ => null,
                },
                dirty: _dirty,
                busy: _saving || _dispatching,
                onBack: _leave,
                onSave: _save == null
                    ? null
                    : () {
                        _saveDocument();
                      },
                onUndo: _canUndo ? _undo : null,
                onRedo: _canRedo ? _redo : null,
                onShare: widget.item.type == DocumentFileType.pdf
                    ? _sharePdf
                    : null,
                onMenu: _showEditorMenu,
                onMode: (mode) => setState(() => _mode = mode.command),
              ),
        bottomNavigationBar:
            isOffice && !_officeFullScreen && _officePreviewMode
            ? OfficeActionBar(
                assetRoot: _officeAssetRoot,
                accent: accent,
                previewMode: _officePreviewMode,
                enabled: !_loading && !_saving && _error == null,
                onPreview: isExcel ? _goToExcelPage : _goToPresentationPage,
                onEdit: () => _setOfficePreviewMode(false),
                present: !isExcel,
                onFullscreen: isExcel
                    ? _toggleOfficeFullScreen
                    : _startPresentation,
                onPrint: _printOfficeDocument,
              )
            : null,
        body: Stack(
          children: [
            Column(
              children: [
                if (isWord)
                  _EditorToolbar(
                    accent: accent,
                    canSave: _save != null,
                    canUndo: _canUndo,
                    canRedo: _canRedo,
                    onUndo: _undo,
                    onRedo: _redo,
                    mode: _mode,
                    modes: _modes,
                    onModeChanged: (value) {
                      if (value != null) setState(() => _mode = value);
                    },
                    onAction: _handleTopAction,
                  ),
                if (!isWord &&
                    (!isOffice || (!_officePreviewMode && !_officeFullScreen)))
                  widget.item.type == DocumentFileType.pptx
                      ? PptxRibbon(
                          mode: _typedMode,
                          isEnabled: _supports,
                          onAction: _dispatch,
                          selected: _selectedSlideVisual,
                          onFormat: _formatPresentationText,
                        )
                      : EditorRibbon(
                          kind: _kind,
                          mode: _typedMode,
                          twoRows: isOffice ? false : null,
                          compact: false,
                          minHeight: isOffice ? 84 : null,
                          isEnabled: _supports,
                          isSelected: _actionSelected,
                          isMixed: _actionMixed,
                          value: _actionValue,
                          disabledReason: (action) =>
                              _kind == EditorKind.pdf &&
                                  _needsPdfPlacement(action) &&
                                  _pdfSource?.adapter.placement == null
                              ? AppLocalizations.of(context).uiSelectPdfArea
                              : _kind == EditorKind.sheet
                              ? AppLocalizations.of(context).editorSelectRange
                              : _kind == EditorKind.slide
                              ? AppLocalizations.of(context).editorSelectObject
                              : null,
                          onAction: _dispatch,
                          assetPathFor: switch (widget.item.type) {
                            DocumentFileType.pptx =>
                              PptxEditorAssets.toolbarFor,
                            DocumentFileType.xlsx =>
                              ExcelEditorAssets.toolbarFor,
                            DocumentFileType.pdf => PdfEditorAssets.toolbarFor,
                            _ => null,
                          },
                        )
                else if (isWord)
                  _ContextToolbar(
                    mode: _mode,
                    accent: accent,
                    spreadsheet: widget.item.type == DocumentFileType.xlsx,
                    presentation: widget.item.type == DocumentFileType.pptx,
                    pdf: widget.item.type == DocumentFileType.pdf,
                    onAction: _handleContextAction,
                  ),
                if (!_loading &&
                    _pdfSource != null &&
                    {'Insert', 'Sign', 'Draw', 'Annotate'}.contains(_mode) &&
                    _pdfSource!.adapter.placement == null)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    child: Text(AppLocalizations.of(context).pdfSelectionHelp),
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
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.all(
                                  widget.item.type == DocumentFileType.pptx
                                      ? 0
                                      : AppSpacing.md,
                                ),
                                child: _viewer,
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
            if (isOffice && _officeFullScreen)
              Positioned(
                top: MediaQuery.paddingOf(context).top + 8,
                right: 12,
                child: Material(
                  color: Colors.white,
                  elevation: 3,
                  borderRadius: BorderRadius.circular(12),
                  child: IconButton(
                    tooltip: WordLocalizations.of(context).wordExitFullScreen,
                    onPressed: _toggleOfficeFullScreen,
                    icon: const AppIconifyMaterial(
                      Icons.fullscreen_exit_rounded,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
