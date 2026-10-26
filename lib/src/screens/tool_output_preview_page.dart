import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:pdfrx/pdfrx.dart';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';

import '../l10n/app_localizations.dart';
import '../services/document_handoff.dart';
import '../services/tool_output_store.dart';
import '../services/word_print_service.dart';
import 'tool_success_widgets.dart';
import 'word_print_sheet.dart';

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
  bool _previewFailureAnnounced = false;
  int _selectedOutput = 0;
  List<FileItem> _savedItems = const [];

  ToolOutputPart get _selected => widget.draft.parts[_selectedOutput];

  bool get _selectedIsSaved => _savedItems.length > _selectedOutput;

  bool get _canOpen => _selected.type != DocumentFileType.unknown;

  Future<FileItem?> _saveLocally() async {
    if (_saving) return null;
    if (_selectedIsSaved) return _savedItems[_selectedOutput];
    setState(() => _saving = true);
    try {
      final saved = await widget.outputStore.save(widget.draft.parts);
      if (!mounted) return null;
      setState(() => _savedItems = saved);
      return saved[_selectedOutput];
    } catch (_) {
      if (mounted) {
        _message(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
      return null;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openSelected({String? mode}) async {
    if (!_canOpen) {
      _message(AppLocalizations.of(context).unsupportedMessage);
      return;
    }
    final item = await _saveLocally();
    if (!mounted || item == null) return;
    final location = mode == null ? '/editor' : '/editor?mode=$mode';
    await context.push(location, extra: item);
  }

  Future<void> _print() async {
    if (_selected.type != DocumentFileType.pdf) {
      _message(AppLocalizations.of(context).unsupportedMessage);
      return;
    }
    try {
      final bytes = await _selected.readBytes();
      if (!mounted) return;
      await WordPrintSheet.show(
        context,
        pdf: bytes,
        name: _selected.name,
        service: const WordPrintService(),
      );
    } catch (_) {
      if (mounted) {
        _message(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  Future<void> _share() async {
    try {
      final bytes = await _selected.readBytes();
      if (!mounted) return;
      await DocumentHandoff.share(context, bytes, _selected.name);
    } catch (_) {
      if (mounted) {
        _message(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  void _message(
    String value, {
    AppAnnouncementKind kind = AppAnnouncementKind.info,
  }) {
    AppAnnouncementBar.show(context, message: value, kind: kind);
  }

  void _announcePreviewFailure() {
    if (_previewFailureAnnounced) return;
    _previewFailureAnnounced = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _message(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    });
  }

  List<ToolSuccessAction> _actions(AppLocalizations l) {
    final actions = <ToolSuccessAction>[];
    if (_selected.type == DocumentFileType.pdf) {
      actions.addAll([
        ToolSuccessAction(
          label: l.annotate,
          action: 'annotate',
          onTap: () => _openSelected(mode: 'Annotate'),
        ),
        ToolSuccessAction(
          label: l.sign,
          action: 'sign',
          onTap: () => _openSelected(mode: 'Sign'),
        ),
        if (_selected.previewPassword == null)
          ToolSuccessAction(
            label: l.printTool,
            action: 'print',
            onTap: () => _print(),
          ),
        ToolSuccessAction(
          label: l.shareTool,
          action: 'share',
          onTap: () => _share(),
        ),
      ]);
    } else {
      actions.add(
        ToolSuccessAction(
          label: l.shareTool,
          action: 'share',
          onTap: () => _share(),
        ),
      );
    }
    if (_selectedIsSaved) {
      actions.add(
        ToolSuccessAction(
          label: l.home,
          action: 'home',
          onTap: () => context.go('/home'),
        ),
      );
    }
    return actions;
  }

  Widget _thumbnail(ToolOutputPart part) {
    final child = switch (part.type) {
      DocumentFileType.image =>
        part.stagedFile == null
            ? Image.memory(part.bytes!, fit: BoxFit.cover)
            : Image.file(part.stagedFile!, fit: BoxFit.cover),
      DocumentFileType.pdf => const Image(
        image: AssetImage('assets/images/conversion_result_preview.png'),
        fit: BoxFit.cover,
      ),
      DocumentFileType.docx => const AppIconifyMaterial(
        Icons.description_outlined,
        size: 34,
        color: Color(0xFF2588F8),
      ),
      DocumentFileType.xlsx => const AppIconifyMaterial(
        Icons.table_chart_outlined,
        size: 34,
        color: Color(0xFF16B364),
      ),
      DocumentFileType.pptx => const AppIconifyMaterial(
        Icons.slideshow_outlined,
        size: 34,
        color: Color(0xFFEF6C32),
      ),
      _ => const AppIconifyMaterial(
        Icons.archive_outlined,
        size: 34,
        color: Color(0xFFF59E0B),
      ),
    };
    return ToolSuccessPreview(child: Center(child: child));
  }

  Widget _outputPicker() {
    if (widget.draft.parts.length == 1) return const SizedBox.shrink();
    return DropdownButton<int>(
      isExpanded: true,
      value: _selectedOutput,
      items: [
        for (var index = 0; index < widget.draft.parts.length; index++)
          DropdownMenuItem(
            value: index,
            child: Text(
              widget.draft.parts[index].name,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (index) {
        if (index != null) {
          setState(() {
            _selectedOutput = index;
            _previewFailureAnnounced = false;
          });
        }
      },
    );
  }

  Widget _detailsPreview() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        AppLocalizations.of(context).uiPreviewOutput,
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: AppSpacing.sm),
      Card(
        clipBehavior: Clip.antiAlias,
        margin: EdgeInsets.zero,
        child: SizedBox(height: 320, child: _preview()),
      ),
    ],
  );

  Widget _preview() {
    final part = _selected;
    return switch (part.type) {
      DocumentFileType.pdf => PdfViewer.data(
        part.bytes!,
        key: ValueKey(part),
        sourceName: part.name,
        passwordProvider: part.previewPassword == null
            ? null
            : () => part.previewPassword,
        params: PdfViewerParams(
          errorBannerBuilder: (context, error, stackTrace, documentRef) =>
              Builder(
                builder: (context) {
                  _announcePreviewFailure();
                  return Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Text(AppLocalizations.of(context).actionFailed),
                    ),
                  );
                },
              ),
        ),
      ),
      DocumentFileType.image =>
        part.stagedFile == null
            ? Image.memory(part.bytes!, fit: BoxFit.contain)
            : Image.file(part.stagedFile!, fit: BoxFit.contain),
      DocumentFileType.docx ||
      DocumentFileType.xlsx ||
      DocumentFileType.pptx => _officePreview(part),
      DocumentFileType.unknown when part.name.toLowerCase().endsWith('.txt') =>
        SelectableText(utf8.decode(part.bytes!, allowMalformed: true)),
      _ => _archivePreview(),
    };
  }

  Widget _officePreview(ToolOutputPart part) {
    try {
      final package = OoxmlPackage.open(part.bytes!);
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
    } catch (_) {
      _announcePreviewFailure();
      return Center(child: Text(AppLocalizations.of(context).actionFailed));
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
          subtitle: Text('${part.bytes?.lengthInBytes ?? 0} bytes'),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final saved = _selectedIsSaved;
    final primaryCanOpen = saved && _canOpen;
    final primaryLabel = primaryCanOpen
        ? l10n.open
        : saved
        ? l10n.savedLocally
        : l10n.save;
    final primaryAction = saved
        ? (primaryCanOpen ? () => _openSelected() : null)
        : () => _saveLocally();

    return ToolSuccessLayout(
      successTitle: widget.draft.conversion
          ? l10n.conversionSuccess
          : l10n.actionSucceeded,
      fileName: _selected.name,
      preview: _thumbnail(_selected),
      primaryLabel: primaryLabel,
      primaryAction: primaryAction,
      primaryBusy: _saving,
      sectionTitle: _selected.type == DocumentFileType.pdf
          ? l10n.pdfTools
          : l10n.otherTools,
      outputPicker: widget.draft.parts.length > 1 ? _outputPicker() : null,
      actions: _actions(l10n),
      details: _detailsPreview(),
      onClose: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/home');
        }
      },
    );
  }
}
