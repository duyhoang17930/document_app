part of 'non_word_document_editor_page.dart';

extension _EditorPdfActions on _NonWordDocumentEditorPageState {
  Future<void> _handlePdfAction(String action) async {
    final source = _pdfSource;
    if (source == null) return;
    final adapter = source.adapter;
    final before = adapter.bytes;
    final l = AppLocalizations.of(context);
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
        final strokes = await showInkCaptureDialog(
          context,
          color: adapter.color,
          strokeWidth: adapter.strokeWidth,
        );
        if (strokes != null) {
          final page = adapter.pageCropBox();
          final target =
              adapter.placement ??
              PdfRect(
                page.left + 36,
                page.bottom + page.height * 0.45,
                page.right - 36,
                page.bottom + page.height * 0.75,
              );
          final width = 1.0;
          final height = 1.0;
          adapter.addInk(
            rect: target,
            strokes: [
              for (final stroke in strokes)
                [
                  for (final point in stroke)
                    (
                      target.left + point.dx / width * target.width,
                      target.top - point.dy / height * target.height,
                    ),
                ],
            ],
          );
        }
      case 'Color':
        final color = await showDocumentColorPicker(
          context,
          current: adapter.color,
        );
        if (color == null) return;
        adapter.setColor(color);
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
        _transientActionApplied = true;
      case 'Erase':
        if (!await _confirmPdfOperation(
          l.editorErase,
          l.pdfDeleteItemWarning,
        )) {
          return;
        }
        adapter.deleteSelected();
      case 'Highlight':
        adapter.addMarkup(PdfMarkupKind.highlight);
      case 'Underline':
        adapter.addMarkup(PdfMarkupKind.underline);
      case 'Squiggly':
        adapter.addMarkup(PdfMarkupKind.squiggly);
      case 'Strikeout':
        adapter.addMarkup(PdfMarkupKind.strikeOut);
      case 'Redact':
      case 'Mark text':
      case 'Mark area':
        adapter.addRedaction();
      case 'Apply':
        if (!await _confirmPdfOperation(l.editorApply, l.pdfRedactionWarning)) {
          return;
        }
        if (!adapter.applyRedactions()) {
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
