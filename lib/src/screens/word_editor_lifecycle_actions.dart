part of 'document_editor_page.dart';

extension _WordLifecycleActions on _DocumentEditorPageState {
  Future<void> _open() async {
    final path = _path;
    if (path == null) {
      _setEditorState(() {
        _loading = false;
        _error = 'This file is not available in local storage.';
      });
      return;
    }

    try {
      final draftFile = File('$path.document-app-draft.txt');
      if (await draftFile.exists()) {
        _pdfDraft = await draftFile.readAsString();
      }
      Widget viewer;
      Future<void> Function()? save;
      switch (widget.item.type) {
        case DocumentFileType.docx:
          final source = await widget.wordFileStore.read(Uri.file(path));
          _wordSourceHash = await compute(wordSourceHash, source);
          if (!mounted) return;
          final opened = await _recoverWordDraft(source);
          if (!mounted) return;
          final author = await widget.reviewIdentity.load();
          if (!mounted) return;
          final prepared = await compute(prepareDrawingDocument, opened);
          if (!mounted) return;
          _drawingObjectSources = await compute(
            readDrawingObjectSources,
            prepared.bytes,
          );
          if (!mounted) return;
          if (prepared.ink != null) _drawingHistory.load(prepared.ink!);
          if (Platform.isAndroid || Platform.isIOS) {
            // The WebView owns the mobile document. Do not also unzip/parse
            // the entire DOCX on Flutter's UI isolate before loading it.

            final docBytes = prepared.bytes;
            if (!mounted) return;
            final controller = OfflineWordController(
              sourceBytes: docBytes,
              initialAuthor: author,
            );
            _offlineWord = controller;
            if (_wordRestored) controller.markRestored();
            controller.contentChanges.addListener(_noteWordChange);
            controller.addListener(_wordStateChanged);
            viewer = OfflineWordSurface(
              bytes: docBytes,
              controller: controller,
            );
            _startWordPersistence();
            save = () => _wordSaver!.save();
            break;
          }
          final model = DocxDocument(
            await compute(validatedDocxPackage, prepared.bytes),
          );
          if (!mounted) return;
          _wordDocument = model;
          model.reviewAuthor = author;
          _savedWordXml = model.documentXml;
          _savedReviewTracking = model.trackChanges;
          late Widget Function() rebuild;
          rebuild = () => WordEditorSurface(
            key: _wordSurfaceKey,
            document: model,
            onInsertPageBreak: _handleInsertPageBreak,
            onDrawingLayout: _drawingLayoutChanged,
            drawingModel: _drawingModel,
            onDrawingObjectMove: (id, delta) {
              model.selectedImageId = id;
              _editWordStructure(
                () => model.moveSelectedDrawing(delta.dx, delta.dy),
              );
            },
            onSelectionChanged: () {
              if (mounted) _setEditorState(() {});
            },
            onEdit: (before, after) {
              var alreadyApplied = true;
              _history.execute(
                CallbackEditCommand(
                  // The paragraph editor already applied this edit. History
                  // executes on registration, so avoid restoring the same XML.
                  onApply: () {
                    if (alreadyApplied) {
                      alreadyApplied = false;
                    } else {
                      model.restoreXml(after);
                    }
                  },
                  onUndo: () => model.restoreXml(before),
                ),
              );
              if (mounted) _setEditorState(() => _viewer = rebuild());
              _noteWordChange();
            },
          );
          _undo = () {
            if (_history.undo() && mounted) {
              _setEditorState(() => _viewer = rebuild());
            }
            _noteWordChange();
          };
          _redo = () {
            if (_history.redo() && mounted) {
              _setEditorState(() => _viewer = rebuild());
            }
            _noteWordChange();
          };
          _rebuildViewer = rebuild;
          viewer = rebuild();
          _startWordPersistence();
          save = () => _wordSaver!.save();
        case DocumentFileType.xlsx:
        case DocumentFileType.pptx:
        case DocumentFileType.pdf:
        case DocumentFileType.image:
        case DocumentFileType.unknown:
          throw const UnsupportedFileFailure('Word editor requires DOCX');
      }
      if (!mounted) return;
      _setEditorState(() {
        _viewer = viewer;
        _save = save;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      _setEditorState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<bool> _saveDocument() async {
    final save = _save;
    if (save == null || _saving || _wordMediaBusy) return false;
    final savedXml = _wordDocument?.documentXml;
    _setEditorState(() => _saving = true);
    try {
      await save();
      if (mounted && widget.item.type != DocumentFileType.docx) {
        _setEditorState(() => _savedWordXml = savedXml);
      }
      final libraryUpdated =
          widget.item.type != DocumentFileType.docx ||
          await _updateSavedWordMetadata();
      if (mounted) {
        final strings = WordLocalizations.of(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              !libraryUpdated
                  ? strings.editorLibraryUpdateFailed
                  : _hasUnsavedChanges
                  ? strings.editorSnapshotSaved
                  : strings.editorSaved,
            ),
          ),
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            action: diagnostic == null
                ? null
                : SnackBarAction(
                    label: WordLocalizations.of(
                      context,
                    ).wordCopySaveDiagnostics,
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: diagnostic));
                    },
                  ),
            content: Text(
              [
                WordLocalizations.of(context).editorSaveFailed,
                if (_wordSaver?.failureDetail case final String phase)
                  WordLocalizations.of(context).wordSaveFailureCode(phase),
              ].join(' '),
            ),
          ),
        );
      }
      return false;
    } finally {
      if (mounted) _setEditorState(() => _saving = false);
    }
  }

  Future<bool> _updateSavedWordMetadata() async {
    try {
      final library = LocalDocumentLibrary.instance;
      final existing = await library.repository.findById(widget.item.id);
      if (existing == null) return true;
      final stat = await File(_path!).stat();
      await library.repository.save(
        existing.copyWith(sizeBytes: stat.size, modifiedAt: stat.modified),
      );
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
    if (_hasUnsavedChanges) {
      _exitPromptOpen = true;
      final choice = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Unsaved changes'),
          content: const Text(
            'Save your changes before leaving this document?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Keep editing'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, 'discard'),
              child: const Text('Discard and exit'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, 'save'),
              child: const Text('Save and exit'),
            ),
          ],
        ),
      );
      _exitPromptOpen = false;
      if (!mounted || choice == null) return;
      if (choice == 'discard' && _wordSaver != null) {
        _setEditorState(() => _closingWord = true);
        try {
          await _wordSaver!.settle();
          if (!_wordDraftBlocked) {
            await widget.wordDraftStore.discard(widget.item.id);
          }
        } catch (_) {
          if (mounted) _setEditorState(() => _closingWord = false);
          if (mounted) {
            _showCapability(WordLocalizations.of(context).wordDraftFailed);
          }
          return;
        }
      }
      if (choice == 'save' && (!await _saveDocument() || _hasUnsavedChanges)) {
        return;
      }
    }
    if (!mounted) return;
    if (_wordSaver != null && !_hasUnsavedChanges && !_wordDraftBlocked) {
      _setEditorState(() => _closingWord = true);
      try {
        await _wordSaver!.flushDraft();
      } catch (_) {
        /* Source is already valid. */
      }
      if (!mounted) return;
    }
    _setEditorState(() {
      _allowExit = true;
      _closingWord = false;
    });
    // PopScope must rebuild before programmatically popping the route.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pop();
    });
  }

  void _editWord(VoidCallback edit) {
    final document = _wordDocument!;
    final before = document.documentXml;
    edit();
    final after = document.documentXml;
    if (before == after) {
      if (mounted) _setEditorState(() {});
      return;
    }
    _history.execute(
      CallbackEditCommand(
        onApply: () => document.restoreXml(after),
        onUndo: () => document.restoreXml(before),
      ),
    );
    _refreshViewer();
  }

  Future<void> _sharePdf() async {
    final path = _path;
    if (path == null || widget.item.type != DocumentFileType.pdf) return;
    try {
      await Printing.sharePdf(
        bytes: await File(path).readAsBytes(),
        filename: widget.item.name,
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not share document: $error')),
        );
      }
    }
  }
}
