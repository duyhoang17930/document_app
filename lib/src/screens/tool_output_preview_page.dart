import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:printing/printing.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';

import '../l10n/app_localizations.dart';
import '../services/tool_output_store.dart';

class ToolOutputPreviewPage extends StatefulWidget {
  const ToolOutputPreviewPage({required this.draft, super.key});

  final ToolOutputDraft draft;

  @override
  State<ToolOutputPreviewPage> createState() => _ToolOutputPreviewPageState();
}

class _ToolOutputPreviewPageState extends State<ToolOutputPreviewPage> {
  bool _saving = false;
  bool _saved = false;

  Future<void> _saveLocally() async {
    if (_saving || _saved) return;
    setState(() => _saving = true);
    try {
      await const LocalToolOutputStore().save(widget.draft.parts);
      if (mounted) {
        setState(() => _saved = true);
        _message('Output saved to the local document library.');
      }
    } catch (error) {
      if (mounted) _message('Could not save output: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _print() async {
    if (widget.draft.primary.type != DocumentFileType.pdf) {
      _message('Printing is available for PDF output.');
      return;
    }
    try {
      await Printing.layoutPdf(
        onLayout: (_) async => widget.draft.primary.bytes,
      );
    } catch (error) {
      if (mounted) _message('Could not print output: $error');
    }
  }

  Future<void> _share() async {
    if (widget.draft.primary.type != DocumentFileType.pdf) {
      _message('Sharing is available for PDF output.');
      return;
    }
    try {
      await Printing.sharePdf(
        bytes: widget.draft.primary.bytes,
        filename: widget.draft.primary.name,
      );
    } catch (error) {
      if (mounted) _message('Could not share output: $error');
    }
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Widget _preview() {
    final part = widget.draft.primary;
    return switch (part.type) {
      DocumentFileType.pdf => PdfViewer.data(part.bytes, sourceName: part.name),
      DocumentFileType.image => Image.memory(part.bytes, fit: BoxFit.contain),
      DocumentFileType.docx ||
      DocumentFileType.xlsx ||
      DocumentFileType.pptx => _officePreview(part),
      DocumentFileType.unknown when part.name.toLowerCase().endsWith('.txt') =>
        SelectableText(utf8.decode(part.bytes, allowMalformed: true)),
      _ => _archivePreview(),
    };
  }

  Widget _officePreview(ToolOutputPart part) {
    try {
      final package = OoxmlPackage.open(part.bytes);
      final text = switch (part.type) {
        DocumentFileType.docx => DocxDocument(package).plainText,
        DocumentFileType.xlsx => _spreadsheetText(SpreadsheetDocument(package)),
        DocumentFileType.pptx => PresentationDocument(
          package,
        ).slideTexts.join('\n\n'),
        _ => '',
      };
      return SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: SelectableText(
          text.isEmpty ? 'The output contains no previewable text.' : text,
        ),
      );
    } catch (error) {
      return Center(child: Text('Could not preview output: $error'));
    }
  }

  String _spreadsheetText(SpreadsheetDocument document) {
    final rows = <String>[];
    for (var row = 1; row <= 20; row++) {
      final values = <String>[];
      for (var column = 0; column < 12; column++) {
        final address = '${String.fromCharCode(65 + column)}$row';
        final value = document.readCell(address).value;
        if (value != null && value.isNotEmpty) values.add(value);
      }
      if (values.isNotEmpty) rows.add(values.join('    '));
    }
    return rows.join('\n');
  }

  Widget _archivePreview() => ListView(
    padding: const EdgeInsets.all(AppSpacing.lg),
    children: [
      const Icon(Icons.archive_outlined, size: 80),
      const SizedBox(height: AppSpacing.md),
      Text(widget.draft.primary.name, textAlign: TextAlign.center),
      const SizedBox(height: AppSpacing.md),
      for (final part in widget.draft.parts)
        ListTile(
          leading: const Icon(Icons.insert_drive_file_outlined),
          title: Text(part.name),
          subtitle: Text('${part.bytes.length} bytes'),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final primary = widget.draft.primary;
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).uiPreviewOutput),
        leading: BackButton(onPressed: () => context.pop()),
      ),
      body: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.preview_outlined),
            title: Text(primary.name),
            subtitle: Text(
              widget.draft.parts.length == 1
                  ? '${primary.bytes.length} bytes'
                  : '${widget.draft.parts.length} output files',
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.sm),
              child: _preview(),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: _saving || _saved ? null : _saveLocally,
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined),
                    label: Text(_saved ? 'Saved' : l10n.save),
                  ),
                  if (primary.type == DocumentFileType.pdf)
                    OutlinedButton.icon(
                      onPressed: _print,
                      icon: const Icon(Icons.print_outlined),
                      label: Text(l10n.printTool),
                    ),
                  if (primary.type == DocumentFileType.pdf)
                    OutlinedButton.icon(
                      onPressed: _share,
                      icon: const Icon(Icons.ios_share_outlined),
                      label: Text(l10n.shareTool),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
