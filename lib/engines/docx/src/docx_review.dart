part of 'docx_document.dart';

const _reviewKinds = {'ins', 'del', 'rPrChange', 'pPrChange'};

// Structural paragraph/row markers have the same names as text wrappers.
// Only text wrappers and the two property snapshots can be decided here.
bool _supportedReviewNode(XmlElement node) {
  if (!DocxDocument.isWordElement(node)) return false;
  final parent = node.parentElement;
  return switch (node.name.local) {
    'ins' || 'del' =>
      parent != null &&
          !{
            'rPr',
            'trPr',
            'pPr',
            'tcPr',
            'tblPr',
          }.contains(parent.name.local) &&
          node.childElements.any((e) => DocxDocument.isWordElement(e, 'r')),
    'rPrChange' =>
      parent != null &&
          DocxDocument.isWordElement(parent, 'rPr') &&
          parent.parentElement != null &&
          DocxDocument.isWordElement(parent.parentElement!, 'r'),
    'pPrChange' => parent != null && DocxDocument.isWordElement(parent, 'pPr'),
    _ => false,
  };
}

const _allReviewKinds = {
  ..._reviewKinds,
  'moveFrom',
  'moveTo',
  'moveFromRangeStart',
  'moveToRangeStart',
  'tblPrChange',
  'trPrChange',
  'tcPrChange',
  'tblGridChange',
  'sectPrChange',
  'numberingChange',
  'cellIns',
  'cellDel',
  'cellMerge',
  'customXmlInsRangeStart',
  'customXmlDelRangeStart',
  'customXmlMoveFromRangeStart',
  'customXmlMoveToRangeStart',
};

extension DocxReview on DocxDocument {
  String? _reviewPart(String role) {
    final resources = OoxmlResources(package, 'word/document.xml');
    final rel = resources.relationships.rootElement.childElements
        .where((e) => (e.getAttribute('Type') ?? '').endsWith('/$role'))
        .firstOrNull;
    return rel == null ? null : resources.resolve(rel.getAttribute('Id')!);
  }

  String _ensureReviewPart(String role, String root) {
    final existing = _reviewPart(role);
    if (existing != null) return existing;
    final resources = OoxmlResources(package, 'word/document.xml');
    var path = 'word/$role.xml';
    var suffix = 0;
    while (package.partNames.contains(path)) {
      path = 'word/$role${++suffix}.xml';
    }
    package.addPart(path, utf8.encode('<w:$root xmlns:w="$_wordNs"/>'));
    resources.ensureContentType(
      path,
      'application/vnd.openxmlformats-officedocument.wordprocessingml.$role+xml',
    );
    resources.addRelationship(
      type: '$_imageRelNs/$role',
      target: path.substring(5),
    );
    return path;
  }

  /// Render-only preference. Does not resolve revisions or alter their data.
  void hideReviewMarkupForOutput() {
    final path = _ensureReviewPart('settings', 'settings');
    package.patchXml(path, (document) {
      final root = document.rootElement;
      var view = _child(root, 'revisionView');
      if (view == null) {
        view = _newWordElement(root, 'revisionView');
        final tracking = _child(root, 'trackRevisions');
        root.children.insert(
          tracking == null ? 0 : root.children.indexOf(tracking),
          view,
        );
      }
      final prefix = _wordAttributePrefix(view);
      for (final name in [
        'markup',
        'comments',
        'insDel',
        'formatting',
        'inkAnnotations',
      ]) {
        view.attributes.removeWhere(
          (a) => a.name.local == name && a.namespaceUri == view!.namespaceUri,
        );
        view.setAttribute('$prefix:$name', '0');
      }
    });
  }

  bool get trackChanges {
    final path = _reviewPart('settings');
    if (path == null || !package.partNames.contains(path)) return false;
    final setting = _child(package.readXml(path).rootElement, 'trackRevisions');
    return setting != null && !{'0', 'false', 'off'}.contains(_val(setting));
  }

