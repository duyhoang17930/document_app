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
        final value = await _promptPdfText('Insert text');
        if (value != null) adapter.addFreeText(value);
      case 'Image':
        final image = await _pickPdfFile(
          type: FileType.custom,
          extensions: ['png', 'jpg', 'jpeg'],
        );
        if (image != null) adapter.addImage(image.bytes);
      case 'Link':
        final value = await _promptPdfText('Insert link URL');
        if (value != null) adapter.addLink(value);
      case 'Stamp':
        final value = await _promptPdfText('Insert stamp text');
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
        final value = await _promptPdfText('Insert note');
        if (value != null) adapter.addNote(value);
      case 'Pen':
        final strokes = await showInkCaptureDialog(context);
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
        final color = await showDocumentColorPicker(context);
        if (color == null) return;
        adapter.setColor(color);
        _transientActionApplied = true;
      case 'Thickness':
        final value = await _promptPdfText(l.editorThickness);
        if (value == null) return;
        final width = double.tryParse(value);
        if (width == null || !width.isFinite || width < 1 || width > 24) {
          throw ArgumentError('Width');
        }
        adapter.setStrokeWidth(width);
        _transientActionApplied = true;
      case 'Erase':
        adapter.deleteSelected();
      case 'Highlight':
        adapter.addMarkup(PdfMarkupKind.highlight);
      case 'Underline':
        adapter.addMarkup(PdfMarkupKind.underline);
      case 'Strikeout':
        adapter.addMarkup(PdfMarkupKind.strikeOut);
      case 'Redact':
        adapter.addRedaction();
      case 'Apply':
        if (!await _confirmPdfOperation(l.editorApply)) {
          return;
        }
        if (!adapter.applyRedactions()) {
          _showCapability('Mark a PDF area for redaction first.');
        }
      case 'Delete':
        adapter.deleteSelected();
      case 'New signature':
        final bytes = await showSignatureCaptureDialog(context);
        if (bytes != null) {
          final name = await _promptPdfText(
            'Save signature as',
            confirmLabel: 'Save and insert',
          );
          if (name == null || !mounted) return;
          final signature = await _signatureRepository.save(bytes, name: name);
          _savedPdfSignatures = [signature, ..._savedPdfSignatures];
          adapter.addImage(signature.bytes);
        }
      case 'History':
        await _showSignatureHistory(adapter);
      case 'Move signature':
        final offset = await _promptPdfPair(
          'Move selected annotation',
          firstLabel: 'Horizontal points',
          secondLabel: 'Vertical points',
          firstHint: '20',
          secondHint: '0',
        );
        if (offset == null) return;
        if (!adapter.moveSelected(dx: offset.first, dy: offset.second)) {
          _showCapability('Select an inserted PDF item before moving it.');
        }
      case 'Resize signature':
        final size = await _promptPdfPair(
          'Resize selected annotation',
          firstLabel: 'Width in points',
          secondLabel: 'Height in points',
          firstHint: '180',
          secondHint: '70',
        );
        if (size == null) return;
        if (!adapter.resizeSelected(width: size.first, height: size.second)) {
          _showCapability('Select an inserted PDF item before resizing it.');
        }
      case 'Search':
        final value = await _promptPdfText(
          'Search PDF',
          confirmLabel: 'Search',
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
        }
      case 'Next':
        if (_mode == 'Compose') {
          adapter.moveCurrentPage(adapter.activePageIndex + 1);
        } else {
          await source.nextMatch();
        }
      case 'Accept':
        if (!await _confirmPdfOperation(l.editorFlatten)) {
          return;
        }
        adapter.flattenAnnotations();
      case 'Rotate page':
        adapter.rotateCurrentPage();
      case 'Insert page':
        adapter.insertBlankPage();
      case 'Delete page':
        if (!await _confirmPdfOperation(l.delete)) {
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

  Future<bool> _confirmPdfOperation(String title) async {
    final l = AppLocalizations.of(context);
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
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
      _showCapability('No saved signatures are available offline.');
      return;
    }
    final signature = await showModalBottomSheet<SavedSignature>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            const ListTile(
              leading: Icon(Icons.draw_outlined),
              title: Text('Saved signatures'),
            ),
            for (final value in _savedPdfSignatures)
              ListTile(
                leading: const Icon(Icons.draw_outlined),
                title: Text(value.name),
                onTap: () => Navigator.pop(context, value),
              ),
          ],
        ),
      ),
    );
    if (!mounted || signature == null) return;
    adapter.addImage(signature.bytes);
  }

  Future<({double first, double second})?> _promptPdfPair(
    String title, {
    required String firstLabel,
    required String secondLabel,
    required String firstHint,
    required String secondHint,
  }) async {
    final first = TextEditingController(text: firstHint);
    final second = TextEditingController(text: secondHint);
    final route = DialogRoute<({double first, double second})>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: first,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
                signed: true,
              ),
              decoration: InputDecoration(labelText: firstLabel),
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
              if (firstValue == null || secondValue == null) return;
              Navigator.pop(context, (first: firstValue, second: secondValue));
            },
            child: Text(AppLocalizations.of(context).editorApply),
          ),
        ],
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

  Future<String?> _promptPdfText(
    String title, {
    String confirmLabel = 'Insert',
  }) async {
    final controller = TextEditingController();
    final route = DialogRoute<String>(
      context: context,
      builder: (context) => AlertDialog(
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
            child: Text(confirmLabel),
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
