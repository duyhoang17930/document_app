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
        AppAnnouncementBar.show(
          context,
          message: AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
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
    final scheme = Theme.of(context).colorScheme;
    final item = widget.item;
    final pageBackground = scheme.brightness == Brightness.light
        ? Colors.white
        : scheme.surface;

    return Scaffold(
      backgroundColor: pageBackground,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(
            24,
            4,
            24,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: l.close,
                onPressed: () => context.go('/tools'),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints.tightFor(
                  width: 32,
                  height: 32,
                ),
                icon: AppIconifyMaterial(
                  Icons.close,
                  size: 20,
                  color: scheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 28),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const _SuccessMark(),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.conversionSuccess,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: AppTypography.textFamily,
                      fontFamilyFallback: AppTypography.fallbackFamilies,
                      color: scheme.onSurface,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      height: 1.1,
                    ),
                  ),
                ),
              ],
            ),
            if (widget.warnings.isNotEmpty) ...[
              const SizedBox(height: 12),
              AppSurface(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      PdfWordStrings(context).limits,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    for (final warning in widget.warnings)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          '• ${PdfWordStrings(context).warning(warning)}',
                        ),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
            const Center(child: _ResultPreview()),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              child: Text(
                item.name,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: AppTypography.textFamily,
                  fontFamilyFallback: AppTypography.fallbackFamilies,
                  color: scheme.onSurface,
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  height: 1.18,
                ),
              ),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 48,
              child: FilledButton(
                onPressed: item.type == DocumentFileType.unknown
                    ? null
                    : () => context.push('/editor', extra: item),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF2588F8),
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: scheme.surfaceContainerHighest,
                  disabledForegroundColor: scheme.onSurfaceVariant,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontFamily: AppTypography.textFamily,
                    fontFamilyFallback: AppTypography.fallbackFamilies,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                child: Text(l.open),
              ),
            ),
            const SizedBox(height: 16),
            Divider(color: scheme.outlineVariant.withValues(alpha: .65)),
            const SizedBox(height: 14),
            Text(
              l.pdfTools,
              style: TextStyle(
                fontFamily: AppTypography.textFamily,
                fontFamilyFallback: AppTypography.fallbackFamilies,
                color: scheme.onSurface,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                height: 1.15,
              ),
            ),
            const SizedBox(height: 12),
            _PdfToolsGrid(
              busy: _busy,
              onAnnotate: () => _edit('annotate', l.annotate),
              onSign: () => _edit('sign', l.sign),
              onPrint: () => _output(false),
              onShare: () => _output(true),
              labels: (l.annotate, l.sign, l.printTool, l.shareTool),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuccessMark extends StatelessWidget {
  const _SuccessMark();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xFF16B364),
      shape: BoxShape.circle,
    ),
    child: const SizedBox(
      width: 16,
      height: 16,
      child: AppIconifyMaterial(Icons.check, size: 11, color: Colors.white),
    ),
  );
}

class _ResultPreview extends StatelessWidget {
  const _ResultPreview();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 58,
      height: 74,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        border: Border.all(color: scheme.outlineVariant),
        borderRadius: BorderRadius.circular(6),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: .08),
            blurRadius: 3,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Image.asset(
        'assets/images/conversion_result_preview.png',
        fit: BoxFit.cover,
      ),
    );
  }
}

class _PdfToolsGrid extends StatelessWidget {
  const _PdfToolsGrid({
    required this.busy,
    required this.onAnnotate,
    required this.onSign,
    required this.onPrint,
    required this.onShare,
    required this.labels,
  });

  final bool busy;
  final VoidCallback onAnnotate;
  final VoidCallback onSign;
  final VoidCallback onPrint;
  final VoidCallback onShare;
  final (String, String, String, String) labels;

  @override
  Widget build(BuildContext context) {
    final tools = [
      (labels.$1, 'annotate', onAnnotate),
      (labels.$2, 'sign', onSign),
      (labels.$3, 'print', onPrint),
      (labels.$4, 'share', onShare),
    ];
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: tools.length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: 1.35,
      ),
      itemBuilder: (context, index) {
        final tool = tools[index];
        return _PdfToolCard(
          label: tool.$1,
          action: tool.$2,
          enabled: !busy,
          onTap: tool.$3,
        );
      },
    );
  }
}

class _PdfToolCard extends StatelessWidget {
  const _PdfToolCard({
    required this.label,
    required this.action,
    required this.enabled,
    required this.onTap,
  });

  final String label;
  final String action;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: scheme.brightness == Brightness.light
                      ? const Color(0xFFF3F3F3)
                      : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SizedBox(
                  width: 42,
                  height: 36,
                  child: _ResultToolIcon(action: action),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppTypography.textFamily,
                  fontFamilyFallback: AppTypography.fallbackFamilies,
                  color: scheme.onSurface,
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  height: 1.15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultToolIcon extends StatelessWidget {
  const _ResultToolIcon({required this.action});

  final String action;

  @override
  Widget build(BuildContext context) {
    final asset = switch (action) {
      'annotate' => 'assets/icons/word_office_transparent/annotate.png',
      'sign' => 'assets/icons/word_office_transparent/sign.png',
      'print' => 'assets/icons/word_office_transparent/print.png',
      'share' => 'assets/icons/word_office_transparent/share.png',
      _ => null,
    };
    final icon = switch (action) {
      'annotate' => Icons.edit_note,
      'sign' => Icons.draw,
      'print' => Icons.print_outlined,
      'share' => Icons.ios_share_outlined,
      _ => Icons.build_outlined,
    };
    final color = switch (action) {
      'annotate' => const Color(0xFFEF4652),
      'sign' => const Color(0xFF7C3AED),
      'print' => const Color(0xFF2588F8),
      'share' => const Color(0xFF16B364),
      _ => Theme.of(context).colorScheme.primary,
    };
    if (asset == null) {
      return AppIconifyMaterial(icon, size: 29, color: color);
    }
    return Image.asset(
      asset,
      width: 32,
      height: 32,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) =>
          AppIconifyMaterial(icon, size: 29, color: color),
    );
  }
}
