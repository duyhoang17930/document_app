import 'dart:async';
import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';
import '../services/pdf_word/pdf_word_model.dart';
import '../services/pdf_word/pdf_word_task.dart';
import 'pdf_word_strings.dart';
import 'tool_conversion_progress_page.dart';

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
          child: ToolConversionProgressPage(
            title: failed ? s.stage(PdfWordStage.failed) : s.title,
            fileName: fileName,
            progressLabel: s.stage(p.stage),
            completed: p.completedPages,
            total: p.totalPages,
            pageCountLabel: p.totalPages == null
                ? null
                : s.pages(p.completedPages, p.totalPages!),
            cancelling: cancelling,
            cancellingLabel: s.stage(PdfWordStage.cancelling),
            onCancel: task.cancel,
            strings: AppLocalizations.of(context),
            failureMessage: failed ? s.failure(task.error) : null,
            failureDetail: failed && task.failedStage != null
                ? s.stage(task.failedStage!)
                : null,
            onClose: onClose,
            onRetry: task.start,
          ),
        );
      },
    );
  }
}
