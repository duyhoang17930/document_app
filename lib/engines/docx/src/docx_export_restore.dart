import 'package:xml/xml.dart';

import 'docx_export_xml.dart';

const _paragraphNamespace =
    'http://schemas.microsoft.com/office/word/2010/wordml';

bool _word(XmlElement element, String name) =>
    wordNamespaces.contains(element.namespaceUri) && element.name.local == name;

/// Preserve the exact source field instruction when the exporter has only
/// trimmed its surrounding whitespace. Changed field commands remain guarded.
void restoreFieldWhitespace(XmlDocument source, XmlDocument exported) {
  final targets = <String, List<XmlElement>>{};
  for (final p in exported.descendants.whereType<XmlElement>().where(
    (e) => _word(e, 'p'),
  )) {
    final id = p.getAttribute('paraId', namespace: _paragraphNamespace);
    if (id != null) (targets[id] ??= []).add(p);
  }
  for (final p in source.descendants.whereType<XmlElement>().where(
    (e) => _word(e, 'p'),
  )) {
    final id = p.getAttribute('paraId', namespace: _paragraphNamespace);
    final matches = targets[id];
    if (matches == null || matches.length != 1) continue;
    final before = p.descendants
        .whereType<XmlElement>()
        .where((e) => _word(e, 'instrText'))
        .toList();
    final after = matches.single.descendants
        .whereType<XmlElement>()
        .where((e) => _word(e, 'instrText'))
        .toList();
    if (before.length != after.length) continue;
    for (var i = 0; i < before.length; i++) {
      if (before[i].innerText.trim() == after[i].innerText.trim() &&
          before[i].children.every((e) => e is XmlText) &&
          after[i].children.every((e) => e is XmlText)) {
        final target = after[i];
        final parent = target.parent!;
        parent.children[parent.children.indexOf(target)] = copyDocxElement(
          before[i],
        );
      }
    }
  }
}

/// Retain namespace bindings when an opaque property is moved between trees.
XmlElement copyDocxElement(XmlElement element) {
  final copy = element.copy();
  for (final scope in element.ancestors.whereType<XmlElement>()) {
    for (final attribute in scope.attributes) {
      if ((attribute.name.prefix == 'xmlns' ||
              attribute.name.qualified == 'xmlns') &&
          copy.getAttribute(attribute.name.qualified) == null) {
        copy.attributes.add(attribute.copy());
      }
    }
  }
  return copy;
}

/// Word's Mac numbering cleanup marker is not projected into the editor.
/// Retain that original metadata alongside the newly exported list definitions.
void restoreNumberingMetadata(XmlDocument source, XmlDocument exported) {
  if (!_word(source.rootElement, 'numbering') ||
      !_word(exported.rootElement, 'numbering')) {
    return;
  }
  for (final marker in source.rootElement.childElements.where(
    (e) => _word(e, 'numIdMacAtCleanup'),
  )) {
    if (!exported.rootElement.childElements.any(
      (e) => _word(e, 'numIdMacAtCleanup'),
    )) {
      exported.rootElement.children.add(copyDocxElement(marker));
    }
  }
}

/// SuperDoc retains the current grid but drops its historical revision. Put
/// that opaque history back only when stable paragraph identities identify
/// the same table unambiguously. Never match tables by their changing index.
void restoreTableGridHistory(XmlDocument source, XmlDocument exported) {
  final sourceParagraphs = <String, List<XmlElement>>{};
  for (final p in source.descendants.whereType<XmlElement>().where(
    (e) => _word(e, 'p'),
  )) {
    final id = p.getAttribute('paraId', namespace: _paragraphNamespace);
    if (id != null) (sourceParagraphs[id] ??= []).add(p);
  }
  final paragraphs = <String, List<XmlElement>>{};
  for (final p in exported.descendants.whereType<XmlElement>().where(
    (e) => _word(e, 'p'),
  )) {
    final id = p.getAttribute('paraId', namespace: _paragraphNamespace);
    if (id != null) (paragraphs[id] ??= []).add(p);
  }
  for (final table in source.descendants.whereType<XmlElement>().where(
    (e) => _word(e, 'tbl'),
  )) {
    final grid = table.childElements
        .where((e) => _word(e, 'tblGrid'))
        .firstOrNull;
    if (grid == null) continue;
    final history = grid.childElements
        .where((e) => _word(e, 'tblGridChange'))
        .toList();
    if (history.isEmpty) continue;
    final matches = <XmlElement>{};
    var ambiguous = false;
    for (final p in table.descendants.whereType<XmlElement>().where(
      (e) =>
          _word(e, 'p') &&
          identical(
            e.ancestors
                .whereType<XmlElement>()
                .where((a) => _word(a, 'tbl'))
                .firstOrNull,
            table,
          ),
    )) {
      final id = p.getAttribute('paraId', namespace: _paragraphNamespace);
      if (id == null) continue;
      if (sourceParagraphs[id]?.length != 1) {
        ambiguous = true;
        break;
      }
      final candidates = paragraphs[id];
      if (candidates == null || candidates.isEmpty) continue;
      for (final candidate in candidates) {
        final owner = candidate.ancestors
            .whereType<XmlElement>()
            .where((e) => _word(e, 'tbl'))
            .firstOrNull;
        if (owner == null) {
          ambiguous = true;
          break;
        }
        matches.add(owner);
      }
      if (ambiguous) break;
    }
    if (ambiguous || matches.length != 1) continue;
    final targetGrid = matches.single.childElements
        .where((e) => _word(e, 'tblGrid'))
        .firstOrNull;
    if (targetGrid == null ||
        targetGrid.childElements.any((e) => _word(e, 'tblGridChange'))) {
      continue;
    }
    for (final revision in history) {
      final copy = revision.copy();
      // Preserve all namespace bindings used by opaque revision children.
      for (final ancestor in revision.ancestors.whereType<XmlElement>()) {
        for (final attribute in ancestor.attributes) {
          if ((attribute.name.prefix == 'xmlns' ||
                  attribute.name.qualified == 'xmlns') &&
              copy.getAttribute(attribute.name.qualified) == null) {
            copy.attributes.add(attribute.copy());
          }
        }
      }
      targetGrid.children.add(copy);
    }
  }
}
