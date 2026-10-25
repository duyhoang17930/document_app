part of 'non_word_document_editor_page.dart';

extension _EditorPresentationActions on _NonWordDocumentEditorPageState {
  PresentationVisual? get _selectedSlideVisual {
    final document = _presentationDocument;
    final part =
        _selectedPresentationSlide ?? document?.slidePartNames.firstOrNull;
    if (document == null || part == null) return null;
    return document
        .visualObjects(part)
        .where((o) => o.id == document.selectedObjectId)
        .firstOrNull;
  }

  Future<void> _formatPresentationText(String kind, Object value) async {
    final document = _presentationDocument;
    final part = _selectedPresentationSlide;
    final selected = _selectedSlideVisual;
    if (document == null ||
        part == null ||
        selected == null ||
        !_supports(EditorAction.bold)) {
      return;
    }
    String? color;
    if (kind == 'color' || kind == 'fill') {
      final result = await showDocumentColorPicker(
        context,
        current: _editorColor(
          kind == 'color' ? selected.fontColor : selected.fill,
        ),
        title: kind == 'fill'
            ? AppLocalizations.of(context).editorBackground
            : AppLocalizations.of(context).editorTextColor,
      );
      if (result == null ||
          !mounted ||
          document.selectedObjectId != selected.id ||
          _selectedPresentationSlide != part) {
        return;
      }
      color = editorColorHex(result);
    }
    _applyPresentationMutation(document, () {
      if (kind == 'delete') {
        document.deleteSelectedObject(part);
        return;
      }
      document.formatSelectedText(
        part,
        fontFamily: kind == 'font' ? value as String : null,
        fontSize: kind == 'size' ? (value as num).toDouble() : null,
        color: kind == 'color' ? color : null,
        fill: kind == 'fill' ? color : null,
        alignment: kind == 'align' ? value as String : null,
      );
    });
  }

  Future<void> _handlePresentationAction(
    PresentationDocument presentation,
    String action,
  ) async {
    final l = AppLocalizations.of(context);
    final parts = presentation.slidePartNames;
    if (parts.isEmpty) {
      _showCapability(AppLocalizations.of(context).unsupportedMessage);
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
      _showCapability(AppLocalizations.of(context).editorSelectObject);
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
          final background = presentation.slideFormatFor(part).background;
          final current = switch (background) {
            'white' => Colors.white,
            'blue' => const Color(0xffDBEAFE),
            'yellow' => const Color(0xffFEF3C7),
            'green' => const Color(0xffDCFCE7),
            _ => _editorColor(background),
          };
          final color = await showDocumentColorPicker(
            context,
            current: current,
            title: AppLocalizations.of(context).editorBackground,
          );
          if (color == null || !mounted) return;
          _applyPresentationMutation(
            presentation,
            () => presentation.setSlideFormat(
              part,
              background: editorColorHex(color),
            ),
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

    if (mounted) _showCapability(l.unsupportedMessage);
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
    } catch (_) {
      if (mounted) {
        _showCapability(
          AppLocalizations.of(context).actionFailed,
          kind: AppAnnouncementKind.error,
        );
      }
    }
  }

  Future<void> _showPresentationShapePicker(
    PresentationDocument presentation,
    String part,
  ) async {
    final shape = await showPresentationShapePicker(context);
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
