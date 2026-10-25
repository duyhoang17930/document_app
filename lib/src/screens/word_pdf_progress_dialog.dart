import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
import '../l10n/app_localizations.dart';
import '../l10n/word_localizations.dart';
import 'package:document_app/engines/docx/src/persistence/word_snapshot_builder.dart';
import '../services/word_pdf/word_pdf_progress.dart';
import '../services/word_pdf/word_pdf_task.dart';
import 'word_pdf_dialog_progress.dart';

class WordPdfProgressDialog<T> extends StatelessWidget {
  const WordPdfProgressDialog({
    super.key,
    required this.fileName,
    required this.task,
    required this.onClose,
    this.title,
    this.detail,
  });
  final String? title, detail;
  final String fileName;
  final WordPdfTask<T> task;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context);
    final l =
        Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        lookupAppLocalizations(
          Locale(locale?.languageCode == 'vi' ? 'vi' : 'en'),
        );
    final theme = Theme.of(context), colors = theme.colorScheme;
    final blue = theme.brightness == Brightness.dark
        ? colors.primary
        : const Color(0xFF1D4ED8);
    return ValueListenableBuilder<WordPdfProgress>(
      valueListenable: task,
      builder: (context, progress, _) {
        final failed = progress.stage == WordPdfStage.failed;
        final cancelling = progress.stage == WordPdfStage.cancelling;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              failed ? onClose() : task.cancel();
            }
          },
          child: Dialog(
            backgroundColor: theme.brightness == Brightness.light
                ? colors.surfaceContainerLowest
                : colors.surface,
            surfaceTintColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 16,
            ),
            constraints: const BoxConstraints(maxWidth: 360),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ExcludeSemantics(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _DocumentSymbol(
                          label: 'W',
                          color: blue,
                          background: theme.brightness == Brightness.dark
                              ? colors.primaryContainer
                              : const Color(0xFFE8F0FF),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          child: Icon(
                            Icons.arrow_forward,
                            size: 18,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        _DocumentSymbol(
                          label: 'PDF',
                          color: colors.error,
                          background: theme.brightness == Brightness.dark
                              ? colors.errorContainer
                              : const Color(0xFFFFEEEE),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    l.reviewPdfPolicy,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    failed
                        ? l.wordPdfFailedTitle
                        : cancelling
                        ? l.wordPdfCancelling
                        : title ?? l.wordPdfTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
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
                  if (detail != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        detail!,
                        style: theme.textTheme.bodySmall,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  const SizedBox(height: 28),
                  if (failed) ...[
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        task.error is UnsupportedError
                            ? l.wordPdfUnavailable
                            : l.wordPdfFailed,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                    if (task.error case WordSnapshotFailure(:final phase))
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          WordLocalizations.of(
                            context,
                          ).wordSaveFailureCode(phase),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    const SizedBox(height: 24),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: onClose,
                          child: Text(l.close),
                        ),
                        FilledButton(
                          onPressed: task.start,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppTheme.actionBlue,
                            foregroundColor: Colors.white,
                          ),
                          child: Text(l.retry),
                        ),
                      ],
                    ),
                  ] else
                    WordPdfDialogProgress(
                      progress: progress,
                      strings: l,
                      onCancel: task.cancel,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _DocumentSymbol extends StatelessWidget {
  const _DocumentSymbol({
    required this.label,
    required this.color,
    required this.background,
  });
  final String label;
  final Color color, background;
  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 52,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontSize: label == 'W' ? 26 : 13),
    ),
  );
}
