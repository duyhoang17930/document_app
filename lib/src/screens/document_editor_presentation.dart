part of 'non_word_document_editor_page.dart';

extension _EditorPresentationActions on _NonWordDocumentEditorPageState {
  Future<void> _handlePresentationAction(
    PresentationDocument presentation,
    String action,
  ) async {
    final parts = presentation.slidePartNames;
    if (parts.isEmpty) {
      _showCapability('This presentation has no editable slides.');
      return;
    }
    final part =
        _selectedPresentationSlide != null &&
            parts.contains(_selectedPresentationSlide)
        ? _selectedPresentationSlide!
        : parts.first;

    final selectedVisual = presentation
        .visualObjects(part)
        .where((object) => object.id == presentation.selectedObjectId)
        .firstOrNull;
    if (_mode == 'Edit' && selectedVisual?.image != null) {
      _showCapability('Select a text box to edit its text.');
      return;
    }
    if (_mode == 'Edit') {
      switch (action) {
        case 'Copy':
          await Clipboard.setData(
            ClipboardData(text: presentation.editableText(part)),
          );
          _transientActionApplied = true;
          return;
        case 'Cut':
          await Clipboard.setData(
            ClipboardData(text: presentation.editableText(part)),
          );
          _applyPresentationMutation(
            presentation,
            () => presentation.replaceSlideText(part, ''),
          );
          return;
        case 'Paste':
          final data = await Clipboard.getData(Clipboard.kTextPlain);
          final text = data?.text?.trim();
          if (text != null && text.isNotEmpty) {
            _applyPresentationMutation(
              presentation,
              () => presentation.appendSlideText(part, text),
            );
          }
          return;
        case 'Bold':
        case 'Italic':
        case 'Underline':
        case 'Strike':
          _applyPresentationMutation(
            presentation,
            () => presentation.toggleTextStyle(part, action),
          );
          return;
      }
    }

    if (_mode == 'Insert') {
      switch (action) {
        case 'Duplicate':
          _applyPresentationMutation(
            presentation,
            () =>
                _selectedPresentationSlide = presentation.duplicateSlide(part),
          );
        case 'Text':
          _applyPresentationMutation(
            presentation,
            () => presentation.insertShape(part, 'Text box'),
          );
        case 'Image':
          final image = await _pickPdfFile(
            type: FileType.custom,
            extensions: ['png', 'jpg', 'jpeg'],
          );
          if (image != null) {
            _applyPresentationMutation(
              presentation,
              () => presentation.insertImage(
                part,
                image.bytes,
                extension: image.name.split('.').last,
              ),
            );
          }
        case 'Camera':
          await _capturePresentationImage(presentation, part);
        case 'Shape':
          await _showPresentationShapePicker(presentation, part);
      }
      return;
    }

    if (_mode == 'Format') {
      if (!mounted) return;
      switch (action) {
        case 'Background':
          final color = await _promptPdfText(
            AppLocalizations.of(context).editorBackground,
            confirmLabel: AppLocalizations.of(context).done,
          );
          if (color == null) return;
          _applyPresentationMutation(
            presentation,
            () => presentation.setSlideFormat(part, background: color),
          );
        case 'Border':
          _applyPresentationMutation(
            presentation,
            () => presentation.borderSelectedObject(part),
          );
        case 'Bring forward':
          _applyPresentationMutation(
            presentation,
            () => presentation.orderSelectedObject(part, action),
          );
        case 'Send backward':
          _applyPresentationMutation(
            presentation,
            () => presentation.orderSelectedObject(part, action),
          );
        case 'Top':
          _applyPresentationMutation(
            presentation,
            () => presentation.orderSelectedObject(part, action),
          );
        case 'Bottom':
          _applyPresentationMutation(
            presentation,
            () => presentation.orderSelectedObject(part, action),
          );
      }
      return;
    }

    _showCapability('$action is not available for this presentation yet.');
  }

  Future<void> _capturePresentationImage(
    PresentationDocument presentation,
    String part,
  ) async {
    try {
      final paths = await CunningDocumentScanner.getPictures(noOfPages: 1);
      final path = paths?.firstOrNull;
      if (path == null) return;
      final bytes = await File(path).readAsBytes();
      _applyPresentationMutation(
        presentation,
        () => presentation.insertImage(part, bytes, extension: 'jpg'),
      );
    } catch (error) {
      if (mounted) _showCapability('Camera insertion failed: $error');
    }
  }

  Future<void> _showPresentationShapePicker(
    PresentationDocument presentation,
    String part,
  ) async {
    const shapes = [
      'Diamond',
      'Round speech bubble',
      'Rectangle speech bubble',
      'Pentagon',
      'Star',
      'Circle',
      'Triangle',
      'Arrow',
      'Double arrow',
      'Text box',
      'Line',
      'Arrow line',
      'Square',
      'Rounded rectangle',
    ];
    final shape = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: AppMotion.sheet(context),
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: GridView.builder(
          padding: const EdgeInsets.all(AppSpacing.lg),
          shrinkWrap: true,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 4,
            mainAxisExtent: 76,
            crossAxisSpacing: AppSpacing.sm,
            mainAxisSpacing: AppSpacing.sm,
          ),
          itemCount: shapes.length,
          itemBuilder: (context, index) => InkWell(
            borderRadius: AppRadius.button,
            onTap: () => Navigator.pop(context, shapes[index]),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: AppRadius.button,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.category_outlined),
                  const SizedBox(height: 4),
                  Text(
                    shapes[index],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (shape == null || !mounted) return;
    _applyPresentationMutation(
      presentation,
      () => presentation.insertShape(part, shape),
    );
  }

  void _applyPresentationMutation(
    PresentationDocument presentation,
    void Function() mutation,
  ) {
    final before = presentation.snapshot();
    try {
      mutation();
    } catch (_) {
      presentation.restore(before);
      rethrow;
    }
    final after = presentation.snapshot();
    if (listEquals(before.packageBytes, after.packageBytes)) return;
    _history.execute(
      CallbackEditCommand(
        onApply: () => presentation.restore(after),
        onUndo: () => presentation.restore(before),
      ),
    );
    _refreshViewer();
  }
}
