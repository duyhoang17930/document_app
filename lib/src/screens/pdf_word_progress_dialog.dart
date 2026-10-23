import 'dart:async';
import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
import '../services/pdf_word/pdf_word_model.dart';
import '../services/pdf_word/pdf_word_task.dart';
import 'pdf_word_strings.dart';

/// Keeps the dialog alive until native work/rollback settles after Cancel.
Future<T?> showPdfWordConversion<T>(
  BuildContext context,
  String name,
  PdfWordTask<T> task,
) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  late final DialogRoute<T> route;
  var closing = false;
  void close(T? result) {
    if (closing) return;
    closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted && route.isActive) {
        navigator.removeRoute(route, result);
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  route = DialogRoute<T>(
    context: context,
    animationStyle: AppMotion.dialog(context),
    barrierDismissible: false,
    builder: (context) => PdfWordProgressDialog(
      task: task,
      fileName: name,
      onClose: () => close(null),
    ),
  );
  void changed() {
    if (task.value.stage == PdfWordStage.completed) close(task.result);
    if (task.value.stage == PdfWordStage.cancelled) close(null);
  }

  task.onDisposed = () => close(null);
  task.addListener(changed);
  final future = navigator.push(route);
  unawaited(task.start());
  try {
    return await future;
  } finally {
    task.onDisposed = null;
    task.removeListener(changed);
  }
}

class PdfWordProgressDialog<T> extends StatelessWidget {
  const PdfWordProgressDialog({
    required this.task,
    required this.fileName,
    required this.onClose,
    super.key,
  });
  final PdfWordTask<T> task;
  final String fileName;
  final VoidCallback onClose;
  @override
  Widget build(BuildContext context) {
    final s = PdfWordStrings(context);
    return ValueListenableBuilder<PdfWordProgress>(
      valueListenable: task,
      builder: (context, p, _) {
        final failed = p.stage == PdfWordStage.failed,
            cancelling = p.stage == PdfWordStage.cancelling;
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final fraction = p.totalPages == null || p.totalPages == 0
            ? null
            : p.completedPages / p.totalPages!;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              if (failed) {
                onClose();
              } else {
                task.cancel();
              }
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
                        _PdfWordDocumentSymbol(
                          label: 'PDF',
                          color: colors.error,
                          background: theme.brightness == Brightness.dark
                              ? colors.errorContainer
                              : const Color(0xFFFFEEEE),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 18),
                          child: Icon(
                            Icons.arrow_forward,
                            size: 18,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        _PdfWordDocumentSymbol(
                          label: 'DOCX',
                          color: theme.brightness == Brightness.dark
                              ? colors.primary
                              : const Color(0xFF1D4ED8),
                          background: theme.brightness == Brightness.dark
                              ? colors.primaryContainer
                              : const Color(0xFFE8F0FF),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  Text(
                    s.policy,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    failed
                        ? s.stage(PdfWordStage.failed)
                        : cancelling
                        ? s.stage(PdfWordStage.cancelling)
                        : s.title,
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
                  if (failed) ...[
                    const SizedBox(height: 24),
                    Text(
                      s.failure(task.error),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 24),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: onClose,
                          child: Text(s.close),
                        ),
                        FilledButton(
                          onPressed: task.start,
                          child: Text(s.retry),
                        ),
                      ],
                    ),
                  ] else ...[
                    const SizedBox(height: 28),
                    Text(
                      s.stage(p.stage),
                      textAlign: TextAlign.left,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: cancelling ? null : fraction,
                      minHeight: 7,
                      borderRadius: BorderRadius.circular(8),
                      color: theme.brightness == Brightness.dark
                          ? colors.primary
                          : const Color(0xFF1D4ED8),
                      backgroundColor: colors.surfaceContainerHighest,
                    ),
                    if (p.totalPages != null && !cancelling)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          s.pages(p.completedPages, p.totalPages!),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    const SizedBox(height: 24),
                    OutlinedButton(
                      onPressed: cancelling ? null : task.cancel,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: colors.onSurface,
                        minimumSize: const Size.fromHeight(48),
                        side: BorderSide(color: colors.outlineVariant),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(s.cancel),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _PdfWordDocumentSymbol extends StatelessWidget {
  const _PdfWordDocumentSymbol({
    required this.label,
    required this.color,
    required this.background,
  });

  final String label;
  final Color color;
  final Color background;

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
      style: TextStyle(
        color: color,
        fontSize: label == 'PDF' ? 13 : 12,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
