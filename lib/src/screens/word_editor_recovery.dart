part of 'document_editor_page.dart';

extension _WordRecovery on _DocumentEditorPageState {
  Future<Uint8List> _recoverWordDraft(Uint8List source) async {
    final draft = await widget.wordDraftStore.read(
      widget.item.id,
      _wordSourceHash,
      sourceBytes: source,
    );
    if (!mounted || draft.kind == WordDraftKind.none) return source;
    final strings = WordLocalizations.of(context);
    if (draft.kind == WordDraftKind.corrupt) {
      _wordRecoveryMessage = strings.wordDraftCorrupt;
      return source;
    }
    final conflict = draft.kind == WordDraftKind.conflict;
    final choice = await showDialog<String>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: Text(strings.wordDraftRecovery),
        content: Text(
          conflict ? strings.wordDraftConflict : strings.wordDraftRecoverPrompt,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'discard'),
            child: Text(strings.wordDraftDiscard),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.pop(context, conflict ? 'source' : 'restore'),
            child: Text(
              conflict ? strings.wordDraftOpenSource : strings.wordDraftRestore,
            ),
          ),
        ],
      ),
    );
    if (choice == 'discard') {
      await widget.wordDraftStore.discard(widget.item.id);
      return source;
    }
    if (conflict || choice != 'restore') {
      _wordDraftBlocked = true;
      _wordRecoveryMessage = strings.wordDraftConflict;
      return source;
    }
    _wordRestored = true;
    _recoveredWordDraft = draft;
    return draft.bytes!;
  }

  String? get _wordSaveStatus {
    if (_savingWordFile) return wordStrings(context).wordSavingFile;
    if (_wordRecoveryMessage != null) return _wordRecoveryMessage;
    final strings = WordLocalizations.of(context);
    if (!_hasUnsavedChanges &&
        (_wordSaver?.sourceRevision ?? 0) > 0 &&
        _wordSaver?.status != WordDraftStatus.saving) {
      return wordStrings(context).wordSourceSaved;
    }
    return switch (_wordSaver?.status) {
      WordDraftStatus.saving => strings.wordDraftSaving,
      WordDraftStatus.saved => strings.wordDraftSaved,
      WordDraftStatus.failed => [
        _wordSaver!.draftRetryPaused
            ? strings.wordDraftBlocked
            : _wordSaver!.failurePhase == 'draft'
            ? strings.wordDraftWriteFailed
            : strings.wordDraftRetrying,
        if (_wordSaver?.failureDetail case final String phase)
          strings.wordSaveFailureCode(phase),
      ].join(' '),
      _ =>
        _wordSaver != null &&
                _wordSaver!.revision > _wordSaver!.sourceRevision &&
                _wordSaver!.revision > _wordSaver!.draftRevision
            ? strings.wordDraftPending
            : null,
    };
  }
}
