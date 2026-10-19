part of 'docx_document.dart';

extension DocxPageBreak on DocxDocument {
  /// A real inline Word page break. Table cells are refused because Word's
  /// table pagination need not honor an inline break as a new page.
  void insertPageBreak() {
    if (paragraphs.isEmpty || isInTable || selectedImageId != null) {
      throw UnsupportedError('pageBreakUnavailable');
    }
    final index = selectedParagraphIndex;
    final (start, end) = selectionRange;
    // Explicit selection offsets also handle repeated newlines and keep the
    // insertion at its exact model anchor rather than guessing from text diff.
    _replaceTrackedRange(index, start, end, '\n', record: trackChanges);
    package.patchXml('word/document.xml', (document) {
      final paragraph = _paragraphAt(document, index);
      var offset = 0;
      for (final node in _textContent(paragraph)) {
        if (offset == start && DocxDocument.isWordElement(node, 'br')) {
          final prefix = _wordAttributePrefix(node);
          node.attributes.removeWhere(
            (a) =>
                a.name.local == 'type' && a.namespaceUri == node.namespaceUri,
          );
          node.setAttribute('$prefix:type', 'page');
          return;
        }
        offset += node.name.local == 't' ? node.innerText.length : 1;
      }
      throw StateError('pageBreakInsertionFailed');
    });
    selectText(index, start + 1, start + 1, keepTyping: true);
  }
}
