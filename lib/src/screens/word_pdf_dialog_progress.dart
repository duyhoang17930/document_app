import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/word_pdf/word_pdf_progress.dart';

class WordPdfDialogProgress extends StatelessWidget {
  const WordPdfDialogProgress({
    super.key,
    required this.progress,
    required this.strings,
    required this.onCancel,
  });
  final WordPdfProgress progress;
  final AppLocalizations strings;
  final VoidCallback onCancel;
  @override
  Widget build(BuildContext context) {
    final l = strings;
    final theme = Theme.of(context), colors = theme.colorScheme;
    final blue = theme.brightness == Brightness.dark
        ? colors.primary
        : const Color(0xFF1D4ED8);
    final cancelling = progress.stage == WordPdfStage.cancelling;
    final stage = switch (progress.stage) {
      WordPdfStage.preparing => l.wordPdfPreparing,
      WordPdfStage.rendering => l.wordPdfRendering,
      WordPdfStage.validating => l.wordPdfValidating,
      WordPdfStage.saving => l.wordPdfSaving,
      WordPdfStage.completed => l.wordPdfCompleted,
      WordPdfStage.cancelling => l.wordPdfCancelling,
      WordPdfStage.cancelled => l.wordPdfCancelled,
      WordPdfStage.failed => l.wordPdfFailedTitle,
    };
    final fraction = progress.fraction;
    final pageLabel = fraction == null
        ? null
        : l.wordPdfPagesProcessed(
            progress.completedPages,
            progress.totalPages!,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Semantics(
                liveRegion: true,
                label: stage,
                child: ExcludeSemantics(
                  child: Text(
                    stage,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ),
            ),
            if (fraction != null) ...[
              const SizedBox(width: 12),
              Text(
                l.wordPdfPercent((fraction * 100).round()),
                style: theme.textTheme.bodyMedium?.copyWith(color: blue),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        LinearProgressIndicator(
          semanticsLabel: l.wordPdfProgressLabel,
          // Flutter's progressBar semantics require a numeric range value.
          // Page counts remain readable in the description below the bar.
          // Keep the machine-readable value numeric. Flutter otherwise
          // appends a percent sign, which makes screen-reader values less
          // consistent with the page count progress contract.
          semanticsValue: fraction == null
              ? stage
              : '${(fraction * 100).round()}',
          value: fraction,
          minHeight: 7,
          borderRadius: BorderRadius.circular(8),
          color: blue,
          backgroundColor: colors.surfaceContainerHighest,
        ),
        const SizedBox(height: 8),
        if (pageLabel != null || cancelling)
          Text(
            cancelling ? l.wordPdfCancelPending : pageLabel!,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        const SizedBox(height: 24),
        OutlinedButton(
          onPressed: cancelling ? null : onCancel,
          style: OutlinedButton.styleFrom(
            foregroundColor: colors.onSurface,
            minimumSize: const Size.fromHeight(48),
            side: BorderSide(color: blue.withValues(alpha: .18)),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(
            cancelling ? l.wordPdfCancelling : l.wordPdfCancelAction,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}
