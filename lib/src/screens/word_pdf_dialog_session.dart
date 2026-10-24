import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
import '../services/word_pdf/word_pdf_progress.dart';
import '../services/word_pdf/word_pdf_task.dart';
import 'word_pdf_progress_dialog.dart';
import 'word_pdf_conversion_page.dart';

/// Owns one route and task, so fast completion/disposal never pops another route.
class WordPdfDialogSession<T> {
  WordPdfDialogSession({required WordPdfWork<T> work})
    : task = WordPdfTask(work: work);
  final WordPdfTask<T> task;
  NavigatorState? _navigator;
  Route<T>? _route;
  bool _closing = false, _disposed = false;

  Future<T?> show(
    BuildContext context,
    String fileName, {
    String? title,
    String? detail,
    Future<Uint8List> Function()? previewBytes,
  }) async {
    if (_disposed || _route != null) return null;
    final navigator = Navigator.of(context, rootNavigator: true);
    _navigator = navigator;
    final Route<T> route = previewBytes != null
        ? MaterialPageRoute<T>(
            builder: (_) => _disposed
                ? const SizedBox.shrink()
                : WordPdfConversionPage<T>(
                    fileName: fileName,
                    loadPreview: previewBytes,
                    task: task,
                    onClose: () => _close(null),
                  ),
          )
        : DialogRoute<T>(
            context: context,
            animationStyle: AppMotion.dialog(context),
            barrierDismissible: false,
            barrierColor: Colors.black38,
            requestFocus: false,
            builder: (_) => _disposed
                ? const SizedBox.shrink()
                : WordPdfProgressDialog<T>(
                    fileName: fileName,
                    title: title,
                    detail: detail,
                    task: task,
                    onClose: () => _close(null),
                  ),
          );
    _route = route;
    void changed() {
      if (task.value.stage == WordPdfStage.completed) _close(task.result);
      if (task.value.stage == WordPdfStage.cancelled) _close(null);
    }

    task.addListener(changed);
    final result = navigator.push(route);
    if (previewBytes == null) unawaited(task.start());
    try {
      return await result;
    } finally {
      if (!_disposed) task.removeListener(changed);
      dispose();
    }
  }

  void _close(T? result) {
    if (_closing) return;
    _closing = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final navigator = _navigator, route = _route;
      if (navigator != null &&
          navigator.mounted &&
          route != null &&
          route.isActive) {
        navigator.removeRoute(route, result);
      }
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _close(null);
    task.dispose();
  }
}
