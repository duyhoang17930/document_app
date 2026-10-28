part of 'non_word_document_editor_page.dart';

extension _EditorPdfActions on _NonWordDocumentEditorPageState {
  // Old viewer closures can retain this tear-off across hot reload. Page taps
  // no longer insert notes; keep the compatibility entry point inert.
  void _addPdfNoteAt(int pageIndex, Offset point) {}

  Future<void> _handlePdfAction(String action) async {
    final source = _pdfSource;
    if (source == null) return;
    final adapter = source.adapter;
    final before = adapter.bytes;
    final l = AppLocalizations.of(context);
    final areaAction = EditorAction.values
        .where((item) => item.command == action)
        .firstOrNull;
    if (areaAction != null && _isPdfAreaTool(areaAction)) {
      _updateState(() {
        _pdfAreaAction = _mode == 'Annotate' && _pdfAreaAction == areaAction
            ? null
            : areaAction;
        if (_rebuildViewer != null) _viewer = _rebuildViewer!();
      });
      _transientActionApplied = true;
      return;
    }
    // Insert tools place a new item independently of the previous selection.
    if ({
      'Text',
      'Image',
      'Link',
      'Stamp',
      'Attachment',
      'Note',
      'Comment',
      'Pen',
      'New signature',
      'History',
    }.contains(action)) {
      adapter.placement = null;
    }
    switch (action) {
      case 'Text':
        final value = await _promptPdfText(l.editorText);
        if (value != null) adapter.addFreeText(value);
      case 'Image':
        final image = await _pickPdfFile(
          type: FileType.custom,
          extensions: ['png', 'jpg', 'jpeg'],
        );
        if (image != null) adapter.addImage(image.bytes);
      case 'Link':
        final value = await _promptPdfText(l.editorLink);
        if (value != null) adapter.addLink(value);
      case 'Stamp':
        final value = await _promptPdfText(l.editorStamp);
        if (value != null) adapter.addStamp(value);
      case 'Attachment':
        final attachment = await _pickPdfFile(type: FileType.any);
        if (attachment != null) {
          adapter.addAttachment(
            fileName: attachment.name,
            data: attachment.bytes,
          );
        }
      case 'Note':
      case 'Comment':
        final value = await _promptPdfText(l.editorNote);
        if (value != null) adapter.addNote(value);
      case 'Pen':
        _setEditorMode('Draw');
        _transientActionApplied = true;
      case 'Color':
        final color = await showDocumentColorPicker(
          context,
          current: adapter.color,
        );
        if (color == null) return;
        adapter.setColor(color);
        _refreshViewer();
        _transientActionApplied = true;
      case 'Thickness':
        final width = await showEditorNumberDialog(
          context,
          title: l.editorThickness,
          initialValue: adapter.strokeWidth,
          min: 1,
          max: 24,
          errorLabel: l.editorNumberRange('1', '24'),
          cancelLabel: l.cancel,
          applyLabel: l.editorApply,
        );
        if (width == null || !mounted) return;
        adapter.setStrokeWidth(width);
        _refreshViewer();
        _transientActionApplied = true;
      case 'Erase':
        if (!await _confirmPdfOperation(
          l.editorErase,
          l.pdfDeleteItemWarning,
        )) {
          return;
        }
        adapter.deleteSelected();
      case 'Apply':
        final textRegions = _pdfCanvasTool == PdfCanvasTool.markText
            ? await source.selectedTextRedactionRegions()
            : <int, List<PdfRect>>{};
        if (!mounted) return;
        try {
          adapter.validateRedactions(textRegions: textRegions);
        } on UnsupportedPdfRedaction {
          _showCapability(l.pdfRedactionUnsupported);
          return;
        }
        if (!await _confirmPdfOperation(l.editorApply, l.pdfRedactionWarning)) {
          return;
        }
        if (!mounted) return;
        if (!adapter.applyRedactions(textRegions: textRegions)) {
          _showCapability(l.pdfMarkRedactionFirst);
        }
      case 'Delete':
        if (!await _confirmPdfOperation(l.delete, l.pdfDeleteItemWarning)) {
          return;
        }
        adapter.deleteSelected();
      case 'New signature':
        final bytes = await showSignatureCaptureDialog(context);
        if (bytes != null) {
          final name = await _promptPdfText(
            l.editorNewSignature,
            confirmLabel: l.save,
          );
          if (name == null || !mounted) return;
          final signature = await _signatureRepository.save(bytes, name: name);
          _savedPdfSignatures = [signature, ..._savedPdfSignatures];
          adapter.addSignatureImage(signature.bytes);
        }
      case 'History':
        await _showSignatureHistory(adapter);
      case 'Move signature':
        final offset = await _promptPdfPair(
          l.editorMoveSignature,
          firstLabel: l.pdfHorizontalPoints,
          secondLabel: l.pdfVerticalPoints,
          firstHint: '20',
          secondHint: '0',
        );
        if (offset == null) return;
        if (!adapter.moveSelected(dx: offset.first, dy: offset.second)) {
          _showCapability(l.pdfSelectItemFirst);
        }
      case 'Resize signature':
        final size = await _promptPdfPair(
          l.editorResizeSignature,
          firstLabel: l.pdfWidthPoints,
          secondLabel: l.pdfHeightPoints,
          firstHint: '${adapter.selectedAnnotationRect?.width ?? 180}',
          secondHint: '${adapter.selectedAnnotationRect?.height ?? 70}',
          positive: true,
        );
        if (size == null) return;
        if (!adapter.resizeSelected(width: size.first, height: size.second)) {
          _showCapability(l.pdfSelectItemFirst);
        }
      case 'Search':
        final value = await _promptPdfText(
          l.editorSearch,
          confirmLabel: l.editorSearch,
        );
        if (value != null) {
          source.search(value);
          _transientActionApplied = true;
        }
      case 'Zoom in':
        await source.viewer.zoomUp();
        _transientActionApplied = true;
      case 'Zoom out':
        await source.viewer.zoomDown();
        _transientActionApplied = true;
      case 'Previous':
        if (_mode == 'Compose') {
          adapter.moveCurrentPage(adapter.activePageIndex - 1);
        } else {
          await source.previousMatch();
          _transientActionApplied = true;
        }
      case 'Next':
        if (_mode == 'Compose') {
          adapter.moveCurrentPage(adapter.activePageIndex + 1);
        } else {
          await source.nextMatch();
          _transientActionApplied = true;
        }
      case 'Accept':
        if (!await _confirmPdfOperation(l.editorFlatten, l.pdfFlattenWarning)) {
          return;
        }
        adapter.flattenAnnotations();
      case 'Rotate page':
        adapter.rotateCurrentPage();
      case 'Insert page':
        adapter.insertBlankPage();
      case 'Delete page':
        if (!await _confirmPdfOperation(l.delete, l.pdfDeletePageWarning)) {
          return;
        }
        adapter.deleteCurrentPage();
      case 'Reject':
        adapter.deleteSelected();
    }
    if (!listEquals(before, adapter.bytes)) {
      source.markViewerDirty();
      _refreshViewer();
    }
  }

