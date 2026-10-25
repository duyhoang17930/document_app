part of 'document_editor_page.dart';

extension _WordOutput on _DocumentEditorPageState {
  Future<void> _outputWord(WordOutputAction action) async {
    final saver = _wordSaver;
    if (saver == null || _saving || _wordMediaBusy || _loading) return;
    _saving = true;
    _wordPersistenceChanged();
    try {
      final name = widget.item.name.toLowerCase().endsWith('.docx')
          ? widget.item.name
          : '${widget.item.name}.docx';
      final bytes = await saver.exclusive((snapshot) async => snapshot.bytes);
      // Release the document pipeline before a system picker/share sheet can
      // wait for user input. Lifecycle autosave must still be able to flush.
      await widget.wordOutput.deliver(
        action: action,
        bytes: bytes,
        name: name,
        store: widget.wordFileStore,
      );
    } catch (_) {
      if (mounted) {
        _showCapability(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) {
        _saving = false;
        _wordPersistenceChanged();
      }
    }
  }
}
