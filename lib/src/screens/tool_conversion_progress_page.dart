import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';

/// Full-screen progress treatment for conversions launched from the Tools
/// picker. The picker owns the work and supplies its current stage/page count.
class ToolConversionProgressPage extends StatelessWidget {
  const ToolConversionProgressPage({
    super.key,
    required this.title,
    required this.fileName,
    required this.asset,
    required this.progressLabel,
    required this.completed,
    required this.total,
    required this.cancelling,
    required this.onCancel,
    required this.strings,
  });

  final String title;
  final String fileName;
  final String asset;
  final String progressLabel;
  final int? completed;
  final int? total;
  final bool cancelling;
  final VoidCallback onCancel;
  final AppLocalizations strings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fraction = total != null && total! > 0 && completed != null
        ? completed! / total!
        : null;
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
                    child: Image.asset(
                      asset,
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
                  Text(
                    progressLabel,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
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
                  if (total != null && total! > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        cancelling
                            ? strings.wordPdfCancelPending
                            : strings.wordPdfPagesProcessed(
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
                      cancelling ? strings.wordPdfCancelling : strings.cancel,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
