part of 'document_editor_page.dart';

extension _WordDocumentActions on _DocumentEditorPageState {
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
      case 'view':
      case 'page':
        await _goToWordPage();
      case 'print':
        await _printDocument();
      case 'share':
        await _outputWord(WordOutputAction.share);
      case 'download':
        await _outputWord(WordOutputAction.download);
      case 'info':
        _showDocumentDetails();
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
    final current = info.currentPage.clamp(1, total);

    final targetPage = await showDialog<int>(
      context: context,
      builder: (dialogContext) => wordPopupContent(
        dialogContext,
        (_) => _WordGoToPageDialog(
          currentPage: current,
          totalPages: total,
          strings: strings,
        ),
      ),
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

  Future<void> _showEditorMenu() async {
    final action = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            _menuItem('Save', Icons.save_outlined, 'save'),
            _menuItem('Save as', Icons.save_alt_outlined, 'saveAs'),
            _menuItem(
              'Convert to PDF',
              Icons.picture_as_pdf_outlined,
              'convert',
            ),
            _menuItem('Go to page', Icons.find_in_page_outlined, 'page'),
            _menuItem('Print', Icons.print_outlined, 'print'),
            _menuItem('Share', Icons.ios_share_outlined, 'share'),
            _menuItem('File info', Icons.info_outline, 'info'),
            _menuItem(
              'Delete',
              Icons.delete_outline,
              'delete',
              destructive: true,
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    switch (action) {
      case 'save':
        await _saveDocument();
      case 'saveAs':
        await _saveAs();
      case 'convert':
        await _convertToPdf();
      case 'page':
        if (widget.item.type == DocumentFileType.docx) {
          await _goToWordPage();
        } else {
          _showCapability(
            'Page navigation is provided by the document viewer.',
          );
        }
      case 'print':
        await _printDocument();
      case 'share':
        await _sharePdf();
      case 'info':
        _showDocumentDetails();
      case 'delete':
        await _deleteDocument();
    }
  }

  ListTile _menuItem(
    String label,
    IconData icon,
    String value, {
    bool destructive = false,
  }) {
    return ListTile(
      leading: AppIconifyMaterial(icon, color: destructive ? Colors.red : null),
      title: Text(
        label,
        style: destructive ? const TextStyle(color: Colors.red) : null,
      ),
      onTap: () => Navigator.pop(context, value),
    );
  }

  Future<void> _saveAs() async {
    if (_saving || _loading) return;
    final path = _path;
    final service =
        widget.saveAsFiles ?? LocalDocumentLibrary.instance.fileService;
    final strings = WordLocalizations.of(context);
    if (path == null || service == null) {
      _showCapability(strings.editorStorageUnavailable);
      return;
    }
    _setEditorState(() => _saving = true);
    try {
      final name = await TextInputDialog.show(
        context,
        title: strings.editorSaveAs,
        initialText: strings.editorCopyName(widget.item.name),
        confirmLabel: strings.save,
        cancelLabel: strings.cancel,
      );
      if (!mounted || name == null || name.trim().isEmpty) return;
      final FileItem item;
      if (_wordSaver != null) {
        item = await _wordSaver!.exclusive(
          (snapshot) => widget.wordFileStore.saveAs(
            service,
            bytes: snapshot.bytes,
            name: name,
          ),
        );
      } else {
        item = await service.importBytes(
          bytes: await File(path).readAsBytes(),
          name: name,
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
      if (mounted) _showCapability(strings.editorSaveFailed);
    } finally {
      if (mounted) _setEditorState(() => _saving = false);
    }
  }

  Future<void> _printDocument() async {
    final path = _path;
    if (path == null) {
      _showCapability('Document path is unavailable.');
      return;
    }
    if (widget.item.type == DocumentFileType.docx) {
      await _convertWordToPdf(print: true);
      return;
    }
    if (widget.item.type != DocumentFileType.pdf) {
      _showCapability(
        'Printing is currently available for PDF and Word documents.',
      );
      return;
    }
    await printPdfBytes(await File(path).readAsBytes(), name: widget.item.name);
  }

  Future<void> _convertToPdf() async {
    if (widget.item.type == DocumentFileType.docx) {
      await _convertWordToPdf();
      return;
    }
    if (widget.item.type == DocumentFileType.pdf) {
      _showCapability('This document is already a PDF.');
      return;
    }
    if (widget.item.type != DocumentFileType.docx &&
        widget.item.type != DocumentFileType.xlsx &&
        widget.item.type != DocumentFileType.pptx) {
      _showCapability('This file type cannot be converted offline.');
      return;
    }
    final service = LocalDocumentLibrary.instance.fileService;
    if (service == null) {
      _showCapability('Local storage is unavailable.');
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
    } catch (error) {
      if (mounted) _showCapability('Could not convert this file: $error');
    }
  }

  Future<void> _deleteDocument() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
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
    final service = LocalDocumentLibrary.instance.fileService;
    if (service != null) await service.delete(widget.item);
    await LocalDocumentLibrary.instance.repository.delete(widget.item.id);
    await LocalDocumentLibrary.instance.persistMetadata();
    if (mounted) {
      _setEditorState(() => _allowExit = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.pop();
      });
    }
  }

  void _showCapability(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleContextAction(String action) async {
    if (widget.item.type == DocumentFileType.pdf) {
      _handlePdfContextAction(action);
      return;
    }
    final document = _wordDocument;
    if (document != null && _mode == 'Edit') {
      switch (action) {
        case 'Bold':
          _editWord(document.toggleBold);
          return;
        case 'Italic':
          _editWord(document.toggleItalic);
          return;
        case 'Underline':
          _editWord(document.toggleUnderline);
          return;
      }
    }
    final spreadsheet = _spreadsheetDocument;
    if (spreadsheet != null && _mode == 'Formula') {
      final formula = switch (action) {
        'SUM' => '=SUM(A1:B1)',
        'AVERAGE' => '=AVERAGE(A1:B1)',
        'COUNT' => '=COUNT(A1:B1)',
        'IF' => '=IF(A1>0,1,0)',
        _ => null,
      };
      if (formula != null) {
        spreadsheet.setFormula('A1', formula);
        _refreshViewer();
        return;
      }
    }
    final presentation = _presentationDocument;
    if (presentation != null && _mode == 'Insert' && action == 'Text') {
      final parts = presentation.slidePartNames;
      if (parts.isEmpty) {
        _showCapability('This presentation has no editable slides.');
        return;
      }
      final value = await TextInputDialog.show(
        context,
        title: 'Insert text box',
        hintText: 'Enter text',
        maxLines: 4,
        confirmLabel: 'Insert',
      );
      if (!mounted || value == null || value.trim().isEmpty) return;
      presentation.appendSlideText(parts.first, value.trim());
      _refreshViewer();
      return;
    }
    if (document != null && _mode == 'Insert' && action == 'Text') {
      final value = await TextInputDialog.show(
        context,
        title: 'Insert text',
        hintText: 'Enter text',
        maxLines: 4,
        confirmLabel: 'Insert',
      );
      if (!mounted || value == null || value.trim().isEmpty) return;
      _editWord(() => document.appendPlainText(value.trim()));
      return;
    }
    _showCapability('$action is not available for this document yet.');
  }

  void _handleTopAction(String action) {
    if (action == 'Export is available from More.') {
      _saveDocument();
      return;
    }
    _showCapability(action);
  }

  Future<void> _handlePdfContextAction(String action) async {
    final pdf = _pdfEditor;
    if (pdf == null) {
      _handlePdfAction(action);
      return;
    }

    switch (action) {
      case 'Highlight':
        pdf.setMarkupType(PdfMarkupType.highlight);
        final applied = await pdf.applyMarkupToSelection(
          type: PdfMarkupType.highlight,
        );
        if (!applied && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Hãy bôi đen (chọn) đoạn chữ trên PDF cần highlight trước.',
              ),
              duration: Duration(seconds: 2),
            ),
          );
        } else if (applied && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Đã highlight đoạn chữ đã chọn.'),
              duration: Duration(seconds: 1),
            ),
          );
        }
        return;

