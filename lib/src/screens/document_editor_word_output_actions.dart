// ignore_for_file: invalid_use_of_protected_member

part of 'document_editor_page.dart';

extension _DocumentEditorWordOutputActions on _DocumentEditorPageState {
  Future<void> _handleInsertImage() async {
    await _runWordMedia(() => _wordMedia.image());
  }

  Future<void> _handleWordMoreAction(String action) async {
    switch (action) {
      case 'save':
        await _saveDocument();
      case 'saveAs':
        await _saveAs();
      case 'convert':
        await _convertToPdf();
      case 'page':
        await _goToWordPage();
      case 'pageRail':
        await _toggleWordPageRail();
      case 'print':
        await _printDocument();
      case 'share':
        await _outputWord(WordOutputAction.share);
      case 'download':
        await _outputWord(WordOutputAction.download);
      case 'info':
        await _showDocumentDetails();
      case 'delete':
        await _deleteDocument();
    }
  }

  Future<void> _goToWordPage() async {
    if (_loading || _saving || _wordMediaBusy || _capturingWord) return;
    final info = _offlineWord != null
        ? await _offlineWord!.getPageInfo()
        : (_wordSurfaceKey.currentState?.getPageInfo() ??
              const (currentPage: 1, pageCount: 1));
    if (!mounted) return;
    final strings = WordLocalizations.of(context);
    final total = info.pageCount.clamp(1, 100000);
    final targetPage = await WordGoToPageDialog.show(
      context,
      totalPages: total,
    );
    if (!mounted || targetPage == null) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;

    final ok = _offlineWord != null
        ? await _offlineWord!.goToPage(targetPage)
        : (await _wordSurfaceKey.currentState?.goToPage(targetPage) ?? false);
    if (!mounted) return;
    _showCapability(
      ok
          ? strings.wordGoToPageMoved(targetPage, total)
          : strings.wordGoToPageFailed,
    );
  }

  Future<void> _saveAs() async {
    if (_saving || _loading) return;
    final path = _path;
    final service = widget.saveAsFiles ?? await _storageFiles();
    if (!mounted) return;
    final strings = WordLocalizations.of(context);
    if (path == null || service == null) {
      _showCapability(strings.editorStorageUnavailable);
      return;
    }
    setState(() => _saving = true);
    try {
      final name = await WordSaveAsDialog.show(
        context,
        documentName: widget.item.name,
      );
      if (!mounted || name == null || name.trim().isEmpty) return;
      final fileName = name.toLowerCase().endsWith('.docx')
          ? name
          : '$name.docx';
      final FileItem item;
      if (_wordSaver != null) {
        item = await _wordSaver!.exclusive(
          (snapshot) => widget.wordFileStore.saveAs(
            service,
            bytes: snapshot.bytes,
            name: fileName,
          ),
        );
      } else {
        item = await service.importBytes(
          bytes: Uint8List.fromList(await service.read(widget.item)),
          name: fileName,
        );
      }
      var libraryUpdated = true;
      try {
        await LocalDocumentLibrary.instance.repository.save(item);
        await LocalDocumentLibrary.instance.persistMetadata();
      } catch (_) {
        libraryUpdated = false;
      }
      if (mounted) {
        _showCapability(
          libraryUpdated
              ? strings.editorSavedCopy
              : strings.editorLibraryUpdateFailed,
        );
      }
    } catch (_) {
      if (mounted) {
        _showCapability(
          strings.editorSaveFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _printDocument() async {
    final path = _path;
    if (path == null) {
      _showCapability(
        AppLocalizations.of(context).actionFailed,
        kind: AppAnnouncementKind.error,
      );
      return;
    }
    if (widget.item.type == DocumentFileType.docx) {
      await _convertWordToPdf(print: true);
      return;
    }
    if (widget.item.type != DocumentFileType.pdf) {
      _showCapability(AppLocalizations.of(context).unsupportedMessage);
      return;
    }
    try {
      final files = await _storageFiles();
      if (files == null) throw const PermissionFailure();
      final bytes = Uint8List.fromList(await files.read(widget.item));
      if (!mounted) return;
      await WordPrintSheet.show(
        context,
        pdf: bytes,
        name: widget.item.name,
        service: widget.wordPrint,
      );
    } catch (_) {
      if (mounted) {
        _showCapability(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  Future<void> _convertToPdf() async {
    if (widget.item.type == DocumentFileType.docx) {
      await _convertWordToPdf();
      return;
    }
    if (widget.item.type == DocumentFileType.pdf) {
      _showCapability(AppLocalizations.of(context).unsupportedMessage);
      return;
    }
    if (widget.item.type != DocumentFileType.docx &&
        widget.item.type != DocumentFileType.xlsx &&
        widget.item.type != DocumentFileType.pptx) {
      _showCapability(AppLocalizations.of(context).unsupportedMessage);
      return;
    }
    final service = await _storageFiles();
    if (!mounted) return;
    if (service == null) {
      _showCapability(AppLocalizations.of(context).editorStorageUnavailable);
      return;
    }
    try {
      if (!mounted) return;
      final bytes = await const OfflineDocumentToolService().officeToPdf(
        widget.item,
      );
      final result = await service.importBytes(
        bytes: bytes,
        name: '${widget.item.name.replaceFirst(RegExp(r'\.[^.]+$'), '')}.pdf',
      );
      await LocalDocumentLibrary.instance.repository.save(result);
      await LocalDocumentLibrary.instance.persistMetadata();
      if (mounted) context.push('/result', extra: result);
    } catch (_) {
      if (mounted) {
        _showCapability(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  Future<void> _deleteDocument() async {
    final confirmed = await showDialog<bool>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (context) => AppDialog(
        title: const Text('Delete document?'),
        content: const Text('This file will be removed from the app.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    final service = await _storageFiles();
    if (service != null) await service.delete(widget.item);
    DocumentThumbnailService.instance.invalidate(widget.item);
    await LocalDocumentLibrary.instance.repository.delete(widget.item.id);
    await LocalDocumentLibrary.instance.persistMetadata();
    if (mounted) {
      setState(() => _allowExit = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.pop();
      });
    }
  }

  void _showCapability(
    String message, {
    AppAnnouncementKind kind = AppAnnouncementKind.info,
  }) {
    AppAnnouncementBar.show(context, message: message, kind: kind);
  }

  void _refreshViewer() {
    _noteWordChange();
    final rebuild = _rebuildViewer;
    if (!mounted) return;
    if (rebuild != null) {
      setState(() => _viewer = rebuild());
      return;
    }
    final spreadsheet = _spreadsheetDocument;
    if (spreadsheet != null) {
      setState(() => _viewer = SpreadsheetGrid(document: spreadsheet));
      return;
    }
    final presentation = _presentationDocument;
    if (presentation != null) {
      setState(() => _viewer = SlideCanvas(document: presentation));
    }
  }

  Future<void> _showDocumentDetails() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await _offlineWord?.dismissKeyboard();
    var sizeBytes = widget.item.sizeBytes;
    if (_path != null) {
      try {
        final files = await _storageFiles();
        sizeBytes =
            await files?.withExistingFile(
              widget.item,
              (file) => file.length(),
            ) ??
            sizeBytes;
      } on FileSystemException {
        /* Use the library metadata if unavailable. */
      } on CoreFailure {
        /* The library metadata remains available for a moved document. */
      }
    }
    if (!mounted) return;
    await WordFileInfoSheet.show(
      context,
      item: widget.item,
      sizeBytes: sizeBytes,
    );
  }
}
