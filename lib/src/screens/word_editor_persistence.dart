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
    if (_wordSurfaceKey.currentState?.isComposing == true) return true;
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
    _wordSourceRevision = saver.revision;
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
    final cleanSource = _wordSourceBytes;
    if (cleanSource != null &&
        !_wordRestored &&
        !_wordDraftBlocked &&
        !_drawingHistory.isDirty &&
        !(_offlineWord?.isDirty ?? false) &&
        _wordSaver!.revision == _wordSourceRevision &&
        _wordDocument?.trackChanges == _savedReviewTracking) {
      final revision = _wordSaver!.revision;
      final ink = _drawingInkSnapshot;
      _wordSaver!.lastSnapshotRevision = revision;
      _wordSaver!.record('snapshot-source-reuse', {
        'coordinatorRevision': revision,
        'requestedRevision': requestedRevision,
        'bytes': cleanSource.length,
      });
      return _WordSnapshot(
        revision,
        cleanSource,
        ink,
        _savedWordXml,
        null,
        false,
        _savedReviewTracking,
      );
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
    late int revision;
    late String ink;
    late bool dirty;
    final xml = _wordDocument?.documentXml;
    final reviewTracking = _wordDocument?.trackChanges;
    _capturingWord = true;
    if (mounted) _wordPersistenceChanged();
    try {
      Future<WordSnapshotEdits> captureEdits([int? textRevision]) async {
        // Capture synchronously at the JS JSON boundary, after IME commits.
        // Later changes may continue; they belong to a newer dirty revision.
        revision = _wordSaver!.revision;
        _wordSaver!.lastSnapshotRevision = revision;
        ink = _drawingInkSnapshot;
        dirty = _hasUnsavedChanges;
        final sources = Map<String, String>.of(_drawingObjectSources);
        _wordSaver!.record('snapshot-boundary', {
          'coordinatorRevision': revision,
          'editorRevision': textRevision ?? -1,
        });
        if (_wordPreviewInk != ink) {
          final previewWatch = Stopwatch()..start();
          _wordSaver!.record('drawing-preview-start');
          _wordPreviews = await renderDrawingPreviews(ink);
          _wordPreviewInk = ink;
          _wordSaver!.record('drawing-preview-end', {
            'durationMs': previewWatch.elapsedMilliseconds,
            'previews': _wordPreviews.length,
          });
        }
        return WordSnapshotEdits(ink, _wordPreviews, sources, <String, int>{
          _wordSession: revision,
          if (_recoveredWordDraft?.session != null)
            _recoveredWordDraft!.session!: _recoveredWordDraft!.revision,
        });
      }

      final web = _offlineWord;
      final Future<Uint8List>? nativeSnapshot = web == null
          ? widget.wordFileStore.snapshot(_wordDocument!.package)
          : null;
      // Observe both futures immediately. A fast snapshot/preservation error
      // must not escape as unhandled while PNG preview generation is pending.
      final nativeCapture = web == null
          ? await Future.wait<Object>([nativeSnapshot!, captureEdits()])
          : null;
      final nativeEdits = nativeCapture == null
          ? null
          : nativeCapture[1] as WordSnapshotEdits;
      final exported = web == null
          ? null
          : await web.exportDocument(
              onPhase: (phase) => _wordSaver!.phase = phase,
              captureEdits: captureEdits,
            );
      final Uint8List bytes;
      if (exported != null) {
        bytes = exported.bytes;
        final metrics = web!.lastExportMetrics ?? {};
        _wordSaver!.record('snapshot-metrics', {
          if (web.exportTrace.isNotEmpty)
            'requestId': web.exportTrace.last['requestId']!,
          for (final key in [
            'inputBytes',
            'outputBytes',
            'uncompressedBytes',
            'parts',
            'zipEncodes',
            'inputValidationMs',
            'preservationEndMs',
            'mutationsEndMs',
            'encodeEndMs',
            'totalMs',
            'jsExportMs',
            'jsTotalMs',
          ])
            if (metrics[key] is num) key: metrics[key] as num,
        });
      } else {
        final raw = nativeCapture![0] as Uint8List;
        _wordSaver!.phase = 'snapshot';
        final built = await runWordSnapshot(
          WordSnapshotInput(bytes: raw, edits: nativeEdits),
          onPhase: (phase) => _wordSaver!.phase = phase,
        );
        bytes = built.bytes;
      }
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
    final files = await _storageFiles();
    if (files == null) throw const PermissionFailure();
    await files.withExistingFile(widget.item, (_) async {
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
      _wordSourceBytes = snapshot.bytes;
      _wordSourceRevision = snapshot.revision;
      _wordSaver!.record('file-committed', {
        'committedRevision': snapshot.revision,
        'bytes': snapshot.bytes.length,
      });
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
      } catch (error) {
        _wordSaver!.record('post-commit-cleanup-error', {
          'errorType': error.runtimeType.toString(),
        });
        /* A retained draft is safer than reporting a failed commit. */
      }
    });
  }
}