      case 'Underline':
        pdf.setMarkupType(PdfMarkupType.underline);
        final applied = await pdf.applyMarkupToSelection(
          type: PdfMarkupType.underline,
        );
        if (!applied && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Hãy bôi đen đoạn chữ trên PDF cần gạch chân trước.',
              ),
              duration: Duration(seconds: 2),
            ),
          );
        }
        return;

      case 'Strikeout':
        pdf.setMarkupType(PdfMarkupType.strikeThrough);
        final applied = await pdf.applyMarkupToSelection(
          type: PdfMarkupType.strikeThrough,
        );
        if (!applied && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Hãy bôi đen đoạn chữ trên PDF trước.'),
              duration: Duration(seconds: 2),
            ),
          );
        }
        return;

      case 'Delete':
      case 'Clear':
        if (pdf.hasSelection) {
          final previous = List<PdfMarkup>.from(pdf.markups);
          final removed = await pdf.removeMarkupsInSelection();
          if (removed && mounted) {
            ScaffoldMessenger.of(context).clearSnackBars();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('Đã xoá đánh dấu trên đoạn chữ đã chọn.'),
                action: SnackBarAction(
                  label: 'Hoàn tác',
                  onPressed: () => pdf.restoreMarkups(previous),
                ),
                duration: const Duration(seconds: 4),
              ),
            );
            return;
          }
        }

        if (pdf.markups.isNotEmpty) {
          final previous = List<PdfMarkup>.from(pdf.markups);
          final count = pdf.markups.length;
          pdf.clearAllMarkups();
          if (mounted) {
            ScaffoldMessenger.of(context).clearSnackBars();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  count == 1
                      ? 'Đã xoá đánh dấu.'
                      : 'Đã xoá tất cả $count đánh dấu trên tài liệu.',
                ),
                action: SnackBarAction(
                  label: 'Hoàn tác',
                  onPressed: () => pdf.restoreMarkups(previous),
                ),
                duration: const Duration(seconds: 4),
              ),
            );
          }
        } else {
          _handlePdfAction('Delete');
        }
        return;

      default:
        _handlePdfAction(action);
    }
  }

  Future<void> _handlePdfAction(String action) async {
    if (action == 'Delete') {
      _setEditorState(() => _pdfDraft = null);
      final path = _path;
      if (path != null) {
        final file = File('$path.document-app-draft.txt');
        if (await file.exists()) await file.delete();
      }
      return;
    }
    final value = await TextInputDialog.show(
      context,
      title: '$action draft',
      initialText: _pdfDraft == null
          ? ''
          : _pdfDraft!.split(': ').skip(1).join(': '),
      hintText: action == 'New signature'
          ? 'Type your signature'
          : 'Enter draft content',
      maxLines: 4,
      confirmLabel: 'Save draft',
    );
    if (!mounted || value == null || value.isEmpty) return;
    final draft = '$action: $value';
    _setEditorState(() => _pdfDraft = draft);
    final path = _path;
    if (path != null) {
      await File(
        '$path.document-app-draft.txt',
      ).writeAsString(draft, flush: true);
    }
  }

  void _refreshViewer() {
    _noteWordChange();
    final rebuild = _rebuildViewer;
    if (!mounted) return;
    if (rebuild != null) {
      _setEditorState(() => _viewer = rebuild());
      return;
    }
    final spreadsheet = _spreadsheetDocument;
    if (spreadsheet != null) {
      _setEditorState(() => _viewer = SpreadsheetGrid(document: spreadsheet));
      return;
    }
    final presentation = _presentationDocument;
    if (presentation != null) {
      _setEditorState(() => _viewer = SlideCanvas(document: presentation));
    }
  }

  void _showDocumentDetails() {
    showModalBottomSheet<void>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.item.name,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text('${widget.item.sizeBytes} bytes'),
              Text(widget.item.type.name.toUpperCase()),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
