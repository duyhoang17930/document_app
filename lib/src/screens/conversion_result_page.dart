import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import '../l10n/app_localizations.dart';
import '../services/offline_document_tool_service.dart';
import '../services/document_handoff.dart';
import 'app_pages.dart';

class ConversionResultPage extends StatefulWidget {
  const ConversionResultPage({required this.item, super.key});
  final FileItem item;
  @override
  State<ConversionResultPage> createState() => _ConversionResultPageState();
}

class _ConversionResultPageState extends State<ConversionResultPage> {
  bool _busy = false;
  Future<void> _output(bool share, {bool download = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final bytes = await const OfflineDocumentToolService().printablePdf(
        widget.item,
      );
      if (!mounted) return;
      if (download) {
        await DocumentHandoff.export(bytes, widget.item.name);
      } else if (share) {
        await Printing.sharePdf(
          bytes: bytes,
          filename:
              '${widget.item.name.replaceFirst(RegExp(r'\.[^.]+$'), '')}.pdf',
        );
      } else {
        await Printing.layoutPdf(onLayout: (_) async => bytes);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(AppLocalizations.of(context).actionFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _edit(String action, String label) => context.push(
    '/tool-input',
    extra: ToolInputArgs(
      action: action,
      label: label,
      initialFile: widget.item,
    ),
  );
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final item = widget.item;
    final isPdf = item.type == DocumentFileType.pdf;
    final supported = item.type != DocumentFileType.unknown;
    final type = switch (item.type) {
      DocumentFileType.docx => DocumentSemanticColor.word,
      DocumentFileType.xlsx => DocumentSemanticColor.sheet,
      DocumentFileType.pptx => DocumentSemanticColor.slide,
      DocumentFileType.pdf => DocumentSemanticColor.pdf,
      DocumentFileType.image => DocumentSemanticColor.image,
      _ => DocumentSemanticColor.unknown,
    };
    return Scaffold(
      appBar: AppBar(
        title: Text(l.conversionComplete),
        leading: IconButton(
          tooltip: l.close,
          onPressed: () => context.go('/tools'),
          icon: const AppIconifyMaterial(Icons.close),
        ),
      ),
      body: AppGradientBackground(
        child: ListView(
          padding: AppLayout.pagePadding,
          children: [
            AppStatusView(
              status: UiLoadStatus.empty,
              title: l.actionSucceeded,
              message: l.conversionComplete,
            ),
            AppSurface(
              child: Column(
                children: [
                  DocumentTypeBadge(
                    type: type,
                    size: 64,
                    label: item.type.name.toUpperCase(),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    item.name,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton(
                    onPressed: supported
                        ? () => context.push('/editor', extra: item)
                        : null,
                    child: Text(l.open),
                  ),
                  if (!supported) Text(l.unsupportedMessage),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_busy) const LinearProgressIndicator(),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                if (isPdf) ...[
                  OutlinedButton.icon(
                    onPressed: () => _edit('annotate', l.annotate),
                    icon: const AppIconifyMaterial(Icons.edit_note),
                    label: Text(l.annotate),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _edit('sign', l.sign),
                    icon: const AppIconifyMaterial(Icons.draw),
                    label: Text(l.sign),
                  ),
                ],
                if (isPdf)
                  OutlinedButton.icon(
                    onPressed: !_busy
                        ? () => _output(false, download: true)
                        : null,
                    icon: const AppIconifyMaterial(Icons.download_outlined),
                    label: Text(l.wordPdfDownload),
                  ),
                OutlinedButton.icon(
                  onPressed: !_busy && supported ? () => _output(false) : null,
                  icon: const AppIconifyMaterial(Icons.print),
                  label: Text(l.printTool),
                ),
                OutlinedButton.icon(
                  onPressed: !_busy && supported ? () => _output(true) : null,
                  icon: const AppIconifyMaterial(Icons.ios_share),
                  label: Text(l.shareTool),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
