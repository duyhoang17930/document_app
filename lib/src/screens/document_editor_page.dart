import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';
import 'package:flutter/services.dart';
import 'package:cunning_document_scanner/cunning_document_scanner.dart';
import 'package:pdf_document/pdf_document.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';

import '../services/local_document_library.dart';
import '../services/offline_document_tool_service.dart';
import '../services/signature_repository.dart';
import '../widgets/ink_capture_dialog.dart';
import '../widgets/signature_capture_dialog.dart';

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
  PdfSource? _pdfSource;
  final CommandHistory _history = CommandHistory();
  VoidCallback? _undo;
  VoidCallback? _redo;
  DocxDocument? _wordDocument;
  SpreadsheetDocument? _spreadsheetDocument;
  PresentationDocument? _presentationDocument;
  Widget Function()? _rebuildViewer;
  String _selectedSpreadsheetCell = 'A1';
  String? _selectedPresentationSlide;
  final LocalSignatureRepository _signatureRepository =
      LocalSignatureRepository();
  List<SavedSignature> _savedPdfSignatures = const [];

  bool get _canUndo =>
      _history.canUndo || (_pdfSource?.adapter.canUndo ?? false);

  bool get _canRedo =>
      _history.canRedo || (_pdfSource?.adapter.canRedo ?? false);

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

  @override
  void dispose() {
    _pdfSource?.dispose();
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
          _selectedPresentationSlide = model.slidePartNames.firstOrNull;
          late Widget Function() rebuild;
          rebuild = () => SlideCanvas(
            document: model,
            onSelectionChanged: (part) => _selectedPresentationSlide = part,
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
            if (_history.undo() && mounted) {
              setState(() => _viewer = rebuild());
            }
          };
          _redo = () {
            if (_history.redo() && mounted) {
              setState(() => _viewer = rebuild());
            }
          };
          _rebuildViewer = rebuild;
          viewer = rebuild();
          save = () => engine.save(model, Uri.file(path));
        case DocumentFileType.pdf:
          final engine = const PdfEngine();
          final model = await engine.open(Uri.file(path));
          _pdfSource = model;
          _savedPdfSignatures = await _signatureRepository.load();
          late Widget Function() rebuild;
          rebuild = () => PdfEditorViewer(source: model);
          _undo = () {
            if (model.adapter.canUndo) {
              model.adapter.undo();
              model.markViewerDirty();
              if (mounted) setState(() => _viewer = rebuild());
            }
          };
          _redo = () {
            if (model.adapter.canRedo) {
              model.adapter.redo();
              model.markViewerDirty();
              if (mounted) setState(() => _viewer = rebuild());
            }
          };
          _rebuildViewer = rebuild;
          viewer = rebuild();
          save = () => engine.save(model, Uri.file(path));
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

  Future<bool> _saveDocument() async {
    final save = _save;
    if (save == null || _saving) return false;
    setState(() => _saving = true);
    try {
      await save();
      await _refreshRepositoryMetadata();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Document saved locally.')),
        );
      }
      return true;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save document: $error')),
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not share document: $error')),
        );
      }
    }
  }

  List<String> get _modes => switch (widget.item.type) {
    DocumentFileType.pdf => const [
      'Edit',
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
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.8,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              _menuItem('Save', Icons.save_outlined, 'save'),
              _menuItem('Save as', Icons.save_alt_outlined, 'saveAs'),
              _menuItem(
                'Convert to PDF',
                Icons.picture_as_pdf_outlined,
                'convert',
              ),
              if (widget.item.type == DocumentFileType.xlsx)
                _menuItem('Save to App', Icons.file_download_outlined, 'save'),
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
        await _goToPage();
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
    final saved = widget.item.type == DocumentFileType.pdf
        ? true
        : await _saveDocument();
    if (!saved) return;
    final bytes = widget.item.type == DocumentFileType.pdf
        ? _pdfSource?.bytes
        : await File(path).readAsBytes();
    if (bytes == null) return;
    final item = await service.importBytes(bytes: bytes, name: name);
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
    final bytes = _pdfSource?.bytes ?? await File(path).readAsBytes();
    await Printing.layoutPdf(onLayout: (_) async => bytes);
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

  Future<void> _goToPage() async {
    final source = _pdfSource;
    if (source == null) {
      _showCapability('Page navigation is available for PDF documents.');
      return;
    }
    final controller = TextEditingController();
    final page = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Go to page'),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(hintText: 'Page number'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, int.tryParse(controller.text)),
            child: const Text('Go'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (!mounted || page == null || page < 1) return;
    await source.viewer.goToPage(pageNumber: page);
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
      document.appendPlainText('[Inserted text]');
      _refreshViewer();
      return;
    }
    _showCapability('$action is not available for this document yet.');
  }

  Future<void> _handlePresentationAction(
    PresentationDocument presentation,
    String action,
  ) async {
    final parts = presentation.slidePartNames;
    if (parts.isEmpty) {
      _showCapability('This presentation has no editable slides.');
      return;
    }
    final part =
        _selectedPresentationSlide != null &&
            parts.contains(_selectedPresentationSlide)
        ? _selectedPresentationSlide!
        : parts.first;

    if (_mode == 'Edit') {
      switch (action) {
        case 'Copy':
          await Clipboard.setData(
            ClipboardData(text: presentation.readSlideText(part)),
          );
          _showCapability('Slide text copied.');
          return;
        case 'Cut':
          await Clipboard.setData(
            ClipboardData(text: presentation.readSlideText(part)),
          );
          _applyPresentationMutation(
            presentation,
            () => presentation.replaceSlideText(part, ''),
          );
          return;
        case 'Paste':
          final data = await Clipboard.getData(Clipboard.kTextPlain);
          final text = data?.text?.trim();
          if (text != null && text.isNotEmpty) {
            _applyPresentationMutation(
              presentation,
              () => presentation.appendSlideText(part, text),
            );
          }
          return;
        case 'Bold':
        case 'Italic':
        case 'Underline':
        case 'Strike':
          _applyPresentationMutation(
            presentation,
            () => presentation.toggleTextStyle(part, action),
          );
          return;
      }
    }

    if (_mode == 'Insert') {
      switch (action) {
        case 'Duplicate':
          _applyPresentationMutation(
            presentation,
            () => presentation.appendSlideText(
              part,
              presentation.readSlideText(part),
            ),
          );
        case 'Text':
          _applyPresentationMutation(
            presentation,
            () => presentation.appendSlideText(part, '[Text box]'),
          );
        case 'Image':
          final image = await _pickPdfFile(
            type: FileType.custom,
            extensions: ['png', 'jpg', 'jpeg'],
          );
          if (image != null) {
            _applyPresentationMutation(
              presentation,
              () => presentation.insertImage(
                part,
                image.bytes,
                extension: image.name.split('.').last,
              ),
            );
          }
        case 'Camera':
          await _capturePresentationImage(presentation, part);
        case 'Shape':
          await _showPresentationShapePicker(presentation, part);
      }
      return;
    }

    if (_mode == 'Format') {
      switch (action) {
        case 'Background':
          _applyPresentationMutation(
            presentation,
            () => presentation.setSlideFormat(part, background: 'blue'),
          );
        case 'Border':
          _applyPresentationMutation(
            presentation,
            () => presentation.setSlideFormat(part, border: true),
          );
        case 'Bring forward':
          _applyPresentationMutation(
            presentation,
            () => presentation.setSlideFormat(part, layer: 1),
          );
        case 'Send backward':
          _applyPresentationMutation(
            presentation,
            () => presentation.setSlideFormat(part, layer: -1),
          );
        case 'Top':
          _applyPresentationMutation(
            presentation,
            () => presentation.setSlideFormat(part, layer: 100),
          );
        case 'Bottom':
          _applyPresentationMutation(
            presentation,
            () => presentation.setSlideFormat(part, layer: -100),
          );
      }
      return;
    }

    _showCapability('$action is not available for this presentation yet.');
  }

  Future<void> _capturePresentationImage(
    PresentationDocument presentation,
    String part,
  ) async {
    try {
      final paths = await CunningDocumentScanner.getPictures(noOfPages: 1);
      final path = paths?.firstOrNull;
      if (path == null) return;
      final bytes = await File(path).readAsBytes();
      _applyPresentationMutation(
        presentation,
        () => presentation.insertImage(part, bytes, extension: 'jpg'),
      );
    } catch (error) {
      if (mounted) _showCapability('Camera insertion failed: $error');
    }
  }

  Future<void> _showPresentationShapePicker(
    PresentationDocument presentation,
    String part,
  ) async {
    const shapes = [
      'Diamond',
      'Round speech bubble',
      'Rectangle speech bubble',
      'Pentagon',
      'Star',
      'Circle',
      'Triangle',
      'Arrow',
      'Double arrow',
      'Text box',
      'Line',
      'Arrow line',
      'Square',
      'Rounded rectangle',
    ];
    final shape = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: GridView.builder(
          padding: const EdgeInsets.all(AppSpacing.lg),
          shrinkWrap: true,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisExtent: 76,
            crossAxisSpacing: AppSpacing.sm,
            mainAxisSpacing: AppSpacing.sm,
          ),
          itemCount: shapes.length,
          itemBuilder: (context, index) => InkWell(
            borderRadius: AppRadius.button,
            onTap: () => Navigator.pop(context, shapes[index]),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: AppRadius.button,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.category_outlined),
                  const SizedBox(height: 4),
                  Text(
                    shapes[index],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (shape == null || !mounted) return;
    _applyPresentationMutation(
      presentation,
      () => presentation.insertShape(part, shape),
    );
  }

  void _applyPresentationMutation(
    PresentationDocument presentation,
    void Function() mutation,
  ) {
    final before = presentation.snapshot();
    mutation();
    final after = presentation.snapshot();
    _history.execute(
      CallbackEditCommand(
        onApply: () => presentation.restore(after),
        onUndo: () => presentation.restore(before),
      ),
    );
    _refreshViewer();
  }

  Future<void> _handleSpreadsheetAction(
    SpreadsheetDocument spreadsheet,
    String action,
  ) async {
    final range = _selectedSpreadsheetCell;
    final address = _spreadsheetActiveAddress(range);
    final column = RegExp(r'^[A-Z]+').firstMatch(address)?.group(0) ?? 'A';
    final row =
        int.tryParse(RegExp(r'[0-9]+$').firstMatch(address)?.group(0) ?? '1') ??
        1;
    if (_mode == 'Formula' && _spreadsheetFormulaGroups.containsKey(action)) {
      await _showFormulaGroup(spreadsheet, address, action);
      return;
    }
    final formula = switch (action) {
      'SUM' => '=SUM(B$row:F$row)',
      'AVERAGE' => '=AVERAGE(B$row:F$row)',
      'COUNT' => '=COUNT(B$row:F$row)',
      'COUNTA' => '=COUNTA(B$row:F$row)',
      'ISBLANK' => '=ISBLANK(B$row)',
      'MIN' => '=MIN(B$row:F$row)',
      'MAX' => '=MAX(B$row:F$row)',
      'IF' => '=IF(B$row>0,1,0)',
      'AND' => '=AND(B$row>0,C$row>0)',
      'OR' => '=OR(B$row>0,C$row>0)',
      'NOT' => '=NOT(B$row>0)',
      'ROUND' => '=ROUND(B$row,2)',
      'CONCAT' => '=CONCAT(B$row,C$row)',
      'VLOOKUP' => '=VLOOKUP(B$row,A1:C1000,2,FALSE)',
      'HLOOKUP' => '=HLOOKUP(B$row,A1:F2,2,FALSE)',
      'XLOOKUP' => '=XLOOKUP(B$row,A1:A1000,B1:B1000,"Not found")',
      'INDEX' => '=INDEX(A1:C1000,$row,2)',
      'MATCH' => '=MATCH(B$row,A1:A1000,0)',
      'SUMIF' => '=SUMIF(A1:A1000,B$row,C1:C1000)',
      'SUMIFS' => '=SUMIFS(C1:C1000,A1:A1000,B$row)',
      'COUNTIF' => '=COUNTIF(A1:A1000,B$row)',
      'COUNTIFS' => '=COUNTIFS(A1:A1000,B$row)',
      'IFERROR' => '=IFERROR(B$row,"Error")',
      'LEFT' => '=LEFT(B$row,3)',
      'RIGHT' => '=RIGHT(B$row,3)',
      'MID' => '=MID(B$row,2,3)',
      'LEN' => '=LEN(B$row)',
      'TRIM' => '=TRIM(B$row)',
      'ABS' => '=ABS(B$row)',
      'MOD' => '=MOD(B$row,2)',
      'POWER' => '=POWER(B$row,2)',
      _ => null,
    };
    if (_mode == 'Formula' && formula != null) {
      _applySpreadsheetMutation(() => spreadsheet.setFormula(address, formula));
      return;
    }
    if (_mode == 'Edit') {
      switch (action) {
        case 'Find/Replace':
          await _showSpreadsheetFindReplace(spreadsheet);
          return;
        case 'Fill down':
          _applySpreadsheetMutation(() => spreadsheet.fillDown(range));
          return;
        case 'Fill right':
          _applySpreadsheetMutation(() => spreadsheet.fillRight(range));
          return;
        case 'Sort ascending':
          _applySpreadsheetMutation(() => spreadsheet.sortRange(range));
          return;
        case 'Sort descending':
          _applySpreadsheetMutation(
            () => spreadsheet.sortRange(range, ascending: false),
          );
          return;
        case 'Filter':
          _applySpreadsheetMutation(() => spreadsheet.setAutoFilter(range));
        case 'Copy':
          await Clipboard.setData(
            ClipboardData(text: spreadsheet.copyRangeAsTsv(range)),
          );
        case 'Cut':
          await Clipboard.setData(
            ClipboardData(text: spreadsheet.copyRangeAsTsv(range)),
          );
          _applySpreadsheetMutation(() => spreadsheet.clearRange(range));
        case 'Paste':
          final data = await Clipboard.getData(Clipboard.kTextPlain);
          if (data?.text != null) {
            _applySpreadsheetMutation(
              () => spreadsheet.pasteTsv(address, data!.text!),
            );
          }
        case 'Bold':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(bold: true),
            ),
          );
        case 'Italic':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(italic: true),
            ),
          );
        case 'Underline':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(underline: true),
            ),
          );
        case 'Strike':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(strikeThrough: true),
            ),
          );
        case 'Font size':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(fontSize: 14),
            ),
          );
        case 'Text color':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(fontColor: '#1D4ED8'),
            ),
          );
        case 'Fill color':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(fillColor: '#DBEAFE'),
            ),
          );
        case 'Align left':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(horizontalAlignment: 'left'),
            ),
          );
        case 'Align center':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(horizontalAlignment: 'center'),
            ),
          );
        case 'Align right':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(horizontalAlignment: 'right'),
            ),
          );
        case 'Align middle':
          _applySpreadsheetMutation(
            () => spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(verticalAlignment: 'center'),
            ),
          );
      }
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
            spreadsheet.mergeCells(range);
          case 'Number':
            spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(numberFormat: 'number'),
            );
          case 'Currency':
            spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(numberFormat: 'currency'),
            );
          case 'Percent':
            spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(numberFormat: 'percent'),
            );
          case 'Wrap':
            spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(wrapText: true),
            );
          case 'Border':
            spreadsheet.setCellStyleRange(
              range,
              const SpreadsheetCellStyle(
                borderStyle: 'thin',
                borderColor: '#94A3B8',
              ),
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
    _showCapability('$action is not available for this spreadsheet yet.');
  }

  Future<void> _showFormulaGroup(
    SpreadsheetDocument spreadsheet,
    String address,
    String group,
  ) async {
    final function = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            Text(group, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: AppSpacing.sm),
            for (final item in _spreadsheetFormulaGroups[group]!)
              ListTile(
                leading: const Icon(Icons.functions),
                title: Text(item),
                onTap: () => Navigator.pop(context, item),
              ),
          ],
        ),
      ),
    );
    if (function == null || !mounted) return;
    final row =
        int.tryParse(RegExp(r'[0-9]+$').firstMatch(address)?.group(0) ?? '1') ??
        1;
    final formula = switch (function) {
      'SUM' => '=SUM(B$row:F$row)',
      'AVERAGE' => '=AVERAGE(B$row:F$row)',
      'COUNT' => '=COUNT(B$row:F$row)',
      'COUNTA' => '=COUNTA(B$row:F$row)',
      'ISBLANK' => '=ISBLANK(B$row)',
      'MIN' => '=MIN(B$row:F$row)',
      'MAX' => '=MAX(B$row:F$row)',
      'IF' => '=IF(B$row>0,1,0)',
      'AND' => '=AND(B$row>0,C$row>0)',
      'OR' => '=OR(B$row>0,C$row>0)',
      'NOT' => '=NOT(B$row>0)',
      'ROUND' => '=ROUND(B$row,2)',
      'CONCAT' => '=CONCAT(B$row,C$row)',
      'TODAY' => '=TODAY()',
      'NOW' => '=NOW()',
      'DATE' => '=DATE(2026,1,1)',
      'VLOOKUP' => '=VLOOKUP(B$row,A1:C1000,2,FALSE)',
      'HLOOKUP' => '=HLOOKUP(B$row,A1:F2,2,FALSE)',
      'XLOOKUP' => '=XLOOKUP(B$row,A1:A1000,B1:B1000,"Not found")',
      'INDEX' => '=INDEX(A1:C1000,$row,2)',
      'MATCH' => '=MATCH(B$row,A1:A1000,0)',
      'SUMIF' => '=SUMIF(A1:A1000,B$row,C1:C1000)',
      'SUMIFS' => '=SUMIFS(C1:C1000,A1:A1000,B$row)',
      'COUNTIF' => '=COUNTIF(A1:A1000,B$row)',
      'COUNTIFS' => '=COUNTIFS(A1:A1000,B$row)',
      'IFERROR' => '=IFERROR(B$row,"Error")',
      'LEFT' => '=LEFT(B$row,3)',
      'RIGHT' => '=RIGHT(B$row,3)',
      'MID' => '=MID(B$row,2,3)',
      'LEN' => '=LEN(B$row)',
      'TRIM' => '=TRIM(B$row)',
      'ABS' => '=ABS(B$row)',
      'MOD' => '=MOD(B$row,2)',
      'POWER' => '=POWER(B$row,2)',
      _ => '=$address',
    };
    _applySpreadsheetMutation(() => spreadsheet.setFormula(address, formula));
  }

  Future<void> _showSpreadsheetFindReplace(
    SpreadsheetDocument spreadsheet,
  ) async {
    final find = TextEditingController();
    final replace = TextEditingController();
    final values = await showDialog<List<String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Find and replace'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: find,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Find'),
            ),
            TextField(
              controller: replace,
              decoration: const InputDecoration(labelText: 'Replace with'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, [find.text, replace.text]),
            child: const Text('Replace all'),
          ),
        ],
      ),
    );
    find.dispose();
    replace.dispose();
    if (!mounted || values == null || values.isEmpty || values.first.isEmpty) {
      return;
    }
    var changed = 0;
    _applySpreadsheetMutation(
      () => changed = spreadsheet.findAndReplace(values.first, values[1]),
    );
    if (mounted) {
      _showCapability('$changed cell(s) replaced.');
    }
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

  String _spreadsheetActiveAddress(String selection) =>
      selection.split(':').first;

  void _handleTopAction(String action) {
    if (action == 'Export is available from More.') {
      _saveDocument();
      return;
    }
    _showCapability(action);
  }

  Future<void> _handlePdfAction(String action) async {
    final source = _pdfSource;
    if (source == null) return;
    final adapter = source.adapter;
    switch (action) {
      case 'Text':
        final value = await _promptPdfText('Insert text');
        if (value != null) adapter.addFreeText(value);
      case 'Image':
        final image = await _pickPdfFile(
          type: FileType.custom,
          extensions: ['png', 'jpg', 'jpeg'],
        );
        if (image != null) adapter.addImage(image.bytes);
      case 'Link':
        final value = await _promptPdfText('Insert link URL');
        if (value != null) adapter.addLink(value);
      case 'Stamp':
        final value = await _promptPdfText('Insert stamp text');
        if (value != null) adapter.addStamp(value);
      case 'Attachment':
        final attachment = await _pickPdfFile(type: FileType.any);
        if (attachment != null) {
          adapter.addAttachment(
            fileName: attachment.name,
            data: attachment.bytes,
          );
        }
      case 'Note':
      case 'Comment':
        final value = await _promptPdfText('Insert note');
        if (value != null) adapter.addNote(value);
      case 'Pen':
        final strokes = await showInkCaptureDialog(context);
        if (strokes != null) {
          final page = adapter.pageCropBox();
          final target = PdfRect(
            page.left + 36,
            page.bottom + page.height * 0.45,
            page.right - 36,
            page.bottom + page.height * 0.75,
          );
          final width = 640.0;
          final height = 260.0;
          adapter.addInk(
            rect: target,
            strokes: [
              for (final stroke in strokes)
                [
                  for (final point in stroke)
                    (
                      target.left + point.dx / width * target.width,
                      target.top - point.dy / height * target.height,
                    ),
                ],
            ],
          );
        }
      case 'Color':
        adapter.setColor(Colors.red);
        _showCapability('PDF annotation color set to red.');
      case 'Thickness':
        adapter.setStrokeWidth(4);
        _showCapability('PDF pen thickness set to 4.');
      case 'Erase':
        adapter.deleteSelected();
      case 'Highlight':
        adapter.addMarkup(PdfMarkupKind.highlight);
      case 'Underline':
        adapter.addMarkup(PdfMarkupKind.underline);
      case 'Strikeout':
        adapter.addMarkup(PdfMarkupKind.strikeOut);
      case 'Redact':
        adapter.addRedaction();
      case 'Apply':
        if (!adapter.applyRedactions()) {
          _showCapability('Mark a PDF area for redaction first.');
        }
      case 'Delete':
        adapter.deleteSelected();
      case 'New signature':
        final bytes = await showSignatureCaptureDialog(context);
        if (bytes != null) {
          final name = await _promptPdfText(
            'Save signature as',
            confirmLabel: 'Save and insert',
          );
          final signature = await _signatureRepository.save(bytes, name: name);
          _savedPdfSignatures = [signature, ..._savedPdfSignatures];
          adapter.addImage(signature.bytes);
        }
      case 'History':
        await _showSignatureHistory(adapter);
      case 'Move signature':
        final offset = await _promptPdfPair(
          'Move selected annotation',
          firstLabel: 'Horizontal points',
          secondLabel: 'Vertical points',
          firstHint: '20',
          secondHint: '0',
        );
        if (offset == null ||
            !adapter.moveSelected(dx: offset.first, dy: offset.second)) {
          _showCapability('Select an inserted PDF item before moving it.');
        }
      case 'Resize signature':
        final size = await _promptPdfPair(
          'Resize selected annotation',
          firstLabel: 'Width in points',
          secondLabel: 'Height in points',
          firstHint: '180',
          secondHint: '70',
        );
        if (size == null ||
            !adapter.resizeSelected(width: size.first, height: size.second)) {
          _showCapability('Select an inserted PDF item before resizing it.');
        }
      case 'Search':
        final value = await _promptPdfText(
          'Search PDF',
          confirmLabel: 'Search',
        );
        if (value != null) source.search(value);
      case 'Zoom in':
        await source.viewer.zoomUp();
      case 'Zoom out':
        await source.viewer.zoomDown();
      case 'Previous':
        await source.previousMatch();
      case 'Next':
        await source.nextMatch();
      case 'Accept':
        adapter.flattenAnnotations();
      case 'Reject':
        adapter.deleteSelected();
    }
    source.markViewerDirty();
    _refreshViewer();
  }

  Future<void> _showSignatureHistory(PdfEditingMutationAdapter adapter) async {
    if (_savedPdfSignatures.isEmpty) {
      _showCapability('No saved signatures are available offline.');
      return;
    }
    final signature = await showModalBottomSheet<SavedSignature>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            const ListTile(
              leading: Icon(Icons.draw_outlined),
              title: Text('Saved signatures'),
            ),
            for (final value in _savedPdfSignatures)
              ListTile(
                leading: const Icon(Icons.draw_outlined),
                title: Text(value.name),
                onTap: () => Navigator.pop(context, value),
              ),
          ],
        ),
      ),
    );
    if (!mounted || signature == null) return;
    adapter.addImage(signature.bytes);
  }

  Future<({double first, double second})?> _promptPdfPair(
    String title, {
    required String firstLabel,
    required String secondLabel,
    required String firstHint,
    required String secondHint,
  }) async {
    final first = TextEditingController(text: firstHint);
    final second = TextEditingController(text: secondHint);
    final result = await showDialog<({double first, double second})>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: first,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: InputDecoration(labelText: firstLabel),
            ),
            TextField(
              controller: second,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: InputDecoration(labelText: secondLabel),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final firstValue = double.tryParse(first.text.trim());
              final secondValue = double.tryParse(second.text.trim());
              if (firstValue == null || secondValue == null) return;
              Navigator.pop(context, (first: firstValue, second: secondValue));
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
    first.dispose();
    second.dispose();
    return result;
  }

  Future<({String name, Uint8List bytes})?> _pickPdfFile({
    required FileType type,
    List<String>? extensions,
  }) async {
    final result = await FilePicker.pickFiles(
      type: type,
      allowedExtensions: extensions,
      withData: true,
    );
    final PlatformFile? file = result?.files.single;
    final Uint8List? bytes = file?.bytes;
    if (file == null || bytes == null || bytes.isEmpty) return null;
    return (name: file.name, bytes: Uint8List.fromList(bytes));
  }

  Future<String?> _promptPdfText(
    String title, {
    String confirmLabel = 'Insert',
  }) async {
    final controller = TextEditingController();
    final query = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'Enter text'),
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    controller.dispose();
    if (query == null || query.isEmpty) return null;
    return query;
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
    final isWord = widget.item.type == DocumentFileType.docx;
    return Scaffold(
      appBar: isWord
          ? AppBar(
              backgroundColor: accent,
              foregroundColor: Colors.white,
              title: Text(widget.item.name),
              leading: IconButton(
                tooltip: 'Back',
                onPressed: () => context.pop(),
                icon: const Icon(Icons.arrow_back),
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
                      : const Icon(Icons.save_outlined),
                ),
                IconButton(
                  tooltip: 'More',
                  onPressed: _showEditorMenu,
                  icon: const Icon(Icons.more_horiz),
                ),
              ],
            )
          : _NonWordEditorAppBar(
              accent: accent,
              mode: _mode,
              modes: _modes,
              canUndo: _canUndo,
              canRedo: _canRedo,
              saving: _saving,
              canSave: _save != null,
              onBack: () => context.pop(),
              onSave: () {
                _saveDocument();
              },
              onUndo: _undo,
              onRedo: _redo,
              onShare: widget.item.type == DocumentFileType.pdf
                  ? _sharePdf
                  : () {
                      _saveDocument();
                    },
              onMore: _showEditorMenu,
              onModeChanged: (value) {
                if (value != null) setState(() => _mode = value);
              },
            ),
      body: Column(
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
          _ContextToolbar(
            mode: _mode,
            accent: accent,
            spreadsheet: widget.item.type == DocumentFileType.xlsx,
            presentation: widget.item.type == DocumentFileType.pptx,
            pdf: widget.item.type == DocumentFileType.pdf,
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

class _NonWordEditorAppBar extends StatelessWidget
    implements PreferredSizeWidget {
  const _NonWordEditorAppBar({
    required this.accent,
    required this.mode,
    required this.modes,
    required this.canUndo,
    required this.canRedo,
    required this.saving,
    required this.canSave,
    required this.onBack,
    required this.onSave,
    required this.onUndo,
    required this.onRedo,
    required this.onShare,
    required this.onMore,
    required this.onModeChanged,
  });

  final Color accent;
  final String mode;
  final List<String> modes;
  final bool canUndo;
  final bool canRedo;
  final bool saving;
  final bool canSave;
  final VoidCallback onBack;
  final VoidCallback onSave;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final VoidCallback onShare;
  final VoidCallback onMore;
  final ValueChanged<String?> onModeChanged;

  @override
  Widget build(BuildContext context) {
    final selected = modes.contains(mode) ? mode : modes.first;
    return AppBar(
      backgroundColor: accent,
      foregroundColor: Colors.white,
      leading: IconButton(
        tooltip: 'Back',
        onPressed: onBack,
        icon: const Icon(Icons.arrow_back),
      ),
      title: Center(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: selected,
                isExpanded: true,
                isDense: true,
                iconSize: 18,
                icon: const Icon(Icons.unfold_more, color: Colors.black87),
                dropdownColor: Colors.white,
                borderRadius: BorderRadius.circular(16),
                style: const TextStyle(color: Colors.black87, fontSize: 16),
                items: [
                  for (final item in modes)
                    DropdownMenuItem(
                      value: item,
                      child: Text(item, overflow: TextOverflow.ellipsis),
                    ),
                ],
                selectedItemBuilder: (context) => [
                  for (final item in modes)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Text(item, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: onModeChanged,
              ),
            ),
          ),
        ),
      ),
      actions: [
        IconButton(
          tooltip: 'Save',
          onPressed: canSave && !saving ? onSave : null,
          icon: saving
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check),
        ),
        IconButton(
          tooltip: 'Undo',
          onPressed: canUndo ? onUndo : null,
          icon: const Icon(Icons.undo),
        ),
        IconButton(
          tooltip: 'Redo',
          onPressed: canRedo ? onRedo : null,
          icon: const Icon(Icons.redo),
        ),
        IconButton(
          tooltip: 'Export or share',
          onPressed: onShare,
          icon: const Icon(Icons.ios_share_outlined),
        ),
        IconButton(
          tooltip: 'More',
          onPressed: onMore,
          icon: const Icon(Icons.more_horiz),
        ),
      ],
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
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
    required this.presentation,
    required this.pdf,
    required this.onAction,
  });

  final String mode;
  final Color accent;
  final bool spreadsheet;
  final bool presentation;
  final bool pdf;
  final ValueChanged<String> onAction;

  IconData _actionIcon(String action) => switch (action) {
    'Information' => Icons.info_outline,
    'Logical' => Icons.rule_outlined,
    'Lookup' => Icons.menu_book_outlined,
    'Math' => Icons.functions,
    'Statistics' => Icons.bar_chart_outlined,
    'Date/Time' => Icons.history,
    'Engineering' => Icons.build_outlined,
    'Financial' => Icons.attach_money,
    'Width' => Icons.width_normal_outlined,
    'Height' => Icons.height,
    'Merge' => Icons.table_view_outlined,
    'Wrap' => Icons.wrap_text,
    'Border' => Icons.border_all,
    'Number' || 'Currency' || 'Percent' => Icons.looks_3_outlined,
    'Insert row' || 'Delete row' => Icons.table_rows_outlined,
    'Insert column' || 'Delete column' => Icons.view_column_outlined,
    'Freeze row' || 'Freeze column' => Icons.push_pin_outlined,
    'Cut' => Icons.content_cut,
    'Copy' => Icons.copy_outlined,
    'Paste' => Icons.content_paste,
    'Bold' => Icons.format_bold,
    'Italic' => Icons.format_italic,
    'Underline' => Icons.format_underlined,
    'Strike' => Icons.strikethrough_s,
    'Font size' => Icons.format_size,
    'Text color' => Icons.format_color_text,
    'Fill color' => Icons.format_color_fill,
    'Align left' => Icons.format_align_left,
    'Align center' => Icons.format_align_center,
    'Align right' => Icons.format_align_right,
    'Align middle' => Icons.vertical_align_center,
    'Duplicate' => Icons.library_add_outlined,
    'Image' => Icons.image_outlined,
    'Camera' => Icons.camera_alt_outlined,
    'Shape' => Icons.category_outlined,
    'Background' => Icons.palette_outlined,
    'Bring forward' || 'Top' => Icons.layers_outlined,
    'Send backward' || 'Bottom' => Icons.layers_clear_outlined,
    'Text' => Icons.text_fields,
    'Link' => Icons.link,
    'Stamp' => Icons.approval_outlined,
    'Attachment' => Icons.attach_file,
    'Note' || 'Comment' => Icons.comment_outlined,
    'Pen' => Icons.edit,
    'Color' => Icons.color_lens_outlined,
    'Thickness' => Icons.line_weight,
    'Erase' || 'Delete' => Icons.delete_outline,
    'Highlight' => Icons.highlight,
    'Strikeout' => Icons.strikethrough_s,
    'Redact' => Icons.block_outlined,
    'Apply' => Icons.check_circle_outline,
    'New signature' => Icons.draw_outlined,
    'History' => Icons.history,
    'Move signature' => Icons.open_with,
    'Resize signature' => Icons.aspect_ratio,
    'Search' => Icons.search,
    'Zoom in' => Icons.zoom_in,
    'Zoom out' => Icons.zoom_out,
    'Previous' => Icons.chevron_left,
    'Next' => Icons.chevron_right,
    'Accept' => Icons.check,
    'Reject' => Icons.close,
    _ => Icons.tune_outlined,
  };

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
              'Wrap',
              'Border',
            ],
            'Formula' => [..._spreadsheetFormulaGroups.keys],
            _ => [
              'Cut',
              'Copy',
              'Paste',
              'Find/Replace',
              'Fill down',
              'Fill right',
              'Sort ascending',
              'Sort descending',
              'Filter',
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
        : presentation
        ? switch (mode) {
            'Insert' => ['Duplicate', 'Image', 'Camera', 'Shape'],
            'Format' => [
              'Background',
              'Border',
              'Bring forward',
              'Send backward',
              'Top',
              'Bottom',
            ],
            _ => [
              'Cut',
              'Copy',
              'Paste',
              'Bold',
              'Italic',
              'Underline',
              'Strike',
            ],
          }
        : pdf
        ? switch (mode) {
            'Edit' => [
              'Search',
              'Zoom in',
              'Zoom out',
              'Redact',
              'Apply',
              'Delete',
            ],
            'Insert' => ['Text', 'Link', 'Stamp', 'Attachment', 'Note'],
            'Draw' => ['Pen', 'Color', 'Thickness', 'Erase'],
            'Annotate' => ['Highlight', 'Underline', 'Strikeout', 'Delete'],
            'Sign' => [
              'New signature',
              'History',
              'Move signature',
              'Resize signature',
            ],
            'Review' => [
              'Search',
              'Zoom in',
              'Zoom out',
              'Comment',
              'Previous',
              'Next',
              'Accept',
              'Reject',
            ],
            _ => ['Search', 'Zoom in', 'Zoom out'],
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
          itemBuilder: (context, index) {
            final action = actions[index];
            final icon = (spreadsheet || presentation || pdf)
                ? _actionIcon(action)
                : Icons.tune_outlined;
            return TextButton.icon(
              onPressed: () => onAction(action),
              icon: Icon(icon, color: accent, size: 18),
              label: Text(action),
            );
          },
        ),
      ),
    );
  }
}
