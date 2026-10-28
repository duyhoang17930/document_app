import 'dart:convert';
import 'dart:typed_data';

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

typedef ToolOutputHandoff = Future<void> Function(Uint8List bytes, String name);

class ToolOutputPreviewPage extends StatefulWidget {
  const ToolOutputPreviewPage({
    required this.draft,
    this.outputStore = const LocalToolOutputStore(),
    this.printOutput,
    this.shareOutput,
    super.key,
  });

  final ToolOutputDraft draft;
  final LocalToolOutputStore outputStore;
  final ToolOutputHandoff? printOutput;
  final ToolOutputHandoff? shareOutput;

  @override
  State<ToolOutputPreviewPage> createState() => _ToolOutputPreviewPageState();
}

class _ToolOutputPreviewPageState extends State<ToolOutputPreviewPage> {
  bool _saving = false;
  bool _previewFailureAnnounced = false;
  int _selectedOutput = 0;
  List<FileItem> _savedItems = const [];
  FileItem? _resolvedItem;
  Uint8List? _resolvedBytes;
  Object? _resolvedError;
  bool _resolvingSavedOutput = false;
  int _resolveGeneration = 0;
  int _previewRevision = 0;

  ToolOutputPart get _selected => widget.draft.parts[_selectedOutput];

  bool get _selectedIsSaved => _savedItems.length > _selectedOutput;

  String get _selectedName => _selectedIsSaved
      ? (_resolvedItem ?? _savedItems[_selectedOutput]).name
      : _selected.name;

  bool get _canOpen => _selected.type != DocumentFileType.unknown;

  @override
  void initState() {
    super.initState();
    widget.outputStore.changeListenable?.addListener(_onStoreChanged);
  }

