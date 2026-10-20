part of 'app_pages.dart';

extension _PdfWordTool on _ToolInputPageState {
  Future<void> _convertSelectedPdfToWord(FileItem source) async {
    final password = await _pdfPassword(
      source,
      const OfflineDocumentToolService(),
    );
    if (password == null || !mounted) return;
    final task = PdfWordTask<PdfWordPublished>(
      work: (cancel, report) async {
        final location = source.location;
        if (location is! SandboxLocation) {
          throw const PdfWordFailure('file-unavailable');
        }
        final path = location.path;
        final result = await widget.pdfWord.convert(
          path,
          password: password,
          cancellation: cancel,
          onProgress: report,
        );
        cancel.check();
        report(
          PdfWordProgress(
            PdfWordStage.publishing,
            completedPages: result.pages.length,
            totalPages: result.pages.length,
          ),
        );
        final item = await widget.pdfWordPublisher.save(
          result.bytes,
          '${_withoutExtension(source.name)}.docx',
          cancel,
        );
        return PdfWordPublished(item, result.warnings);
      },
    );
    _pdfWordTask = task;
    try {
      final result = await showPdfWordConversion(context, source.name, task);
      if (mounted && result != null) {
        await context.push('/result', extra: result);
      }
    } finally {
      task.dispose();
      if (identical(_pdfWordTask, task)) _pdfWordTask = null;
    }
  }
}
