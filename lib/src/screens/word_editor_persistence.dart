part of 'document_editor_page.dart';

class _WordSnapshot implements WordSaveSnapshot {
  const _WordSnapshot(
    this.revision,
    this.bytes,
    this.ink,
    this.xml,
    this.textRevision,
    this.dirty,
    this.reviewTracking,
  );
  @override
  final int revision;
  final Uint8List bytes;
  final String ink;
  final String? xml;
  final int? textRevision;
  final bool dirty;
  final bool? reviewTracking;
}

extension _WordPersistence on _DocumentEditorPageState {
  bool get _nativeWordComposing {
    final focusContext = FocusManager.instance.primaryFocus?.context;
    if (focusContext == null || !focusContext.mounted) return false;
    final editor = focusContext.findAncestorStateOfType<EditableTextState>();
    if (editor == null ||
        !editor.mounted ||
        editor.context.findAncestorWidgetOfExactType<WordEditorSurface>() ==
            null) {
      return false;
    }
    final range = editor.widget.controller.value.composing;
    return range.isValid && !range.isCollapsed;
  }

  void _noteWordChange() {
    final saver = _wordSaver;
    if (saver == null) return;
    final state = (
      _wordDocument?.documentXml,
      _wordDocument?.trackChanges,
      _offlineWord?.revision,
      _drawingInkSnapshot,
      _drawingObjectSources.length,
    );
    if (state == _lastWordState) return;
    _lastWordState = state;
    if (!_wordDraftBlocked) saver.changed();
  }

  void _startWordPersistence() {
    final saver = WordSaveCoordinator<_WordSnapshot>(
      documentKey: widget.item.id,
      config: widget.wordAutosaveConfig,
      capture: _captureWordSnapshot,
      writeSource: _commitWordSource,
      writeDraft: (snapshot) async {
        if (_wordDraftBlocked) throw StateError('Conflicting draft retained');
        await widget.wordDraftStore.write(
          documentId: widget.item.id,
          sourceHash: _wordSourceHash,
          session: _wordSession,
          revision: snapshot.revision,
          bytes: snapshot.bytes,
          dirty: snapshot.dirty,
        );
        _wordRecoveryMessage = null;
      },
    );
    _wordSaver = saver;
    _lastWordState = (
      _wordDocument?.documentXml,
      _wordDocument?.trackChanges,
      _offlineWord?.revision,
      _drawingInkSnapshot,
      _drawingObjectSources.length,
    );
    saver.addListener(() {
      if (mounted) _wordPersistenceChanged();
    });
    if (_wordRestored) saver.changed();
  }

  Future<_WordSnapshot> _captureWordSnapshot(int requestedRevision) async {
    if (_wordMediaBusy || !mounted) {
      throw StateError('Word mutation in progress');
    }
    // Keep native IME focus and composition intact. Wait for its committed
    // editing value rather than forcing blur or rebuilding the paragraph.
    final deadline = DateTime.now().add(const Duration(seconds: 60));
    while (mounted && _nativeWordComposing) {
      _wordSaver!.phase = 'composition';
      if (DateTime.now().isAfter(deadline)) {
        throw TimeoutException('Word composition');
      }
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    if (!mounted) throw StateError('Closed Word session');
    final revision = _wordSaver!.revision;
    _wordSaver!.phase = 'snapshot';
    final ink = _drawingInkSnapshot;
    final sources = Map<String, String>.of(_drawingObjectSources);
    final xml = _wordDocument?.documentXml;
    final reviewTracking = _wordDocument?.trackChanges;
    final dirty = _hasUnsavedChanges;
    _capturingWord = true;
    if (mounted) _wordPersistenceChanged();
    try {
      // snapshot() copies package parts before its first await. The web engine
      // captures its immutable document JSON before starting async ZIP work.
      final web = _offlineWord;
      final exported = web == null
          ? null
          : await web.exportDocument(
              onPhase: (phase) => _wordSaver!.phase = phase,
            );
      final raw =
          exported?.bytes ??
          await widget.wordFileStore.snapshot(_wordDocument!.package);
      _wordSaver!.phase = 'drawing';
      final withInk = await _withDrawings(raw, ink, sources);
      _wordSaver!.phase = 'snapshot';
      final bytes = await compute(stampWordSnapshot, (
        withInk,
        <String, int>{
          _wordSession: revision,
          if (_recoveredWordDraft?.session != null)
            _recoveredWordDraft!.session!: _recoveredWordDraft!.revision,
        },
      ));
      return _WordSnapshot(
        revision,
        bytes,
        ink,
        xml,
        exported?.revision,
        dirty || _wordSaver!.revision != revision,
        reviewTracking,
      );
    } finally {
      _capturingWord = false;
      if (mounted) _wordPersistenceChanged();
    }
  }

  Future<void> _commitWordSource(_WordSnapshot snapshot) async {
    final uri = Uri.file(_path!);
    _wordSaver!.phase = 'source-read';
    final current = await widget.wordFileStore.read(uri);
    _wordSaver!.phase = 'source-conflict';
    if (await compute(wordSourceHash, current) != _wordSourceHash) {
      throw StateError('Word source changed outside the session');
    }
    final nextHash = await compute(wordSourceHash, snapshot.bytes);
    _wordSaver!.phase = 'source-write';
    await widget.wordFileStore.write(uri, snapshot.bytes);
    // From this point the file HAS committed, even if draft cleanup fails.
    _savedWordXml = snapshot.xml;
    _savedReviewTracking = snapshot.reviewTracking;
    if (snapshot.textRevision != null) {
      _offlineWord?.markSaved(snapshot.textRevision!);
    }
    _drawingHistory.markSaved(snapshot.ink);
    _wordRestored = false;
    _wordSourceHash = nextHash;
    try {
      _wordSaver!.phase = 'draft-cleanup';
      await widget.wordDraftStore.discardCovered(
        widget.item.id,
        _wordSession,
        snapshot.revision,
        _wordSourceHash,
      );
      final recovered = _recoveredWordDraft;
      if (recovered?.session != null) {
        await widget.wordDraftStore.discardCovered(
          widget.item.id,
          recovered!.session!,
          recovered.revision,
          _wordSourceHash,
        );
      }
    } catch (_) {
      /* A retained draft is safer than reporting a failed commit. */
    }
  }
}
