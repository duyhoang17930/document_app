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
        return PopScope(
          canPop: false,
          child: AlertDialog(
            title: Text(failed ? s.stage(PdfWordStage.failed) : s.title),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.picture_as_pdf_outlined, size: 40),
                      Padding(
                        padding: EdgeInsets.all(12),
                        child: Icon(Icons.arrow_forward),
                      ),
                      Icon(Icons.description_outlined, size: 40),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(fileName, maxLines: 2, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 16),
                  Text(
                    s.stage(
                      failed
                          ? (task.failedStage ?? PdfWordStage.analyzing)
                          : p.stage,
                    ),
                  ),
                  if (failed)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(s.failure(task.error)),
                    ),
                  if (!failed) ...[
                    const SizedBox(height: 16),
                    const LinearProgressIndicator(),
                    if (p.totalPages != null && !cancelling)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(s.pages(p.completedPages, p.totalPages!)),
                      ),
                  ],
                  const SizedBox(height: 16),
                  Text(s.policy, style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            actions: failed
                ? [
                    TextButton(onPressed: onClose, child: Text(s.close)),
                    FilledButton(onPressed: task.start, child: Text(s.retry)),
                  ]
                : [
                    TextButton(
                      onPressed: cancelling ? null : task.cancel,
                      child: Text(cancelling ? s.stage(p.stage) : s.cancel),
                    ),
                  ],
          ),
        );
      },
    );
  }
}
