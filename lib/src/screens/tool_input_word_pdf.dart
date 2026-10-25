part of 'app_pages.dart';

extension _WordPdfTool on _ToolInputPageState {
  Future<void> _convertSelectedWord(FileItem source) async {
    if (_wordPdfDialog != null) return;
    Uint8List? checkedSnapshot;
    Future<Uint8List> snapshotForConversion() async => checkedSnapshot ??=
        await const OfflineDocumentToolService().readBytes(source);
    final session = WordPdfDialogSession<FileItem>(
      work: (cancel, report) async {
        final snapshot = await snapshotForConversion();
        cancel.check();
        final bytes = await widget.wordPdf.convert(
          snapshot,
          cancellation: cancel,
          onMetrics: (metrics) {
            if (kDebugMode) debugPrint('[WordPdfPerformance] $metrics');
          },
          onProgress: report,
        );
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
      final item = await session.show(
        context,
        source.name,
        previewBytes: snapshotForConversion,
      );
      if (mounted && item != null) await context.push('/result', extra: item);
    } finally {
      session.dispose();
      if (identical(_wordPdfDialog, session)) _wordPdfDialog = null;
    }
  }
}