  void setTrackChanges(bool enabled) {
    if (!enabled && _reviewPart('settings') == null) return;
    final path = _ensureReviewPart('settings', 'settings');
    package.patchXml(path, (xml) {
      final root = xml.rootElement;
      final existing = _child(root, 'trackRevisions');
      if (existing != null) {
        // Preserve extension metadata on the imported setting, including when
        // disabling tracking. An explicit false value is valid Word XML.
        final prefix = _wordAttributePrefix(existing);
        existing.attributes.removeWhere(
          (attribute) =>
              attribute.name.local == 'val' &&
              attribute.namespaceUri == existing.namespaceUri,
        );
        existing.setAttribute('$prefix:val', enabled ? '1' : '0');
      } else if (enabled) {
        root.children.add(_newWordElement(root, 'trackRevisions'));
      }
    });
  }

  WordReviewState get reviewState {
    final document = xml;
    final paragraphs = document.descendants
        .whereType<XmlElement>()
        .where(DocxDocument.isWordParagraph)
        .toList();
    final changes = <WordReviewEntry>[];
    final seen = <String>{};
    final excerpts = <String, String>{};
    for (final node in document.descendants.whereType<XmlElement>()) {
      if (!_supportedReviewNode(node)) {
        continue;
      }
      final id = '${node.name.local}:${_val(node, 'id')}';
      final excerpt = node.descendants
          .whereType<XmlElement>()
          .where(
            (e) =>
                DocxDocument.isWordElement(e) &&
                {'t', 'delText', 'br'}.contains(e.name.local),
          )
          .map(
            (e) => e.name.local == 'br'
                ? (_val(e, 'type') == 'page' ? '\f' : '\n')
                : e.innerText,
          )
          .join();
      excerpts.update(id, (value) => value + excerpt, ifAbsent: () => excerpt);
      if (!seen.add(id)) continue;
      final paragraph = node.ancestors
          .whereType<XmlElement>()
          .where(DocxDocument.isWordParagraph)
          .firstOrNull;
      changes.add(
        WordReviewEntry(
          id: id,
          kind: node.name.local,
          author: _val(node, 'author') ?? '',
          date: _val(node, 'date') ?? '',
          text: node.descendants
              .whereType<XmlElement>()
              .where(
                (e) =>
                    DocxDocument.isWordElement(e) &&
                    {'t', 'delText', 'br'}.contains(e.name.local),
              )
              .map(
                (e) => e.name.local == 'br'
                    ? (_val(e, 'type') == 'page' ? '\f' : '\n')
                    : e.innerText,
              )
              .join(),
          paragraph: paragraph == null ? -1 : paragraphs.indexOf(paragraph),
        ),
      );
    }
    return WordReviewState(
      tracking: trackChanges,
      hasUnsupportedChanges: !canDecideAllChanges,
      showChanges: showReviewChanges,
      author: reviewAuthor,
      changes: changes
          .map(
            (e) => WordReviewEntry(
              id: e.id,
              kind: e.kind,
              author: e.author,
              date: e.date,
              paragraph: e.paragraph,
              text: excerpts[e.id] ?? e.text,
            ),
          )
          .toList(),
      comments: reviewComments,
      activeCommentId: activeCommentId,
      activeChangeId: activeChangeId,
    );
  }

  void selectReviewChange(String id) {
    final entry = reviewState.changes.where((e) => e.id == id).firstOrNull;
    if (entry == null || entry.paragraph < 0) {
      throw StateError('reviewSelection');
    }
    final paragraph = paragraphs[entry.paragraph];
    var offset = 0;
    int? start, end;
    void visit(XmlElement node) {
      if (!DocxDocument.isWordElement(node)) return;
      final match = '${node.name.local}:${_val(node, 'id')}' == id;
      final propertyMatch = node.childElements.any(
        (e) =>
            {'rPr', 'pPr'}.contains(e.name.local) &&
            e.childElements.any(
              (c) => '${c.name.local}:${_val(c, 'id')}' == id,
            ),
      );
      if (match || propertyMatch) start ??= offset;
      if (node.name.local == 't') offset += node.innerText.length;
      if ({'tab', 'br', 'cr'}.contains(node.name.local)) offset++;
      if (node.name.local != 'del' && !node.name.local.endsWith('PrChange')) {
        for (final child in node.childElements) {
          visit(child);
        }
      }
      if (match || propertyMatch) end = offset;
    }

    visit(paragraph);
    activeChangeId = id;
    activeCommentId = null;
    selectText(entry.paragraph, start ?? 0, end ?? start ?? 0);
  }

