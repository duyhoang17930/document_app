// ignore_for_file: invalid_use_of_protected_member

part of 'non_word_document_editor_page.dart';

extension _NonWordDocumentNavigation on _NonWordDocumentEditorPageState {
  Future<void> _goToPage() async {
    final source = _pdfSource;
    if (source == null) {
      _showCapability(AppLocalizations.of(context).unsupportedMessage);
      return;
    }
    final page = await WordGoToPageDialog.show(
      context,
      totalPages: source.adapter.pageCount,
    );
    if (!mounted ||
        page == null ||
        page < 1 ||
        page > source.adapter.pageCount) {
      return;
    }
    await source.viewer.goToPage(pageNumber: page);
  }

  Future<void> _goToExcelPage() async {
    final spreadsheet = _spreadsheetDocument;
    if (spreadsheet == null || _loading || _dispatching) return;
    final totalPages = spreadsheet.sheets.length.clamp(1, 100000);
    final target = await WordGoToPageDialog.show(
      context,
      totalPages: totalPages,
    );
    if (!mounted || target == null) return;
    final sheet = spreadsheet.sheets[target - 1];
    _spreadsheetSession?.commit();
    _spreadsheetSession?.selectSheet(sheet.part);
    _selectedSpreadsheetCell = 'A1';
    _sheetStyleCacheKey = null;
    _refreshViewer();
    _showCapability(
      WordLocalizations.of(context).wordGoToPageMoved(target, totalPages),
    );
  }

  Future<void> _startPresentation() async {
    final document = _presentationDocument;
    if (document == null || document.slidePartNames.isEmpty) return;
    FocusManager.instance.primaryFocus?.unfocus();
    try {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            backgroundColor: Colors.black,
            body: SlideCanvas(
              document: document,
              selectedSlide: _selectedPresentationSlide,
              readOnly: true,
              presenting: true,
              onSelectionChanged: (part) => _selectedPresentationSlide = part,
            ),
          ),
        ),
      );
    } finally {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      if (mounted) _refreshViewer();
    }
  }

  Future<void> _goToPresentationPage() async {
    final document = _presentationDocument;
    if (document == null || document.slidePartNames.isEmpty || _loading) return;
    final parts = document.slidePartNames;
    final page = await WordGoToPageDialog.show(
      context,
      totalPages: parts.length,
    );
    if (!mounted || page == null || page > parts.length) return;
    _officePreviewMode = true;
    _selectedPresentationSlide = parts[page - 1];
    _refreshViewer();
  }

  Future<void> _handleContextAction(String action) async {
    if (widget.item.type == DocumentFileType.pdf) {
      await _handlePdfAction(action);
      return;
    }
    final spreadsheet = _spreadsheetDocument;
    if (spreadsheet != null) {
      await _handleSpreadsheetAction(spreadsheet, action);
      return;
    }
    final presentation = _presentationDocument;
    if (presentation != null) {
      await _handlePresentationAction(presentation, action);
      return;
    }
    final document = _wordDocument;
    if (document != null && _mode == 'Edit') {
      switch (action) {
        case 'Bold':
          document.toggleBold();
          _refreshViewer();
          return;
        case 'Italic':
          document.toggleItalic();
          _refreshViewer();
          return;
        case 'Underline':
          document.toggleUnderline();
          _refreshViewer();
          return;
      }
    }
    if (document != null && _mode == 'Insert' && action == 'Text') {
      final value = await _promptPdfText('Insert text');
      if (!mounted || value == null || value.trim().isEmpty) return;
      document.appendPlainText(value.trim());
      _refreshViewer();
      return;
    }
    _showCapability(AppLocalizations.of(context).unsupportedMessage);
  }

  void _handleTopAction(String action) {
    if (action == 'Export is available from More.') {
      _saveDocument();
      return;
    }
    _showCapability(action);
  }

  void _refreshViewer() {
    final rebuild = _rebuildViewer;
    if (!mounted) return;
    if (rebuild != null) {
      setState(() => _viewer = rebuild());
      return;
    }
    final spreadsheet = _spreadsheetDocument;
    if (spreadsheet != null) {
      setState(() {
        _viewer = SpreadsheetGrid(
          document: spreadsheet,
          session: _spreadsheetSession,
          readOnly: _officePreviewMode,
          onSelectionChanged: (address) =>
              _updateState(() => _selectedSpreadsheetCell = address),
        );
      });
      return;
    }
    final presentation = _presentationDocument;
    if (presentation != null) {
      setState(
        () => _viewer = SlideCanvas(
          document: presentation,
          readOnly: _officePreviewMode,
          compact: true,
          selectedSlide: _selectedPresentationSlide,
        ),
      );
    }
  }

  void _setOfficePreviewMode(bool previewMode) {
    if (_officePreviewMode == previewMode ||
        (_spreadsheetDocument == null &&
            _presentationDocument == null &&
            _pdfSource == null)) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    _spreadsheetSession?.commit();
    final rebuild = _rebuildViewer;
    setState(() {
      _officePreviewMode = previewMode;
      if (rebuild != null) _viewer = rebuild();
    });
  }

  void _toggleOfficeFullScreen() {
    if (!_officeFullScreen) {
      FocusManager.instance.primaryFocus?.unfocus();
      _spreadsheetSession?.commit();
    }
    setState(() => _officeFullScreen = !_officeFullScreen);
  }

  Future<void> _showDocumentDetails() async {
    FocusManager.instance.primaryFocus?.unfocus();
    var sizeBytes = widget.item.sizeBytes;
    final path = _path;
    if (path != null) {
      try {
        final files = await _storageFiles();
        sizeBytes =
            await files?.withExistingFile(
              widget.item,
              (file) => file.length(),
            ) ??
            sizeBytes;
      } on FileSystemException {
        // Keep the library metadata if the file cannot be inspected.
      } on CoreFailure {
        // Keep the library metadata if the file moved or is unavailable.
      }
    }
    if (!mounted) return;
    await WordFileInfoSheet.show(
      context,
      item: widget.item,
      sizeBytes: sizeBytes,
    );
  }

  Color _accent(BuildContext context) => switch (widget.item.type) {
    DocumentFileType.docx => DocumentSemanticColor.word.resolve(
      Theme.of(context).colorScheme,
    ),
    DocumentFileType.xlsx => DocumentSemanticColor.sheet.resolve(
      Theme.of(context).colorScheme,
    ),
    DocumentFileType.pptx => DocumentSemanticColor.slide.resolve(
      Theme.of(context).colorScheme,
    ),
    DocumentFileType.pdf => DocumentSemanticColor.pdf.resolve(
      Theme.of(context).colorScheme,
    ),
    _ => Theme.of(context).colorScheme.primary,
  };
}
