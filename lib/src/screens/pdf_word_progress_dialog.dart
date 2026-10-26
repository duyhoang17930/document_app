import 'dart:async';
import 'package:flutter/material.dart';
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
  late final Route<T> route;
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

  route = MaterialPageRoute<T>(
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
          child: Scaffold(
            backgroundColor: theme.brightness == Brightness.light
                ? const Color(0xFFF8F8F8)
                : colors.surface,
            body: SafeArea(
              child: Align(
                alignment: const Alignment(0, .14),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 24,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ExcludeSemantics(
                          child: Image.asset(
                            'assets/icons/word_office_transparent/pdf_to_word.png',
                            width: 220,
                            height: 220,
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          failed
                              ? s.stage(PdfWordStage.failed)
                              : cancelling
                              ? s.stage(PdfWordStage.cancelling)
                              : s.title,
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
                          if (task.failedStage != null) ...[
                            Text(
                              s.stage(task.failedStage!),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 8),
                          ],
                          Text(
                            s.failure(task.error),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyMedium,
                          ),
                          const SizedBox(height: 24),
                          Wrap(
                            alignment: WrapAlignment.center,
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
                          Text(
                            s.stage(p.stage),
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
                          if (p.totalPages != null || cancelling)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                cancelling
                                    ? s.stage(PdfWordStage.cancelling)
                                    : s.pages(p.completedPages, p.totalPages!),
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          const SizedBox(height: 20),
                          OutlinedButton(
                            onPressed: cancelling ? null : task.cancel,
                            child: Text(s.cancel),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