  void decideChange(String id, {required bool accept}) {
    if (!reviewState.changes.any((e) => e.id == id)) {
      throw StateError('reviewSelection');
    }
    package.patchXml('word/document.xml', (document) {
      final nodes = document.descendants
          .whereType<XmlElement>()
          .where(
            (e) =>
                _supportedReviewNode(e) &&
                '${e.name.local}:${_val(e, 'id')}' == id,
          )
          .toList()
          .reversed;
      for (final node in nodes) {
        if (node.parent == null) continue;
        final kind = node.name.local;
        if (kind.endsWith('PrChange')) {
          final properties = node.parentElement!;
          final original = _child(node, kind == 'rPrChange' ? 'rPr' : 'pPr');
          if (accept) {
            node.parent!.children.remove(node);
          } else {
            properties.children.clear();
            properties.children.addAll(
              original?.children.map((e) => e.copy()) ?? [],
            );
          }
        } else {
          final keep = kind == 'ins' ? accept : !accept;
          if (keep) {
            for (final text
                in node.descendants
                    .whereType<XmlElement>()
                    .where((e) => DocxDocument.isWordElement(e, 'delText'))
                    .toList()) {
              final parent = text.parent!;
              final restored = _newWordElement(text, 't')
                ..innerText = text.innerText;
              restored.setAttribute('xml:space', 'preserve');
              parent.children[parent.children.indexOf(text)] = restored;
            }
          }
          final parent = node.parent!;
          final index = parent.children.indexOf(node);
          parent.children.replaceRange(
            index,
            index + 1,
            keep
                ? node.children.map((e) => e.copy())
                : _collapsedCommentAnchors(node),
          );
        }
      }
    });
    activeChangeId = null;
  }

  // Keep comment ranges/references when their text disappears. They become
  // caret anchors at the removed content's original position.
  List<XmlNode> _collapsedCommentAnchors(XmlElement node) => node.descendants
      .whereType<XmlElement>()
      .where(
        (e) =>
            DocxDocument.isWordElement(e) &&
            {
              'commentRangeStart',
              'commentRangeEnd',
              'commentReference',
            }.contains(e.name.local),
      )
      .map<XmlNode>(
        (e) => e.name.local == 'commentReference'
            ? (_newWordElement(node, 'r')..children.add(e.copy()))
            : e.copy(),
      )
      .toList();

  /// Refuse document-wide decisions before touching any part if any story has
  /// revisions that the desktop engine cannot safely resolve.
  bool get canDecideAllChanges {
    for (final path in package.partNames.where((p) => p.endsWith('.xml'))) {
      final source = package.readXml(path);
      for (final node in source.descendants.whereType<XmlElement>()) {
        if (DocxDocument.isWordElement(node) &&
            _allReviewKinds.contains(node.name.local) &&
            (path != 'word/document.xml' || !_supportedReviewNode(node))) {
          return false;
        }
      }
    }
    return true;
  }

  void decideAllChanges({required bool accept}) {
    if (!canDecideAllChanges) throw UnsupportedError('reviewUnsupported');
    // Re-read after each decision: deciding outer revisions can remove children.
    while (reviewState.changes.isNotEmpty) {
      decideChange(reviewState.changes.last.id, accept: accept);
    }
  }

  int _nextReviewId(XmlDocument document) =>
      document.descendants
          .whereType<XmlElement>()
          .where(DocxDocument.isWordElement)
          .map((e) => int.tryParse(_val(e, 'id') ?? '') ?? -1)
          .fold<int>(-1, (a, b) => a > b ? a : b) +
      1;

  XmlElement _revision(XmlElement template, String kind, int id) {
    final node = _newWordElement(template, kind);
    final prefix = _wordAttributePrefix(node);
    for (final entry in {
      'id': '$id',
      'author': reviewAuthor,
      'date': DateTime.now().toUtc().toIso8601String(),
    }.entries) {
      node.attributes.add(
        XmlAttribute(XmlName(entry.key, prefix), entry.value),
      );
    }
    return node;
  }

  void _recordPropertyChange(XmlElement owner, String container) {
    if (!trackChanges) return;
    var properties = _child(owner, container);
    properties ??= _newWordElement(owner, container);
    if (properties.parent == null) owner.children.insert(0, properties);
    if (_child(properties, '${container}Change') != null) return;
    final change = _revision(
      owner,
      '${container}Change',
      _nextReviewId(owner.document!),
    );
    change.children.add(properties.copy());
    properties.children.add(change);
  }
}
