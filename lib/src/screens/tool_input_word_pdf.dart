part of 'app_pages.dart';

extension _WordPdfTool on _ToolInputPageState {
  Future<void> _convertSelectedWord(FileItem source) async {
    if (_wordPdfDialog != null) return;
    final session = WordPdfDialogSession<FileItem>(
      work: (cancel, report) async {
        final bytes = await OfflineDocumentToolService(
          wordPdf: widget.wordPdf,
        ).officeToPdf(source, cancellation: cancel, onWordPdfProgress: report);
        cancel.check();
        report(const WordPdfProgress(WordPdfStage.saving));
        return widget.wordPdfPublisher.save(
          bytes,
          '${_withoutExtension(source.name)}.pdf',
          cancel,
        );
      },
    );
    _wordPdfDialog = session;
    try {
      final item = await session.show(context, source.name);
      if (mounted && item != null) await context.push('/result', extra: item);
    } finally {
      session.dispose();
      if (identical(_wordPdfDialog, session)) _wordPdfDialog = null;
    }
  }
}
