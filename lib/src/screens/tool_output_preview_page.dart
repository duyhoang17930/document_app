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
import '../services/document_handoff.dart';

class ToolOutputPreviewPage extends StatefulWidget {
  const ToolOutputPreviewPage({
    required this.draft,
    this.outputStore = const LocalToolOutputStore(),
    super.key,
  });

  final ToolOutputDraft draft;
  final LocalToolOutputStore outputStore;

  @override
  State<ToolOutputPreviewPage> createState() => _ToolOutputPreviewPageState();
}

class _ToolOutputPreviewPageState extends State<ToolOutputPreviewPage> {
  bool _saving = false;
  bool _saved = false;
  int _selectedOutput = 0;
  ToolOutputPart get _selected => widget.draft.parts[_selectedOutput];

  Future<void> _saveLocally() async {
    if (_saving || _saved) return;
    setState(() => _saving = true);
    try {
      await widget.outputStore.save(widget.draft.parts);
      if (mounted) {
        setState(() => _saved = true);
      }
    } catch (error) {
      if (mounted) _message('Could not save output: $error');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _print() async {
    if (_selected.type != DocumentFileType.pdf) {
      _message('Printing is available for PDF output.');
      return;
    }
    try {
      await Printing.layoutPdf(onLayout: (_) async => _selected.bytes);
    } catch (error) {
      if (mounted) _message('Could not print output: $error');
    }
  }

  Future<void> _share() async {
    try {
      await DocumentHandoff.share(context, _selected.bytes, _selected.name);
    } catch (error) {
      if (mounted) _message('Could not share output: $error');
    }
  }

  void _message(String value) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Widget _preview() {
    final part = _selected;
    return switch (part.type) {
      DocumentFileType.pdf => PdfViewer.data(
        part.bytes,
        key: ValueKey(part),
        sourceName: part.name,
        passwordProvider: part.previewPassword == null
            ? null
            : () => part.previewPassword,
        params: PdfViewerParams(
          errorBannerBuilder: (context, error, stackTrace, documentRef) =>
              Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Text(AppLocalizations.of(context).actionFailed),
                ),
              ),
        ),
      ),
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
      const AppIconifyMaterial(Icons.archive_outlined, size: 80),
      const SizedBox(height: AppSpacing.md),
      Text(_selected.name, textAlign: TextAlign.center),
      const SizedBox(height: AppSpacing.md),
      for (final part in widget.draft.parts)
        ListTile(
          leading: const AppIconifyMaterial(Icons.insert_drive_file_outlined),
          title: Text(part.name),
          subtitle: Text('${part.bytes.length} bytes'),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final primary = _selected;
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).uiPreviewOutput),
        leading: BackButton(
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/home');
            }
          },
        ),
      ),
      body: Column(
        children: [
          ListTile(
            leading: const AppIconifyMaterial(Icons.preview_outlined),
            title: Text(primary.name),
            subtitle: Text(
              widget.draft.parts.length == 1
                  ? '${primary.bytes.length} bytes'
                  : '${widget.draft.parts.length} output files',
            ),
          ),
          if (widget.draft.parts.length > 1)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: DropdownButton<int>(
                isExpanded: true,
                value: _selectedOutput,
                items: [
                  for (
                    var index = 0;
                    index < widget.draft.parts.length;
                    index++
                  )
                    DropdownMenuItem(
                      value: index,
                      child: Text(
                        widget.draft.parts[index].name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (index) {
                  if (index != null) setState(() => _selectedOutput = index);
                },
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
                  if (_saved)
                    FilledButton.icon(
                      onPressed: () => context.go('/home'),
                      icon: const AppIconifyMaterial(Icons.home_outlined),
                      label: Text(l10n.home),
                    ),
                  FilledButton.icon(
                    onPressed: _saving || _saved ? null : _saveLocally,
                    icon: _saving
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const AppIconifyMaterial(Icons.save_outlined),
                    label: Text(_saved ? 'Saved' : l10n.save),
                  ),
                  if (primary.type == DocumentFileType.pdf &&
                      primary.previewPassword == null)
                    OutlinedButton.icon(
                      onPressed: _print,
                      icon: const AppIconifyMaterial(Icons.print_outlined),
                      label: Text(l10n.printTool),
                    ),
                  OutlinedButton.icon(
                    onPressed: _share,
                    icon: const AppIconifyMaterial(Icons.ios_share_outlined),
                    label: Text(l10n.shareTool),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      try {
                        await DocumentHandoff.export(
                          _selected.bytes,
                          _selected.name,
                        );
                      } catch (e) {
                        if (mounted) _message('Could not export: $e');
                      }
                    },
                    icon: const AppIconifyMaterial(Icons.save_alt),
                    label: const Text('Export file'),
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
