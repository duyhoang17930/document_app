import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';
import 'package:flutter/services.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';

import '../services/local_document_library.dart';
import '../services/offline_document_tool_service.dart';

class DocumentEditorPage extends StatefulWidget {
  const DocumentEditorPage({required this.item, super.key});

  final FileItem item;

  @override
  State<DocumentEditorPage> createState() => _DocumentEditorPageState();
}

class _DocumentEditorPageState extends State<DocumentEditorPage> {
  Widget? _viewer;
  Future<void> Function()? _save;
  String? _error;
  bool _loading = true;
  bool _saving = false;
  String _mode = 'Edit';
  String? _pdfDraft;
  final CommandHistory _history = CommandHistory();
  VoidCallback? _undo;
  VoidCallback? _redo;
  DocxDocument? _wordDocument;
  SpreadsheetDocument? _spreadsheetDocument;
  PresentationDocument? _presentationDocument;
  Widget Function()? _rebuildViewer;
  String _selectedSpreadsheetCell = 'A1';

  String? get _path {
    final location = widget.item.location;
    return location is SandboxLocation ? location.path : null;
  }

  @override
  void initState() {
    super.initState();
    _mode = _modes.first;
    _open();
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
          final engine = const DocxEngine();
          final model = await engine.open(Uri.file(path));
          _wordDocument = model;
          late Widget Function() rebuild;
          rebuild = () => WordEditorSurface(
            document: model,
            onEdit: (before, after) {
              _history.execute(
                CallbackEditCommand(
                  onApply: () => model.replacePlainText(after),
                  onUndo: () => model.replacePlainText(before),
                ),
              );
              if (mounted) setState(() => _viewer = rebuild());
            },
          );
          _undo = () {
            if (_history.undo() && mounted) setState(() => _viewer = rebuild());
          };
          _redo = () {
            if (_history.redo() && mounted) setState(() => _viewer = rebuild());
          };
          _rebuildViewer = rebuild;
          viewer = rebuild();
          save = () => engine.save(model, Uri.file(path));
        case DocumentFileType.xlsx:
          final engine = const XlsxEngine();
          final model = await engine.open(Uri.file(path));
          _spreadsheetDocument = model;
          late Widget Function() rebuild;
          rebuild = () => SpreadsheetGrid(
            document: model,
            onSelectionChanged: (address) => _selectedSpreadsheetCell = address,
            onEdit: (before, after) {
              _history.execute(
                CallbackEditCommand(
                  onApply: () => model.restore(after),
                  onUndo: () => model.restore(before),
                ),
              );
              if (mounted) setState(() {});
            },
          );
          _undo = () {
            if (_history.undo() && mounted) setState(() => _viewer = rebuild());
          };
          _redo = () {
            if (_history.redo() && mounted) setState(() => _viewer = rebuild());
          };
          _rebuildViewer = rebuild;
          viewer = rebuild();
          save = () => engine.save(model, Uri.file(path));
        case DocumentFileType.pptx:
          final engine = const PptxEngine();
          final model = await engine.open(Uri.file(path));
          _presentationDocument = model;
          viewer = engine.buildViewer(model);
          save = () => engine.save(model, Uri.file(path));
        case DocumentFileType.pdf:
          final engine = const PdfEngine();
          final model = await engine.open(Uri.file(path));
          viewer = engine.buildViewer(model);
        case DocumentFileType.image:
          viewer = Center(child: Image.file(File(path), fit: BoxFit.contain));
        case DocumentFileType.unknown:
          throw const UnsupportedFileFailure('unsupported document type');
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

  Future<void> _saveDocument() async {
    final save = _save;
    if (save == null || _saving) return;
    setState(() => _saving = true);
    try {
      await save();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Document saved locally.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save document: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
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
      'Review',
      'Annotate',
      'Sign',
      'Insert',
      'Draw',
    ],
    DocumentFileType.docx => const ['Edit', 'Insert', 'Draw', 'Review'],
    DocumentFileType.xlsx => const ['Formula', 'Format', 'Insert', 'Edit'],
    DocumentFileType.pptx => const ['Edit', 'Insert', 'Format'],
    _ => const ['Preview'],
  };

  Future<void> _showEditorMenu() async {
    final action = await showModalBottomSheet<String>(
      context: context,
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
        _showCapability('Page navigation is provided by the document viewer.');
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
    final controller = TextEditingController(
      text: 'Copy of ${widget.item.name}',
    );
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Save as'),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    final path = _path;
    final service = LocalDocumentLibrary.instance.fileService;
    if (!mounted ||
        name == null ||
        name.isEmpty ||
        path == null ||
        service == null) {
      return;
    }
    await _saveDocument();
    final item = await service.importBytes(
      bytes: await File(path).readAsBytes(),
      name: name,
    );
    await LocalDocumentLibrary.instance.repository.save(item);
    await LocalDocumentLibrary.instance.persistMetadata();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Saved as a new local file.')),
      );
    }
  }

