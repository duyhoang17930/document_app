// ignore_for_file: invalid_use_of_protected_member

part of 'document_editor_page.dart';

extension _DocumentEditorWordOpen on _DocumentEditorPageState {
  Future<void> _open({
    Uint8List? sourceOverride,
    bool recoverDraft = true,
  }) async {
    final path = _path;
    if (path == null) {
      AppAnnouncementBar.show(
        context,
        message: AppLocalizations.of(context).actionFailed,
        kind: AppAnnouncementKind.error,
      );
      setState(() {
        _loading = false;
        _error = 'This file is not available in local storage.';
      });
      return;
    }

    final correlationId = '${DateTime.now().microsecondsSinceEpoch}';
    final wordOpenWatch = Stopwatch()..start();
    void logWordOpen(String phase) {
      debugPrint(
        '[WordOpen] id=$correlationId $phase elapsedMs=${wordOpenWatch.elapsedMilliseconds}',
      );
    }

    try {
      Widget viewer;
      Future<void> Function()? save;
      switch (widget.item.type) {
        case DocumentFileType.docx:
          final files = await _storageFiles();
          if (files == null) throw const PermissionFailure();
          final source = await files.withExistingFile(widget.item, (
            file,
          ) async {
            return sourceOverride ??
                await widget.wordFileStore.read(
                  Uri.file(file.path),
                  correlationId: correlationId,
                );
          });
          _wordSourceBytes = source;
          logWordOpen('source_read bytes=${source.length}');
          _wordSourceHash = source.length < 64 * 1024
              ? wordSourceHash(source)
              : await compute(wordSourceHash, source);
          logWordOpen('source_hashed');
          if (!mounted) return;
          final opened = recoverDraft
              ? await _recoverWordDraft(source)
              : source;
          logWordOpen('draft_recovery_checked');
          if (!mounted) return;
          final author = await widget.reviewIdentity.load();
          logWordOpen('review_identity_loaded');
          if (!mounted) return;
          final prepared = await compute(prepareDrawingDocument, opened);
          logWordOpen(
            'drawing_document_prepared bytes=${prepared.bytes.length}',
          );
          if (!mounted) return;
          _drawingObjectSources = prepared.sources;
          logWordOpen('drawing_sources_read');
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
              languageCode: Localizations.localeOf(context).languageCode,
              initiallyEditing: !_readingWord,
            );
            _offlineWord = controller;
            if (_wordRestored) controller.markRestored();
            controller.contentChanges.addListener(_noteWordChange);
            controller.addListener(_wordStateChanged);
            viewer = OfflineWordSurface(
              bytes: docBytes,
              controller: controller,
            );
            logWordOpen('webview_surface_created');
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
            readOnly: _readingWord,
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
              if (mounted) setState(() {});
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
              if (mounted) setState(() => _viewer = rebuild());
              _noteWordChange();
            },
          );
          _undo = () {
            if (_history.undo() && mounted) setState(() => _viewer = rebuild());
            _noteWordChange();
          };
          _redo = () {
            if (_history.redo() && mounted) setState(() => _viewer = rebuild());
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
        case DocumentFileType.zip:
        case DocumentFileType.unknown:
          throw const UnsupportedFileFailure('Word editor requires DOCX');
      }
      if (!mounted) return;
      setState(() {
        _viewer = viewer;
        _save = save;
        _loading = false;
      });
      if (widget.item.type == DocumentFileType.docx) {
        logWordOpen('flutter_viewer_attached');
      }
    } catch (_) {
      if (widget.item.type == DocumentFileType.docx) {
        logWordOpen('failed');
      }
      if (!mounted) return;
      AppAnnouncementBar.show(
        context,
        message: AppLocalizations.of(context).actionFailed,
        kind: AppAnnouncementKind.error,
      );
      setState(() {
        _loading = false;
        _error = AppLocalizations.of(context).actionFailed;
      });
    }
  }
}
