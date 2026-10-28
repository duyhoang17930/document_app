part of 'non_word_document_editor_page.dart';

extension _EditorLoading on _NonWordDocumentEditorPageState {
  Future<void> _open() async {
    if (_path == null) {
      AppAnnouncementBar.show(
        context,
        message: AppLocalizations.of(context).actionFailed,
        kind: AppAnnouncementKind.error,
      );
      _updateState(() {
        _loading = false;
        _error = 'This file is not available in local storage.';
      });
      return;
    }

    try {
      final files = await _storageFiles();
      if (files == null) throw const PermissionFailure();
      final sourceFile = await files.withExistingFile(
        widget.item,
        (file) async => file,
      );
      final path = sourceFile.path;
      var sourcePath = path;
      final draft = File('$path.recovery');
      if (!await draft.exists()) await const AtomicFileWriter().recover(draft);
      if (widget.item.type != DocumentFileType.docx &&
          await draft.exists() &&
          mounted) {
        final l = AppLocalizations.of(context);
        final restore = await showDialog<bool>(
          context: context,
          animationStyle: AppMotion.dialog(context),
          barrierDismissible: false,
          builder: (context) => AppDialog(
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
          final model = await files.withExistingFile(
            widget.item,
            (_) => engine.open(Uri.file(sourcePath)),
          );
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
          save = () => files.withExistingFile(
            widget.item,
            (_) => engine.save(model, Uri.file(path)),
          );
        case DocumentFileType.xlsx:
          final engine = const XlsxEngine();
          final model = await files.withExistingFile(
            widget.item,
            (_) => engine.open(Uri.file(sourcePath)),
          );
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
            readOnly: _officePreviewMode,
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
          save = () => files.withExistingFile(
            widget.item,
            (_) => engine.save(model, Uri.file(path)),
          );
        case DocumentFileType.pptx:
          final engine = const PptxEngine();
          final model = await files.withExistingFile(
            widget.item,
            (_) => engine.open(Uri.file(sourcePath)),
          );
          _presentationDocument = model;
          _selectedPresentationSlide = model.slidePartNames.firstOrNull;
          late Widget Function() rebuild;
          rebuild = () => SlideCanvas(
            document: model,
            readOnly: _officePreviewMode,
            compact: true,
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
          save = () => files.withExistingFile(
            widget.item,
            (_) => engine.save(model, Uri.file(path)),
          );
        case DocumentFileType.pdf:
          final engine = const PdfEngine();
          final model = await _openPdf(sourcePath, files);
          _pdfSource = model;
          _savedPdfSignatures = await _signatureRepository.load();
          late Widget Function() rebuild;
          rebuild = () => PdfEditorViewer(
            source: model,
            readOnly: _officePreviewMode,
            tool: _pdfCanvasTool,
            // Compatibility hook for viewer closures retained by hot reload.
            // This callback intentionally does not create notes.
            onNoteRequested: _addPdfNoteAt,
            onAreaSelected: _applyPdfArea,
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
          save = () => files.withExistingFile(
            widget.item,
            (_) => engine.save(model, Uri.file(path)),
          );
        case DocumentFileType.image:
          viewer = Center(
            child: Image.memory(
              Uint8List.fromList(await files.read(widget.item)),
              fit: BoxFit.contain,
            ),
          );
        case DocumentFileType.unknown:
        case DocumentFileType.zip:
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
    } catch (_) {
      if (!mounted) return;
      AppAnnouncementBar.show(
        context,
        message: AppLocalizations.of(context).actionFailed,
        kind: AppAnnouncementKind.error,
      );
      _updateState(() {
        _loading = false;
        _error = AppLocalizations.of(context).actionFailed;
      });
    }
  }

  Future<PdfSource> _openPdf(String path, SandboxFileService files) async {
    String? password = widget.initialPdfPassword;
    while (mounted) {
      try {
        return await files.withExistingFile(
          widget.item,
          (_) => const PdfEngine().open(Uri.file(path), password: password),
        );
      } on CosPasswordException {
        if (!mounted) rethrow;
        final l = AppLocalizations.of(context);
        final controller = TextEditingController();
        var obscure = true;
        final route = DialogRoute<String>(
          context: context,
          animationStyle: AppMotion.dialog(context),
          barrierColor: Colors.black.withValues(alpha: .5),
          builder: (dialogContext) => StatefulBuilder(
            builder: (context, setDialogState) {
              final scheme = Theme.of(context).colorScheme;
              final canSubmit = controller.text.trim().isNotEmpty;
              return Dialog(
                insetPadding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 24,
                ),
                backgroundColor: scheme.surface,
                surfaceTintColor: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(32, 30, 32, 30),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l.pdfPassword,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall
                            ?.copyWith(
                              fontSize: 27,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                      ),
                      const SizedBox(height: 28),
                      TextField(
                        controller: controller,
                        obscureText: obscure,
                        autofocus: true,
                        textInputAction: TextInputAction.done,
                        enableSuggestions: false,
                        autocorrect: false,
                        onChanged: (_) => setDialogState(() {}),
                        onSubmitted: canSubmit
                            ? (_) =>
                                  Navigator.pop(dialogContext, controller.text)
                            : null,
                        style: TextStyle(
                          color: scheme.onSurface,
                          fontSize: 21,
                          fontWeight: FontWeight.w600,
                        ),
                        decoration: InputDecoration(
                          hintText: l.uiPassword,
                          hintStyle: TextStyle(
                            color: scheme.onSurfaceVariant.withValues(
                              alpha: .42,
                            ),
                            fontSize: 21,
                            fontWeight: FontWeight.w600,
                          ),
                          errorText: password == null
                              ? null
                              : l.pdfPasswordIncorrect,
                          filled: true,
                          fillColor: scheme.surfaceContainerLowest,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(20),
                            borderSide: BorderSide.none,
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(20),
                            borderSide: BorderSide.none,
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(20),
                            borderSide: BorderSide(
                              color: scheme.primary,
                              width: 1,
                            ),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 20,
                          ),
                          suffixIcon: IconButton(
                            tooltip: obscure
                                ? 'Show password'
                                : 'Hide password',
                            onPressed: () =>
                                setDialogState(() => obscure = !obscure),
                            icon: AppIconifyMaterial(
                              obscure
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 28,
                              color: scheme.onSurfaceVariant.withValues(
                                alpha: .5,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 72,
                              child: FilledButton(
                                onPressed: () => Navigator.pop(dialogContext),
                                style: FilledButton.styleFrom(
                                  backgroundColor:
                                      scheme.surfaceContainerHighest,
                                  foregroundColor: scheme.onSurfaceVariant,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                ),
                                child: Text(
                                  l.cancel,
                                  style: const TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 24),
                          Expanded(
                            child: SizedBox(
                              height: 72,
                              child: FilledButton(
                                onPressed: canSubmit
                                    ? () => Navigator.pop(
                                        dialogContext,
                                        controller.text,
                                      )
                                    : null,
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppTheme.actionBlue,
                                  disabledBackgroundColor:
                                      scheme.surfaceContainerHighest,
                                  foregroundColor: Colors.white,
                                  disabledForegroundColor:
                                      scheme.onSurfaceVariant,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                ),
                                child: Text(
                                  l.openFiles,
                                  style: const TextStyle(
                                    fontSize: 21,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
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
