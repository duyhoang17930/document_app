// ignore_for_file: invalid_use_of_protected_member

part of 'document_editor_page.dart';

extension _DocumentEditorWordActions on _DocumentEditorPageState {
  Future<void> _handleWordCut() async {
    if (!_canMutateWord) return;
    final epoch = _wordModeEpoch;
    if (_offlineWord != null) {
      final text = await _offlineWord!.selectionText();
      if (text.isEmpty) return;
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted && _canMutateWord && epoch == _wordModeEpoch) {
        _offlineWord?.deleteSelection();
      }
    } else if (_wordDocument != null) {
      final text = _wordDocument!.selectedText;
      if (text.isEmpty) return;
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted && epoch == _wordModeEpoch) {
        _editWord(() => _wordDocument!.replaceSelection(''));
      }
    }
  }

  Future<void> _handleWordCopy() async {
    final text = _offlineWord != null
        ? await _offlineWord!.selectionText()
        : _wordDocument?.selectedText ?? '';
    if (text.isNotEmpty) await Clipboard.setData(ClipboardData(text: text));
  }

  Future<void> _handleWordPaste() async {
    if (!_canMutateWord) return;
    final epoch = _wordModeEpoch;
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text;
    if (!mounted ||
        !_canMutateWord ||
        epoch != _wordModeEpoch ||
        text == null ||
        text.isEmpty) {
      return;
    }
    if (_offlineWord != null) {
      _offlineWord!.paste(text);
    } else if (_wordDocument != null) {
      _editWord(() => _wordDocument!.replaceSelection(text));
    }
  }

  void _handleWordDelete() {
    if (!_canMutateWord) return;
    if (_mode == 'Draw') {
      _drawingModel.deleteSelected();
      _commitDrawing();
      return;
    }
    if (_offlineWord != null) {
      _offlineWord!.deleteSelection();
    } else if (_wordDocument?.selectedImage != null) {
      _editWordStructure(_wordDocument!.deleteSelectedImage);
    } else if (_wordDocument != null &&
        _wordDocument!.selectedText.isNotEmpty) {
      _editWord(() => _wordDocument!.replaceSelection(''));
    }
  }
}
