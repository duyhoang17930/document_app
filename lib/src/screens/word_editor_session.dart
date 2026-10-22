part of 'document_editor_page.dart';

extension _WordWorkspaceSession on _DocumentEditorPageState {
  bool get _canMutateWord => !_readingWord && !_switchingWordMode && mounted;

  Future<void> _enterWordEditing() async {
    if (!_readingWord ||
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

  Future<void> _finishWordEditing() async {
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
    if (_hasUnsavedChanges && (!await _saveDocument() || _hasUnsavedChanges)) {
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
      sheetAnimationStyle: AnimationStyle(
        duration: WordUi.motion(context),
        reverseDuration: WordUi.motion(context),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text(s.wordShareDocx),
              onTap: () => Navigator.pop(context, 'docx'),
            ),
            ListTile(
              leading: const Icon(Icons.picture_as_pdf_outlined),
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
    await _offlineWord?.preserveSelection();
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      sheetAnimationStyle: AnimationStyle(
        duration: WordUi.motion(context),
        reverseDuration: WordUi.motion(context),
      ),
      builder: (context) => WordSearchSheet(
        onFind: (query, index) async {
          if (_offlineWord != null) return _offlineWord!.findText(query, index);
          return _wordSurfaceKey.currentState?.findText(query, index) ??
              (count: 0, index: -1);
        },
      ),
    );
    _offlineWord?.clearPreservedSelection();
  }
}
