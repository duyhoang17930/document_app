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
    Uint8List? checkedSnapshot;
    Future<Uint8List> snapshotForConversion() async => checkedSnapshot ??=
        await saver.exclusive<Uint8List>((s) async => s.bytes);
    final session = WordPdfDialogSession<Object>(
      work: (cancel, report) async {
        // Await the actual immutable snapshot, even when cancelling. It cannot
        // be interrupted safely; cancelled snapshots must never publish later.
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
        if (print || share) return bytes;
        report(const WordPdfProgress(WordPdfStage.saving));
        final name =
            '${widget.item.name.replaceFirst(RegExp(r'\.[^.]+$'), '')}.pdf';
        return widget.wordPdfPublisher.save(bytes, name, cancel);
      },
    );
    _wordPdfDialog = session;
    Future<void>? preparingPrint;
    try {
      if (print) {
        FocusManager.instance.primaryFocus?.unfocus();
        await _offlineWord?.dismissKeyboard();
        await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
        if (!mounted) return;
        final sent = await WordPrintSheet.show(
          context,
          preparePdf: () async {
            preparingPrint = session.task.start();
            await preparingPrint;
            if (session.task.error case final Object error) throw error;
            final bytes = session.task.result;
            if (bytes is! Uint8List) {
              throw StateError('Print preparation cancelled');
            }
            return bytes;
          },
          name: widget.item.name,
          service: widget.wordPrint,
        );
        if (mounted && sent != null) {
          _showCapability(
            sent
                ? wordStrings(context).wordPrintSubmitted
                : wordStrings(context).wordPrintCancelled,
          );
        }
        return;
      }
      FocusManager.instance.primaryFocus?.unfocus();
      await _offlineWord?.dismissKeyboard();
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      if (!mounted) return;
      final output = await session.show(
        context,
        widget.item.name,
        previewBytes: share ? null : snapshotForConversion,
      );
      if (!mounted || output == null) return;
      if (share) {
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
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      session.dispose();
      // Keep the renderer guard until cancellation has actually settled.
      // Closing print options must never publish a late result or overlap jobs.
      await preparingPrint;
      if (identical(_wordPdfDialog, session)) _wordPdfDialog = null;
    }
  }
}