  void _applyPdfArea(int pageIndex, PdfRect rect) {
    final source = _pdfSource;
    final action = _pdfAreaAction;
    if (!mounted || source == null || action == null) return;
    final adapter = source.adapter;
    adapter.activatePage(pageIndex);
    switch (action) {
      case EditorAction.highlight:
        adapter.addMarkup(
          PdfMarkupKind.highlight,
          pageIndex: pageIndex,
          rect: rect,
        );
      case EditorAction.underline:
        adapter.addMarkup(
          PdfMarkupKind.underline,
          pageIndex: pageIndex,
          rect: rect,
        );
      case EditorAction.squiggly:
        adapter.addMarkup(
          PdfMarkupKind.squiggly,
          pageIndex: pageIndex,
          rect: rect,
        );
      case EditorAction.strikeout:
        adapter.addMarkup(
          PdfMarkupKind.strikeOut,
          pageIndex: pageIndex,
          rect: rect,
        );
      case EditorAction.markText:
      case EditorAction.markArea:
      case EditorAction.redact:
        adapter.addRedaction(pageIndex: pageIndex, rect: rect);
      default:
        return;
    }
    source.markViewerDirty();
    _refreshViewer();
  }

  Future<bool> _confirmPdfOperation(String title, String message) async {
    final l = AppLocalizations.of(context);
    return await showDialog<bool>(
          context: context,
          animationStyle: AppMotion.dialog(context),
          builder: (context) => AppDialog(
            title: Text(title),
            scrollable: true,
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l.cancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(l.done),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> _showSignatureHistory(PdfEditingMutationAdapter adapter) async {
    if (_savedPdfSignatures.isEmpty) {
      _showCapability(AppLocalizations.of(context).pdfNoSignatures);
      return;
    }
    final signature = await showModalBottomSheet<SavedSignature>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            ListTile(
              leading: const AppIconifyMaterial(Icons.draw_outlined),
              title: Text(AppLocalizations.of(context).pdfSavedSignatures),
            ),
            for (final value in _savedPdfSignatures)
              ListTile(
                leading: const AppIconifyMaterial(Icons.draw_outlined),
                title: Text(value.name),
                onTap: () => Navigator.pop(context, value),
              ),
          ],
        ),
      ),
    );
    if (!mounted || signature == null) return;
    adapter.addSignatureImage(signature.bytes);
  }

  Future<({double first, double second})?> _promptPdfPair(
    String title, {
    required String firstLabel,
    required String secondLabel,
    required String firstHint,
    required String secondHint,
    bool positive = false,
  }) async {
    var invalid = false;
    final first = TextEditingController(text: firstHint);
    final second = TextEditingController(text: secondHint);
    final route = DialogRoute<({double first, double second})>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AppDialog(
          title: Text(title),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: first,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: InputDecoration(
                  labelText: firstLabel,
                  errorText: invalid
                      ? AppLocalizations.of(context).editorNumberRange(
                          positive ? '0.01' : '-1000000',
                          '1000000',
                        )
                      : null,
                ),
              ),
              TextField(
                controller: second,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
                decoration: InputDecoration(labelText: secondLabel),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(AppLocalizations.of(context).cancel),
            ),
            FilledButton(
              onPressed: () {
                final firstValue = double.tryParse(first.text.trim());
                final secondValue = double.tryParse(second.text.trim());
                if (firstValue == null ||
                    secondValue == null ||
                    !firstValue.isFinite ||
                    !secondValue.isFinite ||
                    firstValue.abs() > 1000000 ||
                    secondValue.abs() > 1000000 ||
                    (positive && (firstValue < .01 || secondValue < .01))) {
                  update(() => invalid = true);
                  return;
                }
                Navigator.pop(context, (
                  first: firstValue,
                  second: secondValue,
                ));
              },
              child: Text(AppLocalizations.of(context).editorApply),
            ),
          ],
        ),
      ),
    );
    final result = await Navigator.of(context).push(route);
    await route.completed;
    first.dispose();
    second.dispose();
    return result;
  }

  Future<({String name, Uint8List bytes})?> _pickPdfFile({
    required FileType type,
    List<String>? extensions,
  }) async {
    final result = await FilePicker.pickFiles(
      type: type,
      allowedExtensions: extensions,
      withData: true,
    );
    final PlatformFile? file = result?.files.single;
    final Uint8List? bytes = file?.bytes;
    if (file == null || bytes == null || bytes.isEmpty) return null;
    return (name: file.name, bytes: Uint8List.fromList(bytes));
  }

  Future<String?> _promptPdfText(String title, {String? confirmLabel}) async {
    final controller = TextEditingController();
    final route = DialogRoute<String>(
      context: context,
      animationStyle: AppMotion.dialog(context),
      builder: (context) => AppDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: AppLocalizations.of(context).uiEnterText,
          ),
          onSubmitted: (value) => Navigator.pop(context, value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(AppLocalizations.of(context).cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: Text(
              confirmLabel ?? AppLocalizations.of(context).editorApply,
            ),
          ),
        ],
      ),
    );
    final query = await Navigator.of(context).push(route);
    await route.completed;
    controller.dispose();
    if (query == null || query.isEmpty) return null;
    return query;
  }
}
