part of 'non_word_document_editor_page.dart';

extension _EditorLoading on _NonWordDocumentEditorPageState {
  Future<void> _open() async {
    final path = _path;
    if (path == null) {
      _updateState(() {
        _loading = false;
        _error = 'This file is not available in local storage.';
      });
      return;
    }

    try {
      var sourcePath = path;
      final draft = File('$path.recovery');
      if (!await draft.exists()) await const AtomicFileWriter().recover(draft);
      if (widget.item.type != DocumentFileType.docx &&
          await draft.exists() &&
          mounted) {
        final l = AppLocalizations.of(context);
        final restore = await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => AlertDialog(
            title: Text(l.unsavedChanges),
            content: Text(l.recoverDraft),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l.discard),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(l.openFiles),
              ),
            ],
          ),
        );
        if (restore == null) {
          if (mounted) {
            _updateState(() => _allowLeave = true);
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) _popOrHome();
            });
          }
          return;
        }
        if (restore == true) {
          sourcePath = draft.path;
          _recovered = true;
        } else if (restore == false) {
          await _clearDraft();
        }
      }
      Widget viewer;
      Future<void> Function()? save;
      switch (widget.item.type) {
        case DocumentFileType.docx:
          final engine = const DocxEngine();
          final model = await engine.open(Uri.file(sourcePath));
          _wordDocument = model;
          late Widget Function() rebuild;
          rebuild = () => WordEditorSurface(
            document: model,
            onEdit: (before, after) {
              _history.execute(
                CallbackEditCommand(
                  onApply: () => model.replacePlainText(after),
                  onUndo: () => model.replacePlainText(before),
                ),
              );
              if (mounted) _updateState(() => _viewer = rebuild());
            },
          );
          _undo = () {
            if (_history.undo() && mounted) {
              _updateState(() => _viewer = rebuild());
            }
          };
          _redo = () {
            if (_history.redo() && mounted) {
              _updateState(() => _viewer = rebuild());
            }
          };
          _rebuildViewer = rebuild;
          viewer = rebuild();
          save = () => engine.save(model, Uri.file(path));
        case DocumentFileType.xlsx:
          final engine = const XlsxEngine();
          final model = await engine.open(Uri.file(sourcePath));
          _spreadsheetDocument = model;
          final session = SpreadsheetEditingSession(
            model,
            onEdit: (edit) {
              _history.recordApplied(edit);
              if (mounted) _updateState(() {});
            },
          );
          _spreadsheetSession = session;
          var hadDraft = false;
          session.addListener(() {
            if (hadDraft != session.hasDraftChanges) {
              hadDraft = session.hasDraftChanges;
              if (mounted) _updateState(() {});
            }
          });
          Widget rebuild() => SpreadsheetGrid(
            document: model,
            session: session,
            onSelectionChanged: (address) =>
                _updateState(() => _selectedSpreadsheetCell = address),
          );
          _undo = () {
            session.commit();
            if (_history.undo()) {
              session.refresh();
              _refreshViewer();
            }
          };
          _redo = () {
            session.commit();
            if (_history.redo()) {
              session.refresh();
              _refreshViewer();
            }
          };
          _rebuildViewer = rebuild;
          viewer = rebuild();
          save = () => engine.save(model, Uri.file(path));
        case DocumentFileType.pptx:
          final engine = const PptxEngine();
          final model = await engine.open(Uri.file(sourcePath));
          _presentationDocument = model;
          _selectedPresentationSlide = model.slidePartNames.firstOrNull;
          late Widget Function() rebuild;
          rebuild = () => SlideCanvas(
            document: model,
            selectedSlide: _selectedPresentationSlide,
            onSelectionChanged: (part) =>
                _updateState(() => _selectedPresentationSlide = part),
            onEdit: (before, after) {
              _history.execute(
                CallbackEditCommand(
                  onApply: () => model.restore(after),
                  onUndo: () => model.restore(before),
                ),
              );
              if (mounted) _updateState(() {});
            },
          );
          _undo = () {
            if (_history.undo() && mounted) {
              _updateState(() => _viewer = rebuild());
            }
          };
          _redo = () {
            if (_history.redo() && mounted) {
              _updateState(() => _viewer = rebuild());
            }
          };
          _rebuildViewer = rebuild;
          viewer = rebuild();
          save = () => engine.save(model, Uri.file(path));
        case DocumentFileType.pdf:
          final engine = const PdfEngine();
          final model = await _openPdf(sourcePath);
          _pdfSource = model;
          _savedPdfSignatures = await _signatureRepository.load();
          late Widget Function() rebuild;
          rebuild = () => PdfEditorViewer(
            source: model,
            onSelectionChanged: () {
              if (mounted) _updateState(() {});
            },
          );
          _undo = () {
            if (model.adapter.canUndo) {
              model.adapter.undo();
              model.markViewerDirty();
              if (mounted) _updateState(() => _viewer = rebuild());
            }
          };
          _redo = () {
            if (model.adapter.canRedo) {
              model.adapter.redo();
              model.markViewerDirty();
              if (mounted) _updateState(() => _viewer = rebuild());
            }
          };
          _rebuildViewer = rebuild;
          viewer = rebuild();
          save = () => engine.save(model, Uri.file(path));
        case DocumentFileType.image:
          viewer = Center(child: Image.file(File(path), fit: BoxFit.contain));
        case DocumentFileType.unknown:
          throw const UnsupportedFileFailure('unsupported document type');
      }
      if (!mounted) return;
      _updateState(() {
        _viewer = viewer;
        _save = save;
        _loading = false;
      });
      _draftTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _persistDraft(),
      );
    } catch (error) {
      if (!mounted) return;
      _updateState(() {
        _loading = false;
        _error = error.toString();
      });
    }
  }

  Future<PdfSource> _openPdf(String path) async {
    String? password;
    while (mounted) {
      try {
        return await const PdfEngine().open(Uri.file(path), password: password);
      } on CosPasswordException {
        if (!mounted) rethrow;
        final l = AppLocalizations.of(context);
        final controller = TextEditingController();
        final route = DialogRoute<String>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(l.pdfPassword),
            content: TextField(
              controller: controller,
              obscureText: true,
              autofocus: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: InputDecoration(
                errorText: password == null ? null : l.pdfPasswordIncorrect,
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, controller.text),
                child: Text(l.openFiles),
              ),
            ],
          ),
        );
        password = await Navigator.of(context).push(route);
        await route.completed;
        controller.dispose();
        if (password == null) {
          throw const UnsupportedFileFailure('Password required');
        }
      }
    }
    throw StateError('Editor closed');
  }
}