  @override
  void didUpdateWidget(covariant ToolOutputPreviewPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.outputStore.changeListenable !=
        widget.outputStore.changeListenable) {
      oldWidget.outputStore.changeListenable?.removeListener(_onStoreChanged);
      widget.outputStore.changeListenable?.addListener(_onStoreChanged);
    }
    if (oldWidget.draft != widget.draft) {
      _resolveGeneration++;
      _selectedOutput = 0;
      _savedItems = const [];
      _resolvedItem = null;
      _resolvedBytes = null;
      _resolvedError = null;
      _resolvingSavedOutput = false;
      _refreshSelectedSavedOutput();
    }
  }

  @override
  void dispose() {
    widget.outputStore.changeListenable?.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (_selectedIsSaved) _refreshSelectedSavedOutput();
  }

  Future<void> _refreshSelectedSavedOutput() async {
    if (!_selectedIsSaved) return;
    final selectedIndex = _selectedOutput;
    final identity = _savedItems[selectedIndex];
    final generation = ++_resolveGeneration;
    if (mounted) {
      setState(() {
        _resolvingSavedOutput = true;
        _resolvedError = null;
      });
    }
    try {
      final result = await widget.outputStore.resolveSaved(identity);
      if (!mounted ||
          generation != _resolveGeneration ||
          selectedIndex != _selectedOutput) {
        return;
      }
      setState(() {
        _resolvedItem = result.item;
        _resolvedBytes = result.bytes;
        _resolvedError = null;
        _resolvingSavedOutput = false;
        _previewRevision++;
      });
    } on Object catch (error) {
      if (!mounted ||
          generation != _resolveGeneration ||
          selectedIndex != _selectedOutput) {
        return;
      }
      setState(() {
        _resolvedItem = null;
        _resolvedBytes = null;
        _resolvedError = error;
        _resolvingSavedOutput = false;
        _previewRevision++;
      });
    }
  }

  Future<({Uint8List bytes, String name})> _readSelectedForAction() async {
    final selectedIndex = _selectedOutput;
    final part = _selected;
    if (_selectedIsSaved) {
      final generation = ++_resolveGeneration;
      final result = await widget.outputStore.resolveSaved(
        _savedItems[selectedIndex],
      );
      if (mounted &&
          selectedIndex == _selectedOutput &&
          generation == _resolveGeneration) {
        setState(() {
          _resolvedItem = result.item;
          _resolvedBytes = result.bytes;
          _resolvedError = null;
          _resolvingSavedOutput = false;
          _previewRevision++;
        });
      }
      return (bytes: result.bytes, name: result.item.name);
    }
    return (bytes: await part.readBytes(), name: part.name);
  }

  Future<FileItem?> _saveLocally() async {
    if (_saving) return null;
    if (_selectedIsSaved) {
      try {
        final latest = await widget.outputStore.resolveSaved(
          _savedItems[_selectedOutput],
        );
        if (mounted) {
          setState(() {
            _resolvedItem = latest.item;
            _resolvedBytes = latest.bytes;
            _resolvedError = null;
            _previewRevision++;
          });
        }
        return latest.item;
      } on Object {
        if (mounted) {
          _message(
            AppLocalizations.of(context).actionFailed,
            kind: AppAnnouncementKind.error,
          );
        }
        return null;
      }
    }
    setState(() => _saving = true);
    try {
      final saved = await widget.outputStore.save(widget.draft.parts);
      if (!mounted) return null;
      setState(() => _savedItems = saved);
      await _refreshSelectedSavedOutput();
      return _resolvedItem;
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
    if (mounted && _selectedIsSaved) await _refreshSelectedSavedOutput();
  }

  Future<void> _print() async {
    if (_selected.type != DocumentFileType.pdf) {
      _message(AppLocalizations.of(context).unsupportedMessage);
      return;
    }
    try {
      final output = await _readSelectedForAction();
      if (!mounted) return;
      final handler = widget.printOutput;
      if (handler != null) {
        await handler(output.bytes, output.name);
      } else {
        await WordPrintSheet.show(
          context,
          pdf: output.bytes,
          name: output.name,
          service: const WordPrintService(),
        );
      }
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
      final output = await _readSelectedForAction();
      if (!mounted) return;
      final handler = widget.shareOutput;
      if (handler != null) {
        await handler(output.bytes, output.name);
      } else {
        await DocumentHandoff.share(context, output.bytes, output.name);
      }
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
    if (part.type == DocumentFileType.image && _selectedIsSaved) {
      if (_resolvingSavedOutput) {
        return const ToolSuccessPreview(
          child: Center(
            child: SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          ),
        );
      }
      if (_resolvedBytes == null) {
        return const ToolSuccessPreview(
          child: Center(child: Icon(Icons.broken_image_outlined)),
        );
      }
      return ToolSuccessPreview(
        child: Image.memory(_resolvedBytes!, fit: BoxFit.cover),
      );
    }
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
            _resolvedItem = null;
            _resolvedBytes = null;
            _resolvedError = null;
          });
          if (_selectedIsSaved) _refreshSelectedSavedOutput();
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
        key: ValueKey('output-preview-$_previewRevision'),
        clipBehavior: Clip.antiAlias,
        margin: EdgeInsets.zero,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: Theme.of(context)
                .colorScheme
                .outlineVariant
                .withValues(alpha: 0.7),
          ),
        ),
        color: Theme.of(context).colorScheme.brightness == Brightness.light
            ? const Color(0xFFF8F8FC)
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        child: SizedBox(
          height: 360,
          width: double.infinity,
          child: _preview(),
        ),
      ),
    ],
  );

  Widget _preview() {
    final part = _selected;
    if (_selectedIsSaved && _resolvingSavedOutput) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_selectedIsSaved &&
        (_resolvedError != null || _resolvedBytes == null)) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Text(AppLocalizations.of(context).actionFailed),
        ),
      );
    }
    final bytes = _selectedIsSaved ? _resolvedBytes : part.bytes;
    final name = _selectedName;
    return switch (part.type) {
      DocumentFileType.pdf => PdfViewer.data(
        bytes!,
        key: ValueKey('pdf-output-$_previewRevision'),
        sourceName: name,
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
        _selectedIsSaved || part.stagedFile == null
            ? Image.memory(bytes!, fit: BoxFit.contain)
            : Image.file(part.stagedFile!, fit: BoxFit.contain),
      DocumentFileType.docx ||
      DocumentFileType.xlsx ||
      DocumentFileType.pptx => _officePreview(part, bytes!),
      DocumentFileType.unknown when name.toLowerCase().endsWith('.txt') =>
        SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: SelectableText(
            bytes == null ? '' : utf8.decode(bytes, allowMalformed: true),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              height: 1.5,
            ),
          ),
        ),
      _ => _archivePreview(),
    };
  }

  Widget _officePreview(ToolOutputPart part, Uint8List bytes) {
    try {
      final package = OoxmlPackage.open(bytes);
      final text = switch (part.type) {
        DocumentFileType.docx => DocxDocument(package).plainText,
        DocumentFileType.xlsx => _spreadsheetText(SpreadsheetDocument(package)),
        DocumentFileType.pptx => PresentationDocument(
          package,
        ).slideTexts.join('\n\n'),
        _ => '',
      };
      return SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: SelectableText(
          text.isEmpty ? 'The output contains no previewable text.' : text,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            height: 1.5,
          ),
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
      Text(_selectedName, textAlign: TextAlign.center),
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
      fileName: _selectedName,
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
