// ignore_for_file: invalid_use_of_protected_member

part of 'document_editor_page.dart';

extension _DocumentEditorWordSave on _DocumentEditorPageState {
  Future<bool> _saveDocument() async {
    final save = _save;
    if (save == null || _saving || _wordMediaBusy) return false;
    final savedXml = _wordDocument?.documentXml;
    setState(() {
      _saving = true;
      _savingWordFile = true;
    });
    try {
      final files = await _storageFiles();
      if (files == null) throw const PermissionFailure();
      await save();
      if (mounted && widget.item.type != DocumentFileType.docx) {
        setState(() => _savedWordXml = savedXml);
      }
      final libraryUpdated =
          widget.item.type != DocumentFileType.docx ||
          await _updateSavedWordMetadata();
      if (mounted) {
        final strings = WordLocalizations.of(context);
        AppAnnouncementBar.show(
          context,
          message: !libraryUpdated
              ? strings.editorLibraryUpdateFailed
              : _hasUnsavedChanges
              ? strings.editorSnapshotSaved
              : strings.editorSaved,
          kind: libraryUpdated
              ? AppAnnouncementKind.success
              : AppAnnouncementKind.warning,
        );
      }
      return true;
    } catch (error) {
      if (mounted) {
        final saver = _wordSaver;
        final web = _offlineWord;
        final diagnostic = saver == null
            ? null
            : jsonEncode({
                'version': 1,
                ...saver.failureDiagnostic,
                if (web != null) 'exportSessionId': web.diagnosticSession,
                if (web != null && web.exportTrace.isNotEmpty)
                  'requestId': web.exportTrace.last['requestId'],
              });
        AppAnnouncementBar.show(
          context,
          message: [
            WordLocalizations.of(context).editorSaveFailed,
            if (_wordSaver?.failureDetail case final String phase)
              WordLocalizations.of(context).wordSaveFailureCode(phase),
          ].join(' '),
          kind: AppAnnouncementKind.error,
          actionLabel: diagnostic == null
              ? null
              : WordLocalizations.of(context).wordCopySaveDiagnostics,
          onAction: diagnostic == null
              ? null
              : () async {
                  await Clipboard.setData(ClipboardData(text: diagnostic));
                },
        );
      }
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _savingWordFile = false;
        });
      }
    }
  }

  Future<bool> _updateSavedWordMetadata() async {
    try {
      final library = LocalDocumentLibrary.instance;
      final files = await _storageFiles();
      if (files == null) return false;
      final existing = await library.repository.findById(widget.item.id);
      if (existing == null) return true;
      await files.withExistingFile(widget.item, (file) async {
        final stat = await file.stat();
        await library.repository.save(
          existing.copyWith(sizeBytes: stat.size, modifiedAt: stat.modified),
        );
      });
      DocumentThumbnailService.instance.invalidate(widget.item);
      await library.persistMetadata();
      return true;
    } catch (error) {
      _wordSaver?.record('post-commit-metadata-error', {
        'errorType': error.runtimeType.toString(),
      });
      // The document has committed. Report a library error without inviting
      // the user to discard a successfully saved document.
      return false;
    }
  }

  Future<void> _requestExit() async {
    if (_saving || _wordMediaBusy || _exitPromptOpen || _closingWord) return;
    if (!_readingWord) {
      if (_hasUnsavedChanges) {
        _exitPromptOpen = true;
        final choice = await WordSaveChangesDialog.show(context);
        _exitPromptOpen = false;
        if (!mounted || choice == null) return;
        if (choice == WordSaveChoice.save) {
          await _finishWordEditing();
        } else {
          await _discardWordEdits();
        }
      } else {
        await _finishWordEditing();
      }
      return;
    }
    if (!mounted) return;
    if (_wordSaver != null && !_hasUnsavedChanges && !_wordDraftBlocked) {
      setState(() => _closingWord = true);
      try {
        await _wordSaver!.flushDraft();
      } catch (_) {
        /* Source is already valid. */
      }
      if (!mounted) return;
    }
    setState(() {
      _allowExit = true;
      _closingWord = false;
    });
    // PopScope must rebuild before programmatically popping the route.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pop();
    });
  }
}
