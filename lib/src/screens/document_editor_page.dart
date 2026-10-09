import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';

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

  String? get _path {
    final location = widget.item.location;
    return location is SandboxLocation ? location.path : null;
  }

  @override
  void initState() {
    super.initState();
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
      Widget viewer;
      Future<void> Function()? save;
      switch (widget.item.type) {
        case DocumentFileType.docx:
          final engine = const DocxEngine();
          final model = await engine.open(Uri.file(path));
          viewer = engine.buildViewer(model);
          save = () => engine.save(model, Uri.file(path));
        case DocumentFileType.xlsx:
          final engine = const XlsxEngine();
          final model = await engine.open(Uri.file(path));
          viewer = engine.buildViewer(model);
          save = () => engine.save(model, Uri.file(path));
        case DocumentFileType.pptx:
          final engine = const PptxEngine();
          final model = await engine.open(Uri.file(path));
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
        ],
      ),
      body: Column(
        children: [
          _EditorToolbar(
            accent: accent,
            canSave: _save != null,
            onMore: _showDocumentDetails,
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
                : Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: _viewer,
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
    required this.onMore,
  });

  final Color accent;
  final bool canSave;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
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
            onPressed: null,
            icon: const Icon(Icons.undo_outlined),
          ),
          IconButton(
            tooltip: 'Redo',
            onPressed: null,
            icon: const Icon(Icons.redo_outlined),
          ),
          const Spacer(),
          DecoratedBox(
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: AppRadius.button,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Text(
                canSave ? 'Editing' : 'Preview',
                style: TextStyle(color: accent, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          IconButton(
            tooltip: 'More',
            onPressed: onMore,
            icon: const Icon(Icons.more_horiz),
          ),
        ],
      ),
    );
  }
}
