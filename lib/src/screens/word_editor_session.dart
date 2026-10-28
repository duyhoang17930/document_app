part of 'document_editor_page.dart';

extension _WordWorkspaceSession on _DocumentEditorPageState {
  bool get _canMutateWord =>
      !_readingWord && !_wordFullScreen && !_switchingWordMode && mounted;

  Future<void> _enterWordEditing() async {
    if (_wordSearchVisible) _closeWordSearch();
    if (_wordFullScreen ||
        !_readingWord ||
        _loading ||
        _saving ||
        _wordMediaBusy ||
        _switchingWordMode) {
      return;
    }
    _updateWorkspace(() => _switchingWordMode = true);
    final changed =
        _offlineWord == null || await _offlineWord!.setEditing(true);
    if (!mounted) return;
    _updateWorkspace(() {
      _switchingWordMode = false;
      if (changed) {
        _readingWord = false;
        _wordModeEpoch++;
        _mode = 'Edit';
        if (_rebuildViewer != null) _viewer = _rebuildViewer!();
      }
    });
    if (!changed) _showCapability(wordStrings(context).wordModeFailed);
  }

  Future<void> _confirmFinishWordEditing() async {
    if (_readingWord ||
        _switchingWordMode ||
        _saving ||
        _wordMediaBusy ||
        _capturingWord ||
        _wordSavePromptOpen) {
      return;
    }
    if (_nativeWordComposing) {
      _showCapability(wordStrings(context).wordModeFailed);
      return;
    }
    if (!_hasUnsavedChanges) {
      await _finishWordEditing();
      return;
    }
    _updateWorkspace(() => _wordSavePromptOpen = true);
    try {
      FocusManager.instance.primaryFocus?.unfocus();
      await _offlineWord?.dismissKeyboard();
      await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
      if (!mounted) return;
      final choice = await WordSaveChangesDialog.show(context);
      if (!mounted || choice == null) return;
      if (choice == WordSaveChoice.save) {
        await _finishWordEditing();
      } else {
        await _discardWordEdits();
      }
    } finally {
      if (mounted) _updateWorkspace(() => _wordSavePromptOpen = false);
    }
  }

  Future<void> _discardWordEdits() async {
    if (_closingWord || _path == null) return;
    _updateWorkspace(() {
      _closingWord = true;
      _switchingWordMode = true;
    });
    try {
      await _wordSaver?.settle();
      final files = await _storageFiles();
      if (files == null) throw const PermissionFailure();
      final source = await files.withExistingFile(
        widget.item,
        (_) => widget.wordFileStore.read(Uri.file(_path!)),
      );
      // Verify the saved file before releasing the in-memory editing session.
      await compute(validatedDocxPackage, source);
      if (!mounted) return;
      if (!_wordDraftBlocked) {
        await widget.wordDraftStore.discard(widget.item.id);
      }
      if (!mounted) return;
      _wordSaver?.dispose();
      _wordSaver = null;
      _offlineWord?.contentChanges.removeListener(_noteWordChange);
      _offlineWord?.removeListener(_wordStateChanged);
      _offlineWord?.dispose();
      _offlineWord = null;
      _wordDocument = null;
      _rebuildViewer = null;
      _history.clear();
      _undo = null;
      _redo = null;
      _reviewCacheKey = null;
      _reviewCache = null;
      _wordRestored = false;
      _recoveredWordDraft = null;
      if (!_wordDraftBlocked) _wordRecoveryMessage = null;
      _wordPreviewInk = null;
      _wordPreviews = [];
      _drawingAnchors = [];
      _drawingHistory.load('{"version":1,"strokes":[]}');
      _updateWorkspace(() {
        _viewer = null;
        _loading = true;
        _error = null;
        _readingWord = true;
        _mode = 'Edit';
        _wordModeEpoch++;
        _isDrawingEnabled = false;
        _wordPageRailVisible = false;
      });
      await _open(sourceOverride: source, recoverDraft: false);
    } catch (_) {
      if (mounted) {
        _showCapability(WordLocalizations.of(context).wordDraftFailed);
      }
    } finally {
      if (mounted) {
        _updateWorkspace(() {
          _closingWord = false;
          _switchingWordMode = false;
        });
      }
    }
  }

  Future<void> _finishWordEditing({bool saveChanges = true}) async {
    if (_readingWord ||
        _switchingWordMode ||
        _saving ||
        _wordMediaBusy ||
        _capturingWord) {
      return;
    }
    if (_nativeWordComposing) {
      _showCapability(wordStrings(context).wordModeFailed);
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await _offlineWord?.dismissKeyboard();
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    if (_nativeWordComposing) {
      _showCapability(wordStrings(context).wordModeFailed);
      return;
    }
    if (saveChanges &&
        _hasUnsavedChanges &&
        (!await _saveDocument() || _hasUnsavedChanges)) {
      return;
    }
    if (!mounted) return;
    _updateWorkspace(() => _switchingWordMode = true);
    final changed =
        _offlineWord == null || await _offlineWord!.setEditing(false);
    if (!mounted) return;
    _updateWorkspace(() {
      _switchingWordMode = false;
      if (changed) {
        _readingWord = true;
        _wordModeEpoch++;
        _isDrawingEnabled = false;
        if (_rebuildViewer != null) _viewer = _rebuildViewer!();
      }
    });
    if (!changed) _showCapability(wordStrings(context).wordModeFailed);
  }

  Future<void> _showWordShareOptions() async {
    final s = wordStrings(context);
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      sheetAnimationStyle: AppMotion.sheet(context),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const WordAssetIcon('word_editor/view/preview'),
              title: Text(s.wordShareDocx),
              onTap: () => Navigator.pop(context, 'docx'),
            ),
            ListTile(
              leading: const WordAssetIcon('word_editor/menu/menu-export-pdf'),
              title: Text(s.wordSharePdf),
              onTap: () => Navigator.pop(context, 'pdf'),
            ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (choice == 'docx') await _outputWord(WordOutputAction.share);
    if (choice == 'pdf') await _convertWordToPdf(share: true);
  }

  Future<void> _showWordSearch() async {
    if (_wordSearchVisible || _wordPageRailTransitioning) return;
    if (_wordPageRailVisible) await _toggleWordPageRail();
    await _offlineWord?.preserveSelection();
    if (!mounted) return;
    _updateWorkspace(() => _wordSearchVisible = true);
  }

  void _closeWordSearch() {
    if (!_wordSearchVisible) return;
    FocusManager.instance.primaryFocus?.unfocus();
    unawaited(SystemChannels.textInput.invokeMethod<void>('TextInput.hide'));
    _updateWorkspace(() => _wordSearchVisible = false);
    _offlineWord?.clearPreservedSelection();
  }
}
