part of 'document_editor_page.dart';

extension _WordPdfOutput on _DocumentEditorPageState {
  Future<void> _convertWordToPdf({bool print = false}) async {
    final saver = _wordSaver;
    if (_wordPdfDialog != null ||
        _saving ||
        _wordMediaBusy ||
        _loading ||
        saver == null) {
      return;
    }
    final session = WordPdfDialogSession<Object>(
      work: (cancel, report) async {
        // Await the actual immutable snapshot, even when cancelling. It cannot
        // be interrupted safely; cancelled snapshots must never publish later.
        final snapshot = await saver.exclusive((s) async => s.bytes);
        cancel.check();
        final bytes = await widget.wordPdf.convert(
          snapshot,
          cancellation: cancel,
          onProgress: report,
        );
        cancel.check();
        if (print) return bytes;
        report(const WordPdfProgress(WordPdfStage.saving));
        final name =
            '${widget.item.name.replaceFirst(RegExp(r'\.[^.]+$'), '')}.pdf';
        return widget.wordPdfPublisher.save(bytes, name, cancel);
      },
    );
    _wordPdfDialog = session;
    try {
      final output = await session.show(context, widget.item.name);
      if (!mounted || output == null) return;
      if (print) {
        await printPdfBytes(
          output as Uint8List,
          name: '${widget.item.name}.pdf',
        );
      } else {
        context.push('/result', extra: output as FileItem);
      }
    } catch (_) {
      if (mounted) _showCapability(WordLocalizations.of(context).wordPdfFailed);
    } finally {
      session.dispose();
      if (identical(_wordPdfDialog, session)) _wordPdfDialog = null;
    }
  }
}
