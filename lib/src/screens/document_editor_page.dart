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
import '../services/offline_document_tool_service.dart';
import '../services/signature_repository.dart';
import '../widgets/ink_capture_dialog.dart';
import '../widgets/signature_capture_dialog.dart';
import '../widgets/document_color_picker.dart';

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

class DocumentEditorPage extends StatefulWidget {
  const DocumentEditorPage({required this.item, this.initialMode, super.key});

  final FileItem item;
  final String? initialMode;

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
  SpreadsheetEditingSession? _spreadsheetSession;
  PresentationDocument? _presentationDocument;
  Widget Function()? _rebuildViewer;
  String _selectedSpreadsheetCell = 'A1';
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

  bool _supports(EditorAction action) {
    if (_loading || _saving || _save == null) return false;
    if (_kind == EditorKind.sheet) return true;
    if (_kind == EditorKind.slide) {
      if ({
        EditorAction.bringForward,
        EditorAction.sendBackward,
        EditorAction.top,
        EditorAction.bottom,
      }.contains(action)) {
        return _presentationDocument?.selectedObjectId != null;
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
    final result = await EditorCommandDispatcher({
      if (_supports(action))
        action: () async {
          await _handleContextAction(action.command);
          return EditorCommandResult.applied;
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
    _open();
  }

  @override
  void dispose() {
    _draftTimer?.cancel();
    _pdfSource?.dispose();
    _spreadsheetSession?.dispose();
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
      var sourcePath = path;
      final draft = File('$path.recovery');
      if (!await draft.exists()) await const AtomicFileWriter().recover(draft);
      if (widget.item.type != DocumentFileType.docx &&
          await draft.exists() &&
          mounted) {
        final l = AppLocalizations.of(context);
        final restore = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: Text(l.unsavedChanges),
            content: Text(l.recoverDraft),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l.discard),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(l.openFiles),
              ),
            ],
          ),
        );
        if (restore == null) {
          if (mounted) {
            setState(() => _allowLeave = true);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _popOrHome();
            });
          }
          return;
        }
        if (restore == true) {
          sourcePath = draft.path;
          _recovered = true;
        } else if (restore == false) {
          await _clearDraft();
        }
      }
      Widget viewer;
      Future<void> Function()? save;
      switch (widget.item.type) {
        case DocumentFileType.docx:
          final engine = const DocxEngine();
          final model = await engine.open(Uri.file(sourcePath));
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
          final model = await engine.open(Uri.file(sourcePath));
          _spreadsheetDocument = model;
          final session = SpreadsheetEditingSession(
            model,
            onEdit: (edit) {
              _history.recordApplied(edit);
              if (mounted) setState(() {});
            },
          );
          _spreadsheetSession = session;
          var hadDraft = false;
          session.addListener(() {
            if (hadDraft != session.hasDraftChanges) {
              hadDraft = session.hasDraftChanges;
              if (mounted) setState(() {});
            }
          });
          Widget rebuild() => SpreadsheetGrid(
            document: model,
            session: session,
            onSelectionChanged: (address) => _selectedSpreadsheetCell = address,
          );
          _undo = () {
            session.commit();
            if (_history.undo()) {
              session.refresh();
              _refreshViewer();
            }
          };
          _redo = () {
            session.commit();
            if (_history.redo()) {
              session.refresh();
              _refreshViewer();
            }
          };
          _rebuildViewer = rebuild;
          viewer = rebuild();
          save = () => engine.save(model, Uri.file(path));
        case DocumentFileType.pptx:
          final engine = const PptxEngine();
          final model = await engine.open(Uri.file(sourcePath));
          _presentationDocument = model;
          _selectedPresentationSlide = model.slidePartNames.firstOrNull;
          late Widget Function() rebuild;
          rebuild = () => SlideCanvas(
            document: model,
            onSelectionChanged: (part) =>
                setState(() => _selectedPresentationSlide = part),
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
          final model = await _openPdf(sourcePath);
          _pdfSource = model;
          _savedPdfSignatures = await _signatureRepository.load();
          late Widget Function() rebuild;
          rebuild = () => PdfEditorViewer(
            source: model,
            onSelectionChanged: () {
              if (mounted) setState(() {});
            },
          );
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
      _draftTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _persistDraft(),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<PdfSource> _openPdf(String path) async {
    String? password;
    while (mounted) {
      try {
        return await const PdfEngine().open(Uri.file(path), password: password);
      } on CosPasswordException {
        if (!mounted) rethrow;
        final l = AppLocalizations.of(context);
        final controller = TextEditingController();
        final route = DialogRoute<String>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(l.pdfPassword),
            content: TextField(
              controller: controller,
              obscureText: true,
              autofocus: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: InputDecoration(
                errorText: password == null ? null : l.pdfPasswordIncorrect,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, controller.text),
                child: Text(l.openFiles),
              ),
            ],
          ),
        );
        password = await Navigator.of(context).push(route);
        await route.completed;
        controller.dispose();
        if (password == null) {
          throw const UnsupportedFileFailure('Password required');
        }
      }
    }
    throw StateError('Editor closed');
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).savedLocally)),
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
      'Compose',
    ],
    DocumentFileType.docx => const ['Edit', 'Insert', 'Draw', 'Review'],
    DocumentFileType.xlsx => const ['Formula', 'Format', 'Insert', 'Edit'],
    DocumentFileType.pptx => const ['Edit', 'Insert', 'Format'],
    _ => const ['Preview'],
  };

  Future<void> _showEditorMenu() async {
    if (_saving) return;
    final l = AppLocalizations.of(context);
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
              _menuItem(l.save, Icons.save_outlined, 'save'),
              _menuItem(l.saveAs, Icons.save_alt_outlined, 'saveAs'),
              _menuItem(
                'Convert to PDF',
                Icons.picture_as_pdf_outlined,
                'convert',
              ),
              if (widget.item.type == DocumentFileType.xlsx)
                _menuItem('Save to App', Icons.file_download_outlined, 'save'),
              _menuItem(l.goToPage, Icons.find_in_page_outlined, 'page'),
              _menuItem(l.printTool, Icons.print_outlined, 'print'),
              _menuItem(l.shareTool, Icons.ios_share_outlined, 'share'),
              _menuItem(l.fileInfo, Icons.info_outline, 'info'),
              _menuItem(
                l.delete,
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
    final enabled =
        !_saving &&
        switch (value) {
          'save' || 'saveAs' => _save != null,
          'page' || 'print' || 'share' => _pdfSource != null,
          'convert' =>
            _spreadsheetDocument != null ||
                _presentationDocument != null ||
                _wordDocument != null,
          _ => true,
        };
    return ListTile(
      enabled: enabled,
      subtitle: enabled
          ? null
          : Text(AppLocalizations.of(context).unsupportedMessage),
      leading: Icon(icon, color: destructive ? Colors.red : null),
      title: Text(
        label,
        style: destructive ? const TextStyle(color: Colors.red) : null,
      ),
      onTap: enabled ? () => Navigator.pop(context, value) : null,
    );
  }

  Future<void> _saveAs() async {
    _spreadsheetSession?.commit();
    final controller = TextEditingController(
      text: 'Copy of ${widget.item.name}',
    );
    final route = DialogRoute<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context).saveAs),
        content: TextField(controller: controller, autofocus: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(AppLocalizations.of(context).save),
          ),
        ],
      ),
    );
    final name = await Navigator.of(context).push(route);
    await route.completed;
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
    try {
      _spreadsheetSession?.commit();
      final bytes =
          _pdfSource?.bytes ??
          _spreadsheetDocument?.snapshot() ??
          _presentationDocument?.snapshot().packageBytes ??
          _wordDocument?.package.encode();
      if (bytes == null) return;
      final extension = widget.item.type.extension;
      final outputName = name.toLowerCase().endsWith('.$extension')
          ? name
          : '$name.$extension';
      final item = await service.importBytes(bytes: bytes, name: outputName);
      await LocalDocumentLibrary.instance.repository.save(item);
      await LocalDocumentLibrary.instance.persistMetadata();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).uiSavedCopy)),
        );
      }
    } catch (_) {
      if (mounted) _showCapability(AppLocalizations.of(context).actionFailed);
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
      if (!await _saveDocument()) return;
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
        title: Text(AppLocalizations.of(context).uiDeleteDocument),
        content: Text(AppLocalizations.of(context).deleteConfirmation),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context).editorDelete),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true || _saving) return;
    final service = LocalDocumentLibrary.instance.fileService;
    if (service == null) {
      _showCapability(AppLocalizations.of(context).actionFailed);
      return;
    }
    _draftTimer?.cancel();
    setState(() => _saving = true);
    try {
      await _clearDraft();
      await service.delete(widget.item);
      await LocalDocumentLibrary.instance.repository.delete(widget.item.id);
      await LocalDocumentLibrary.instance.persistMetadata();
      if (mounted) {
        setState(() => _allowLeave = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _popOrHome();
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        _showCapability(AppLocalizations.of(context).actionFailed);
        _draftTimer = Timer.periodic(
          const Duration(seconds: 10),
          (_) => _persistDraft(),
        );
      }
    }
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
    final route = DialogRoute<int>(
      context: context,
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

    final selectedVisual = presentation
        .visualObjects(part)
        .where((object) => object.id == presentation.selectedObjectId)
        .firstOrNull;
    if (_mode == 'Edit' && selectedVisual?.image != null) {
      _showCapability('Select a text box to edit its text.');
      return;
    }
    if (_mode == 'Edit') {
      switch (action) {
        case 'Copy':
          await Clipboard.setData(
            ClipboardData(text: presentation.editableText(part)),
          );
          _showCapability('Slide text copied.');
          return;
        case 'Cut':
          await Clipboard.setData(
            ClipboardData(text: presentation.editableText(part)),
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
            () =>
                _selectedPresentationSlide = presentation.duplicateSlide(part),
          );
        case 'Text':
          _applyPresentationMutation(
            presentation,
            () => presentation.insertShape(part, 'Text box'),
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
      if (!mounted) return;
      switch (action) {
        case 'Background':
          final color = await _promptPdfText(
            AppLocalizations.of(context).editorBackground,
            confirmLabel: AppLocalizations.of(context).done,
          );
          if (color == null) return;
          _applyPresentationMutation(
            presentation,
            () => presentation.setSlideFormat(part, background: color),
          );
        case 'Border':
          _applyPresentationMutation(
            presentation,
            () => presentation.borderSelectedObject(part),
          );
        case 'Bring forward':
          _applyPresentationMutation(
            presentation,
            () => presentation.orderSelectedObject(part, action),
          );
        case 'Send backward':
          _applyPresentationMutation(
            presentation,
            () => presentation.orderSelectedObject(part, action),
          );
        case 'Top':
          _applyPresentationMutation(
            presentation,
            () => presentation.orderSelectedObject(part, action),
          );
        case 'Bottom':
          _applyPresentationMutation(
            presentation,
            () => presentation.orderSelectedObject(part, action),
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
    try {
      mutation();
    } catch (_) {
      presentation.restore(before);
      rethrow;
    }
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
    _spreadsheetSession?.commit();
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
    if ((_mode == 'Format' && {'Width', 'Height'}.contains(action)) ||
        (_mode == 'Edit' &&
            {'Font size', 'Text color', 'Fill color'}.contains(action))) {
      final typed = EditorAction.values.firstWhere(
        (value) => value.command == action,
      );
      final input = await _promptPdfText(
        typed.label(AppLocalizations.of(context)),
        confirmLabel: AppLocalizations.of(context).done,
      );
      if (input == null || !mounted) return;
      if (action.endsWith('color')) {
        if (!RegExp(r'^#?[0-9a-fA-F]{6}$').hasMatch(input)) {
          _showCapability(AppLocalizations.of(context).actionFailed);
          return;
        }
        final color = input.startsWith('#') ? input : '#$input';
        _applySpreadsheetMutation(
          () => spreadsheet.setCellStyleRange(
            range,
            action == 'Text color'
                ? SpreadsheetCellStyle(fontColor: color)
                : SpreadsheetCellStyle(fillColor: color),
          ),
        );
      } else {
        final number = double.tryParse(input);
        if (number == null || !number.isFinite || number <= 0 || number > 409) {
          _showCapability(AppLocalizations.of(context).actionFailed);
          return;
        }
        _applySpreadsheetMutation(() {
          if (action == 'Width') {
            spreadsheet.setColumnWidth(column, number);
          } else if (action == 'Height') {
            spreadsheet.setRowHeight(row, number);
          } else {
            spreadsheet.setCellStyleRange(
              range,
              SpreadsheetCellStyle(fontSize: number),
            );
          }
        });
      }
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
            () => spreadsheet.toggleRangeStyle(range, 'Bold'),
          );
        case 'Italic':
          _applySpreadsheetMutation(
            () => spreadsheet.toggleRangeStyle(range, 'Italic'),
          );
        case 'Underline':
          _applySpreadsheetMutation(
            () => spreadsheet.toggleRangeStyle(range, 'Underline'),
          );
        case 'Strike':
          _applySpreadsheetMutation(
            () => spreadsheet.toggleRangeStyle(range, 'Strike'),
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
      FocusScope.of(context).unfocus();
      _applySpreadsheetMutation(() {
        switch (action) {
          case 'Width':
            spreadsheet.setColumnWidth(column, 18);
          case 'Height':
            spreadsheet.setRowHeight(row, 24);
          case 'Merge':
            spreadsheet.mergeCells(range);
          case 'Unmerge':
            spreadsheet.unmergeCells(range);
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
    final route = DialogRoute<List<String>>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context).uiFindAndReplace),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: find,
              autofocus: true,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).uiFind,
              ),
            ),
            TextField(
              controller: replace,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context).uiReplaceWith,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, [find.text, replace.text]),
            child: Text(AppLocalizations.of(context).uiReplaceAll),
          ),
        ],
      ),
    );
    final values = await Navigator.of(context).push(route);
    await route.completed;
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
    _spreadsheetSession?.commit();
    final edit = spreadsheet.edit(mutation);
    if (edit != null) _history.recordApplied(edit);
    _spreadsheetSession?.refresh();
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
    final before = adapter.bytes;
    final l = AppLocalizations.of(context);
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
          final target =
              adapter.placement ??
              PdfRect(
                page.left + 36,
                page.bottom + page.height * 0.45,
                page.right - 36,
                page.bottom + page.height * 0.75,
              );
          final width = 1.0;
          final height = 1.0;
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
        final color = await showDocumentColorPicker(context);
        if (color == null) return;
        adapter.setColor(color);
      case 'Thickness':
        final value = await _promptPdfText(l.editorThickness);
        if (value == null) return;
        final width = double.tryParse(value);
        if (width == null || !width.isFinite || width < 1 || width > 24) {
          throw ArgumentError('Width');
        }
        adapter.setStrokeWidth(width);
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
        if (!await _confirmPdfOperation(l.editorApply)) {
          return;
        }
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
        if (_mode == 'Compose') {
          adapter.moveCurrentPage(adapter.activePageIndex - 1);
        } else {
          await source.previousMatch();
        }
      case 'Next':
        if (_mode == 'Compose') {
          adapter.moveCurrentPage(adapter.activePageIndex + 1);
        } else {
          await source.nextMatch();
        }
      case 'Accept':
        if (!await _confirmPdfOperation(l.editorFlatten)) {
          return;
        }
        adapter.flattenAnnotations();
      case 'Rotate page':
        adapter.rotateCurrentPage();
      case 'Insert page':
        adapter.insertBlankPage();
      case 'Delete page':
        if (!await _confirmPdfOperation(l.delete)) {
          return;
        }
        adapter.deleteCurrentPage();
      case 'Reject':
        adapter.deleteSelected();
    }
    if (!listEquals(before, adapter.bytes)) {
      source.markViewerDirty();
      _refreshViewer();
    }
  }

  Future<bool> _confirmPdfOperation(String title) async {
    final l = AppLocalizations.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(l.done),
              ),
            ],
          ),
        ) ??
        false;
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
    final route = DialogRoute<({double first, double second})>(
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
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () {
              final firstValue = double.tryParse(first.text.trim());
              final secondValue = double.tryParse(second.text.trim());
              if (firstValue == null || secondValue == null) return;
              Navigator.pop(context, (first: firstValue, second: secondValue));
            },
            child: Text(AppLocalizations.of(context).editorApply),
          ),
        ],
      ),
    );
    final result = await Navigator.of(context).push(route);
    await route.completed;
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
    final route = DialogRoute<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: AppLocalizations.of(context).uiEnterText,
          ),
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    final query = await Navigator.of(context).push(route);
    await route.completed;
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
                child: Text(AppLocalizations.of(context).close),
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
    return PopScope(
      canPop: isWord || _allowLeave,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: isWord
            ? AppBar(
                backgroundColor: accent,
                foregroundColor: Colors.white,
                title: Text(widget.item.name),
                leading: IconButton(
                  tooltip: 'Back',
                  onPressed: _popOrHome,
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
            : widget.item.type == DocumentFileType.image ||
                  widget.item.type == DocumentFileType.unknown
            ? AppBar(title: Text(widget.item.name))
            : EditorHeader(
                kind: _kind,
                mode: _typedMode,
                modes: [
                  for (final m in _modes)
                    for (final typed in EditorMode.values)
                      if (typed.command == m) typed,
                ],
                compact: MediaQuery.sizeOf(context).width < 600,
                dirty: _dirty,
                busy: _saving,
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
            if (!isWord)
              EditorRibbon(
                kind: _kind,
                mode: _typedMode,
                isEnabled: _supports,
                disabledReason: (action) =>
                    _kind == EditorKind.pdf &&
                        _needsPdfPlacement(action) &&
                        _pdfSource?.adapter.placement == null
                    ? AppLocalizations.of(context).uiSelectPdfArea
                    : null,
                onAction: _dispatch,
              )
            else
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
                            padding: const EdgeInsets.all(AppSpacing.md),
                            child: _viewer,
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
