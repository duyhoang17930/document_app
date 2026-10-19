part of 'docx_document.dart';

extension DocxComments on DocxDocument {
  List<WordReviewEntry> get reviewComments {
    final path = _reviewPart('comments');
    if (path == null || !package.partNames.contains(path)) return [];
    final paragraphs = this.paragraphs;
    return package
        .readXml(path)
        .rootElement
        .childElements
        .where((e) => DocxDocument.isWordElement(e, 'comment'))
        .map((e) {
          final id = _val(e, 'id') ?? '';
          final paragraph = paragraphs.indexWhere(
            (p) => p.descendants.whereType<XmlElement>().any(
              (n) =>
                  DocxDocument.isWordElement(n, 'commentRangeStart') &&
                  _val(n, 'id') == id,
            ),
          );
          return WordReviewEntry(
            id: id,
            kind: 'comment',
            author: _val(e, 'author') ?? '',
            date: _val(e, 'date') ?? '',
            text: e.childElements
                .where((node) => DocxDocument.isWordElement(node, 'p'))
                .map(DocxDocument.paragraphText)
                .join('\n'),
            paragraph: paragraph,
            anchorText: _commentAnchorText(id),
          );
        })
        .toList();
  }

  String _commentAnchorText(String id) {
    final buffer = StringBuffer();
    var inside = false;
    for (final node in xml.descendants.whereType<XmlElement>()) {
      if (!DocxDocument.isWordElement(node)) continue;
      if (node.name.local == 'commentRangeStart' && _val(node, 'id') == id) {
        inside = true;
      }
      if (node.name.local == 'commentRangeEnd' && _val(node, 'id') == id) break;
      if (inside &&
          node.name.local == 't' &&
          !node.ancestors.whereType<XmlElement>().any(
            (e) => DocxDocument.isWordElement(e, 'del'),
          )) {
        buffer.write(node.innerText);
      }
    }
    return buffer.toString();
  }

  String addReviewComment(String text) {
    if (text.trim().isEmpty || text.length > 20000 || paragraphs.isEmpty) {
      throw StateError('reviewSelection');
    }
    final path = _ensureReviewPart('comments', 'comments');
    final id =
        package
            .readXml(path)
            .rootElement
            .childElements
            .map((e) => int.tryParse(_val(e, 'id') ?? '') ?? -1)
            .fold<int>(-1, (a, b) => a > b ? a : b) +
        1;
    final (start, end) = selectionRange;
    package.patchXml('word/document.xml', (document) {
      final paragraph = _paragraphAt(document, selectedParagraphIndex);
      XmlElement marker(String name) {
        final node = _newWordElement(paragraph, name);
        node.attributes.add(
          XmlAttribute(XmlName('id', _wordAttributePrefix(node)), '$id'),
        );
        return node;
      }

      final finish = marker('commentRangeEnd');
      final reference = _newWordElement(paragraph, 'r')
        ..children.add(marker('commentReference'));
      if (start == end) {
        insertWordRunAtOffset(paragraph, finish, end);
        final parent = finish.parent!;
        final position = parent.children.indexOf(finish);
        parent.children.insert(position, marker('commentRangeStart'));
        parent.children.insert(position + 2, reference);
      } else {
        insertWordRunAtOffset(paragraph, finish, end);
        finish.parent!.children.insert(
          finish.parent!.children.indexOf(finish) + 1,
          reference,
        );
        insertWordRunAtOffset(paragraph, marker('commentRangeStart'), start);
      }
    });
    package.patchXml(path, (document) {
      final comment = _revision(document.rootElement, 'comment', id);
      final run = _newWordElement(comment, 'r')
        ..children.addAll(
          _textNodes(_newWordElement(comment, 't'), text.trim()),
        );
      comment.children.add(_newWordElement(comment, 'p')..children.add(run));
      document.rootElement.children.add(comment);
    });
    activeCommentId = '$id';
    return '$id';
  }

  void editReviewComment(String id, String text) {
    if (text.trim().isEmpty || text.length > 20000) {
      throw StateError('reviewSelection');
    }
    final path = _reviewPart('comments');
    if (path == null) throw StateError('reviewSelection');
    package.patchXml(path, (document) {
      final comment = document.rootElement.childElements
          .where(
            (e) =>
                DocxDocument.isWordElement(e, 'comment') && _val(e, 'id') == id,
          )
          .firstOrNull;
      if (comment == null) throw StateError('reviewSelection');
      final content = _newWordElement(comment, 'p')
        ..children.add(
          _newWordElement(comment, 'r')
            ..children.addAll(
              _textNodes(_newWordElement(comment, 't'), text.trim()),
            ),
        );
      // Keep identity, creation time, and extension attributes.
      comment.children.removeWhere(
        (e) => e is XmlElement && DocxDocument.isWordElement(e, 'p'),
      );
      comment.children.add(content);
    });
  }

  void deleteReviewComment(String id) {
    if (!reviewComments.any((c) => c.id == id)) {
      throw StateError('reviewSelection');
    }
    // Deleting a threaded/modern comment requires repairing its extension
    // graph. Desktop preserves that graph and fails before mutation.
    if ([
      'commentsExtended',
      'commentsIds',
      'commentsExtensible',
    ].any((role) => _reviewPart(role) != null)) {
      throw UnsupportedError('reviewUnsupported');
    }
    package.patchXml(_reviewPart('comments')!, (document) {
      document.rootElement.children.removeWhere(
        (e) =>
            e is XmlElement &&
            DocxDocument.isWordElement(e, 'comment') &&
            _val(e, 'id') == id,
      );
    });
    for (final path
        in package.partNames.where((p) => p.endsWith('.xml')).toList()) {
      package.patchXml(path, (document) {
        final markers = document.descendants
            .whereType<XmlElement>()
            .where(
              (e) =>
                  DocxDocument.isWordElement(e) &&
                  {
                    'commentRangeStart',
                    'commentRangeEnd',
                    'commentReference',
                  }.contains(e.name.local) &&
                  _val(e, 'id') == id,
            )
            .toList();
        for (final marker in markers) {
          marker.parent?.children.remove(marker);
        }
      });
    }
    activeCommentId = null;
  }

  void selectReviewComment(String id) {
    final comment = reviewComments.where((e) => e.id == id).firstOrNull;
    if (comment == null) throw StateError('reviewSelection');
    activeCommentId = id;
    if (comment.paragraph >= 0) {
      final paragraph = paragraphs[comment.paragraph];
      var offset = 0, start = 0, end = 0;
      void visit(XmlElement node) {
        if (!DocxDocument.isWordElement(node)) return;
        if (node.name.local == 'commentRangeStart' && _val(node, 'id') == id) {
          start = offset;
        }
        if (node.name.local == 'commentRangeEnd' && _val(node, 'id') == id) {
          end = offset;
        }
        if (node.name.local == 't') offset += node.innerText.length;
        if ({'tab', 'br', 'cr'}.contains(node.name.local)) offset++;
        if (node.name.local != 'del') {
          for (final child in node.childElements) {
            visit(child);
          }
        }
      }

      visit(paragraph);
      selectText(comment.paragraph, start, end);
    }
  }
}
