part of 'docx_document.dart';

extension _DocxReviewText on DocxDocument {
  void _replaceTrackedText(int index, String before, String value) {
    var start = 0;
    while (start < before.length &&
        start < value.length &&
        before[start] == value[start]) {
      start++;
    }
    bool splitsScalar(String text, int index) =>
        index > 0 &&
        index < text.length &&
        text.codeUnitAt(index - 1) >= 0xd800 &&
        text.codeUnitAt(index - 1) <= 0xdbff &&
        text.codeUnitAt(index) >= 0xdc00 &&
        text.codeUnitAt(index) <= 0xdfff;
    if (splitsScalar(before, start) || splitsScalar(value, start)) start--;
    var end = before.length, newEnd = value.length;
    while (end > start &&
        newEnd > start &&
        before[end - 1] == value[newEnd - 1]) {
      end--;
      newEnd--;
    }
    if (splitsScalar(before, end) || splitsScalar(value, newEnd)) {
      end++;
      newEnd++;
    }
    _replaceTrackedRange(index, start, end, value.substring(start, newEnd));
  }

  void _replaceTrackedRange(
    int index,
    int start,
    int end,
    String inserted, {
    bool record = true,
  }) {
    final newEnd = start + inserted.length;
    package.patchXml('word/document.xml', (document) {
      final paragraph = _paragraphAt(document, index);
      final selected = _runsInRange(paragraph, start, end);
      final id = _nextReviewId(document);
      // Insert before removing the old content so the original character anchor
      // and run formatting remain available, including inside hyperlinks.
      if (inserted.isNotEmpty) {
        final template = selected.firstOrNull ?? _runs(paragraph).lastOrNull;
        final run = _newWordElement(paragraph, 'r');
        final properties = _child(template, 'rPr')?.copy();
        if (properties != null) {
          properties.children.removeWhere(
            (e) =>
                e is XmlElement && DocxDocument.isWordElement(e, 'rPrChange'),
          );
          run.children.add(properties);
        }
        for (final property in _typingProperties.entries) {
          _setProperty(run, 'rPr', property.key, property.value);
        }
        run.children.addAll(
          _textNodes(_newWordElement(paragraph, 't'), inserted),
        );
        final insertion = record
            ? (_revision(paragraph, 'ins', id)..children.add(run))
            : run;
        insertWordRunAtOffset(paragraph, insertion, start);
      }
      for (final run in selected) {
        // Removing text that this author just inserted cancels that insertion.
        final ownInsertion = run.ancestors
            .whereType<XmlElement>()
            .where(
              (e) =>
                  DocxDocument.isWordElement(e, 'ins') &&
                  _val(e, 'author') == reviewAuthor,
            )
            .firstOrNull;
        final parent = run.parent!;
        final position = parent.children.indexOf(run);
        parent.children.replaceRange(
          position,
          position + 1,
          _reviewRunFragments(
            run,
            paragraph,
            id + 1,
            !record || ownInsertion != null,
          ),
        );
        if (ownInsertion != null && ownInsertion.childElements.isEmpty) {
          ownInsertion.parent!.children.remove(ownInsertion);
        }
      }
    });
    selectText(index, newEnd, newEnd, keepTyping: true);
  }

  // A run may contain both text and a drawing, field or comment reference.
  // Track only the removed text; keep other contents in their original order.
  List<XmlNode> _reviewRunFragments(
    XmlElement run,
    XmlElement paragraph,
    int id,
    bool cancelInsertion,
  ) {
    final result = <XmlNode>[];
    final properties = _child(run, 'rPr');
    XmlElement? deleted;
    XmlElement fragment(XmlNode content) {
      final copy = run.copy()..children.clear();
      if (properties != null) copy.children.add(properties.copy());
      copy.children.add(content);
      return copy;
    }

    for (final child in run.children) {
      if (child is XmlElement && DocxDocument.isWordElement(child, 'rPr')) {
        continue;
      }
      final text =
          child is XmlElement &&
          DocxDocument.isWordElement(child) &&
          {'t', 'tab', 'br', 'cr'}.contains(child.name.local);
      if (text) {
        if (cancelInsertion) continue;
        if (deleted == null) {
          deleted = _revision(paragraph, 'del', id);
          result.add(deleted);
        }
        final content = child.name.local == 't'
            ? (_newWordElement(child, 'delText')..innerText = child.innerText)
            : child.copy();
        if (child.name.local == 't') {
          content.setAttribute('xml:space', 'preserve');
        }
        deleted.children.add(fragment(content));
      } else {
        deleted = null;
        result.add(child is XmlElement ? fragment(child.copy()) : child.copy());
      }
    }
    return result;
  }
}
