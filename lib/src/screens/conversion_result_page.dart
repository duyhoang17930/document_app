import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:printing/printing.dart';

import '../l10n/app_localizations.dart';
import '../services/document_handoff.dart';
import '../services/document_printing.dart';
import '../services/offline_document_tool_service.dart';
import 'app_pages.dart';
import 'pdf_word_strings.dart';
import 'tool_success_widgets.dart';

class ConversionResultPage extends StatefulWidget {
  const ConversionResultPage({
    required this.item,
    this.warnings = const [],
    super.key,
  });

  final FileItem item;
  final List<String> warnings;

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
        await printPdfBytes(bytes, name: '${widget.item.name}.pdf');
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

  Widget? _warnings(BuildContext context) {
    if (widget.warnings.isEmpty) return null;
    final strings = PdfWordStrings(context);
    return AppSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.limits,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final warning in widget.warnings)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Text('\u2022 ${strings.warning(warning)}'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final item = widget.item;

    return ToolSuccessLayout(
      successTitle: l.conversionSuccess,
      fileName: item.name,
      preview: const ToolSuccessPreview(
        child: Image(
          image: AssetImage('assets/images/conversion_result_preview.png'),
          fit: BoxFit.cover,
        ),
      ),
      notice: _warnings(context),
      primaryLabel: l.open,
      primaryAction: item.type == DocumentFileType.unknown
          ? null
          : () => context.push('/editor', extra: item),
      sectionTitle: l.pdfTools,
      onClose: () => context.go('/tools'),
      primaryBusy: _busy,
      actions: [
        ToolSuccessAction(
          label: l.annotate,
          action: 'annotate',
          enabled: !_busy,
          onTap: () => _edit('annotate', l.annotate),
        ),
        ToolSuccessAction(
          label: l.sign,
          action: 'sign',
          enabled: !_busy,
          onTap: () => _edit('sign', l.sign),
        ),
        ToolSuccessAction(
          label: l.printTool,
          action: 'print',
          enabled: !_busy,
          onTap: () => _output(false),
        ),
        ToolSuccessAction(
          label: l.shareTool,
          action: 'share',
          enabled: !_busy,
          onTap: () => _output(true),
        ),
        ToolSuccessAction(
          label: l.home,
          action: 'home',
          enabled: !_busy,
          onTap: () => context.go('/home'),
        ),
      ],
    );
  }
}
