import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import '../l10n/app_localizations.dart';

/// Shared full-screen progress treatment for conversions launched from Tools.
/// The center illustration stays the same across tools.
class ToolConversionProgressPage extends StatelessWidget {
  const ToolConversionProgressPage({
    super.key,
    required this.title,
    required this.fileName,
    required this.progressLabel,
    required this.completed,
    required this.total,
    required this.cancelling,
    required this.onCancel,
    required this.strings,
    this.pageCountLabel,
    this.failureMessage,
    this.failureDetail,
    this.cancellingLabel,
    this.onClose,
    this.onRetry,
  });

  final String title;
  final String fileName;
  final String progressLabel;
  final int? completed;
  final int? total;
  final bool cancelling;
  final VoidCallback onCancel;
  final AppLocalizations strings;
  final String? pageCountLabel;
  final String? failureMessage;
  final String? failureDetail;
  final String? cancellingLabel;
  final VoidCallback? onClose;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fraction = total != null && total! > 0 && completed != null
        ? completed! / total!
        : null;
    final failed = failureMessage != null;
    return Scaffold(
      backgroundColor: theme.brightness == Brightness.light
          ? const Color(0xFFF8F8F8)
          : colors.surface,
      body: SafeArea(
        child: Align(
          alignment: const Alignment(0, .14),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ExcludeSemantics(
                    child: SvgPicture.asset(
                      'assets/icons/word_editor/toolbar/convert-word-pdf.svg',
                      width: 220,
                      height: 220,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    fileName,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (failed) ...[
                    Text(
                      failureMessage!,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                    if (failureDetail != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        failureDetail!,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: onClose ?? onCancel,
                          child: Text(strings.close),
                        ),
                        if (onRetry != null)
                          FilledButton(
                            onPressed: onRetry,
                            child: Text(strings.retry),
                          ),
                      ],
                    ),
                  ] else ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        progressLabel,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: 230,
                      child: LinearProgressIndicator(
                        value: cancelling ? null : fraction,
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(8),
                        color: theme.brightness == Brightness.dark
                            ? colors.primary
                            : const Color(0xFF1D4ED8),
                        backgroundColor: colors.surfaceContainerHighest,
                      ),
                    ),
                    if (!cancelling &&
                        (pageCountLabel != null ||
                            (total != null && total! > 0)))
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          pageCountLabel ?? strings.wordPdfPagesProcessed(
                            completed ?? 0,
                            total!,
                          ),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    const SizedBox(height: 20),
                    OutlinedButton(
                      onPressed: cancelling ? null : onCancel,
                      child: Text(
                        cancelling
                            ? cancellingLabel ?? strings.wordPdfCancelling
                            : strings.cancel,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