  Future<void> _printDocument() async {
    final path = _path;
    if (path == null || widget.item.type != DocumentFileType.pdf) {
      _showCapability('Printing is currently available for PDF documents.');
      return;
    }
    await Printing.layoutPdf(onLayout: (_) async => File(path).readAsBytes());
  }

  Future<void> _convertToPdf() async {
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
    if (mounted) context.pop();
  }

  void _showCapability(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleContextAction(String action) async {
    if (widget.item.type == DocumentFileType.pdf) {
      _handlePdfAction(action);
      return;
    }
    final spreadsheet = _spreadsheetDocument;
    if (spreadsheet != null) {
      await _handleSpreadsheetAction(spreadsheet, action);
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
    final presentation = _presentationDocument;
    if (presentation != null && _mode == 'Insert' && action == 'Text') {
      final parts = presentation.slidePartNames;
      if (parts.isEmpty) {
        _showCapability('This presentation has no editable slides.');
        return;
      }
      presentation.appendSlideText(parts.first, '[Text box]');
      _refreshViewer();
      return;
    }
    if (document != null && _mode == 'Insert' && action == 'Text') {
      document.appendPlainText('[Inserted text]');
      _refreshViewer();
      return;
    }
    _showCapability('$action is not available for this document yet.');
  }

  Future<void> _handleSpreadsheetAction(
    SpreadsheetDocument spreadsheet,
    String action,
  ) async {
    final address = _selectedSpreadsheetCell;
    final column = RegExp(r'^[A-Z]+').firstMatch(address)?.group(0) ?? 'A';
    final row =
        int.tryParse(RegExp(r'[0-9]+$').firstMatch(address)?.group(0) ?? '1') ??
        1;
    final formula = switch (action) {
      'SUM' => '=SUM(B$row:F$row)',
      'AVERAGE' => '=AVERAGE(B$row:F$row)',
      'COUNT' => '=COUNT(B$row:F$row)',
      'MIN' => '=MIN(B$row:F$row)',
      'MAX' => '=MAX(B$row:F$row)',
      'IF' => '=IF(B$row>0,1,0)',
      'AND' => '=AND(B$row>0,C$row>0)',
      'OR' => '=OR(B$row>0,C$row>0)',
      'ROUND' => '=ROUND(B$row,2)',
      'CONCAT' => '=CONCAT(B$row,C$row)',
      _ => null,
    };
    if (_mode == 'Formula' && formula != null) {
      _applySpreadsheetMutation(() => spreadsheet.setFormula(address, formula));
      return;
    }
    if (_mode == 'Format') {
      _applySpreadsheetMutation(() {
        switch (action) {
          case 'Width':
            spreadsheet.setColumnWidth(column, 18);
          case 'Height':
            spreadsheet.setRowHeight(row, 24);
          case 'Merge':
            spreadsheet.mergeCells('$address:$column${row + 1}');
          case 'Number':
            spreadsheet.setCellStyle(
              address,
              const SpreadsheetCellStyle(numberFormat: 'number'),
            );
          case 'Currency':
            spreadsheet.setCellStyle(
              address,
              const SpreadsheetCellStyle(numberFormat: 'currency'),
            );
          case 'Percent':
            spreadsheet.setCellStyle(
              address,
              const SpreadsheetCellStyle(numberFormat: 'percent'),
            );
        }
      });
      return;
    }
    if (_mode == 'Insert') {
      switch (action) {
        case 'Insert row':
          _applySpreadsheetMutation(() => spreadsheet.insertRows(row));
        case 'Delete row':
          _applySpreadsheetMutation(() => spreadsheet.deleteRows(row));
        case 'Insert column':
          _applySpreadsheetMutation(() => spreadsheet.insertColumns(column));
        case 'Delete column':
          _applySpreadsheetMutation(() => spreadsheet.deleteColumns(column));
        case 'Freeze row':
          _applySpreadsheetMutation(
            () => spreadsheet.setFreezePanes(rows: row),
          );
        case 'Freeze column':
          _applySpreadsheetMutation(
            () => spreadsheet.setFreezePanes(
              columns: spreadsheetColumnNumber(column) + 1,
            ),
          );
      }
      return;
    }
    if (_mode == 'Edit') {
      switch (action) {
        case 'Copy':
          await Clipboard.setData(
            ClipboardData(text: spreadsheet.readCell(address).value ?? ''),
          );
        case 'Cut':
          await Clipboard.setData(
            ClipboardData(text: spreadsheet.readCell(address).value ?? ''),
          );
          _applySpreadsheetMutation(() => spreadsheet.setText(address, ''));
        case 'Paste':
          final data = await Clipboard.getData(Clipboard.kTextPlain);
          if (data?.text != null) {
            _applySpreadsheetMutation(
              () => spreadsheet.setText(address, data!.text!),
            );
          }
        case 'Bold':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyle(
              address,
              const SpreadsheetCellStyle(bold: true),
            ),
          );
        case 'Italic':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyle(
              address,
              const SpreadsheetCellStyle(italic: true),
            ),
          );
        case 'Underline':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyle(
              address,
              const SpreadsheetCellStyle(underline: true),
            ),
          );
        case 'Strike':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyle(
              address,
              const SpreadsheetCellStyle(strikeThrough: true),
            ),
          );
        case 'Font size':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyle(
              address,
              const SpreadsheetCellStyle(fontSize: 14),
            ),
          );
        case 'Text color':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyle(
              address,
              const SpreadsheetCellStyle(fontColor: '#1D4ED8'),
            ),
          );
        case 'Fill color':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyle(
              address,
              const SpreadsheetCellStyle(fillColor: '#DBEAFE'),
            ),
          );
        case 'Align left':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyle(
              address,
              const SpreadsheetCellStyle(horizontalAlignment: 'left'),
            ),
          );
        case 'Align center':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyle(
              address,
              const SpreadsheetCellStyle(horizontalAlignment: 'center'),
            ),
          );
        case 'Align right':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyle(
              address,
              const SpreadsheetCellStyle(horizontalAlignment: 'right'),
            ),
          );
        case 'Align middle':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyle(
              address,
              const SpreadsheetCellStyle(verticalAlignment: 'center'),
            ),
          );
      }
      return;
    }
    _showCapability('$action is not available for this spreadsheet yet.');
  }

  void _applySpreadsheetMutation(void Function() mutation) {
    final spreadsheet = _spreadsheetDocument;
    if (spreadsheet == null) return;
    final before = spreadsheet.snapshot();
    mutation();
    final after = spreadsheet.snapshot();
    _history.execute(
      CallbackEditCommand(
        onApply: () => spreadsheet.restore(after),
        onUndo: () => spreadsheet.restore(before),
      ),
    );
    _refreshViewer();
  }

  int spreadsheetColumnNumber(String column) {
    var result = 0;
    for (final code in column.codeUnits) {
      result = result * 26 + code - 64;
    }
    return result - 1;
  }

  void _handleTopAction(String action) {
    if (action == 'Export is available from More.') {
      _saveDocument();
      return;
    }
    _showCapability(action);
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
    final controller = TextEditingController(
      text: _pdfDraft == null ? '' : _pdfDraft!.split(': ').skip(1).join(': '),
    );
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$action draft'),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 4,
          decoration: InputDecoration(
            hintText: action == 'New signature'
                ? 'Type your signature'
                : 'Enter draft content',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save draft'),
          ),
        ],
      ),
    );
    controller.dispose();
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
    final accent = _accent(context);
    return Scaffold(
      appBar: AppBar(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        title: Text(widget.item.name),
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => context.pop(),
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
            onPressed: _save == null || _saving ? null : _saveDocument,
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
            spreadsheet: widget.item.type == DocumentFileType.xlsx,
            onAction: _handleContextAction,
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
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.md),
                          child: _viewer,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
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
    required this.spreadsheet,
    required this.onAction,
  });

  final String mode;
  final Color accent;
  final bool spreadsheet;
  final ValueChanged<String> onAction;

  @override
  Widget build(BuildContext context) {
    final actions = spreadsheet
        ? switch (mode) {
            'Insert' => [
              'Insert row',
              'Delete row',
              'Insert column',
              'Delete column',
              'Freeze row',
              'Freeze column',
            ],
            'Format' => [
              'Width',
              'Height',
              'Merge',
              'Number',
              'Currency',
              'Percent',
            ],
            'Formula' => [
              'SUM',
              'AVERAGE',
              'COUNT',
              'MIN',
              'MAX',
              'IF',
              'AND',
              'OR',
              'ROUND',
              'CONCAT',
            ],
            _ => [
              'Cut',
              'Copy',
              'Paste',
              'Bold',
              'Italic',
              'Underline',
              'Strike',
              'Font size',
              'Text color',
              'Fill color',
              'Align left',
              'Align center',
              'Align right',
              'Align middle',
            ],
          }
        : switch (mode) {
            'Insert' => ['Text', 'Image', 'Link', 'Table'],
            'Draw' => ['Pen', 'Color', 'Thickness', 'Erase'],
            'Annotate' => ['Highlight', 'Underline', 'Strikeout', 'Delete'],
            'Sign' => ['New signature', 'History'],
            'Formula' => ['SUM', 'AVERAGE', 'COUNT', 'IF'],
            'Format' => ['Width', 'Height', 'Merge', 'Number'],
            'Review' => ['Comment', 'Previous', 'Next', 'Accept', 'Reject'],
            _ => ['Cut', 'Copy', 'Bold', 'Italic', 'Underline'],
          };
    return SizedBox(
      height: 66,
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        child: ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          scrollDirection: Axis.horizontal,
          itemCount: actions.length,
          separatorBuilder: (context, index) =>
              const SizedBox(width: AppSpacing.xs),
          itemBuilder: (context, index) => TextButton.icon(
            onPressed: () => onAction(actions[index]),
            icon: Icon(Icons.tune_outlined, color: accent, size: 18),
            label: Text(actions[index]),
          ),
        ),
      ),
    );
  }
}
