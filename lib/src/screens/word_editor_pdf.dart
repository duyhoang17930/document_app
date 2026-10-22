part of 'document_editor_page.dart';

extension _WordPdfOutput on _DocumentEditorPageState {
  Future<void> _convertWordToPdf({
    bool print = false,
    bool share = false,
  }) async {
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
        if (print || share) return bytes;
        report(const WordPdfProgress(WordPdfStage.saving));
        final name =
            '${widget.item.name.replaceFirst(RegExp(r'\.[^.]+$'), '')}.pdf';
        return widget.wordPdfPublisher.save(bytes, name, cancel);
      },
    );
    _wordPdfDialog = session;
    try {
      final output = await session.show(
        context,
        widget.item.name,
        title: print ? wordStrings(context).wordPrint : null,
        detail: print ? wordStrings(context).wordPrintPolicy : null,
      );
      if (!mounted || output == null) return;
      if (print) {
        final sent = await widget.wordPrint.print(
          output as Uint8List,
          widget.item.name,
        );
        if (mounted) {
          _showCapability(
            sent
                ? wordStrings(context).wordPrintSubmitted
                : wordStrings(context).wordPrintCancelled,
          );
        }
      } else if (share) {
        await Printing.sharePdf(
          bytes: output as Uint8List,
          filename:
              '${widget.item.name.replaceFirst(RegExp(r"\.[^.]+$"), "")}.pdf',
        );
      } else {
        context.push('/result', extra: output as FileItem);
      }
    } catch (_) {
      if (mounted) {
        _showCapability(
          print
              ? wordStrings(context).wordPrintFailed
              : WordLocalizations.of(context).wordPdfFailed,
        );
      }
    } finally {
      session.dispose();
      if (identical(_wordPdfDialog, session)) _wordPdfDialog = null;
    }
  }
}
