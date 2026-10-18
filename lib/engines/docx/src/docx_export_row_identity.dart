import 'package:xml/xml.dart';

import 'docx_export_xml.dart';

const _w14 = 'http://schemas.microsoft.com/office/word/2010/wordml';
bool _word(XmlElement e, String name) =>
    wordNamespaces.contains(e.namespaceUri) && e.name.local == name;
XmlElement? _row(XmlElement p) => p.ancestors
    .whereType<XmlElement>()
    .where((e) => _word(e, 'tr'))
    .firstOrNull;

/// The mobile exporter can regenerate a table row's w14:paraId. Restore only
/// that identity when stable paragraph IDs identify a single surviving row.
/// Ambiguous, split, merged, and deleted rows remain subject to the guard.
void restoreTableRowIdentities(XmlDocument source, XmlDocument exported) {
  Map<String, List<XmlElement>> paragraphs(XmlDocument doc) {
    final result = <String, List<XmlElement>>{};
    for (final p in doc.descendants.whereType<XmlElement>().where(
      (e) => _word(e, 'p'),
    )) {
      final id = p.getAttribute('paraId', namespace: _w14);
      if (id != null) (result[id] ??= []).add(p);
    }
    return result;
  }

  final before = paragraphs(source), after = paragraphs(exported);
  final candidates = <XmlElement, XmlElement>{};
  for (final row in source.descendants.whereType<XmlElement>().where(
    (e) => _word(e, 'tr') && e.getAttribute('paraId', namespace: _w14) != null,
  )) {
    final matches = <XmlElement>{};
    var ambiguous = false;
    for (final p in row.descendants.whereType<XmlElement>().where(
      (e) => _word(e, 'p') && identical(_row(e), row),
    )) {
      final id = p.getAttribute('paraId', namespace: _w14);
      if (id == null) continue;
      final targets = after[id];
      if (before[id]?.length != 1) {
        ambiguous = true;
        break;
      }
      if (targets == null || targets.isEmpty) continue;
      final targetRows = <XmlElement>{};
      for (final t in targets) {
        final targetRow = _row(t);
        if (targetRow == null) {
          ambiguous = true;
          break;
        }
        targetRows.add(targetRow);
      }
      if (ambiguous || targetRows.length != 1) {
        ambiguous = true;
        break;
      }
      matches.add(targetRows.single);
    }
    if (!ambiguous && matches.length == 1) candidates[row] = matches.single;
  }
  final usedPrefixes = <String>{
    for (final node in exported.descendants.whereType<XmlElement>()) ...[
      if (node.name.prefix != null) node.name.prefix!,
      for (final a in node.attributes)
        if (a.name.prefix == 'xmlns')
          a.name.local
        else if (a.name.prefix != null)
          a.name.prefix!,
    ],
  };
  var prefix = 'docappW14';
  while (usedPrefixes.contains(prefix)) {
    prefix += 'x';
  }
  for (final entry in candidates.entries) {
    final target = entry.value;
    final identity = entry.key.getAttribute('paraId', namespace: _w14)!;
    final textId = entry.key.getAttribute('textId', namespace: _w14);
    if (target.getAttribute('paraId', namespace: _w14) == identity &&
        (textId == null ||
            target.getAttribute('textId', namespace: _w14) == textId)) {
      continue;
    }
    if (candidates.values.where((r) => identical(r, target)).length != 1) {
      continue;
    }
    target.attributes.removeWhere(
      (a) =>
          (a.name.local == 'paraId' ||
              (textId != null && a.name.local == 'textId')) &&
          a.namespaceUri == _w14,
    );
    // Use a local binding rather than assuming an exporter's prefix mapping.
    target.attributes.add(XmlAttribute(XmlName(prefix, 'xmlns'), _w14));
    target.attributes.add(XmlAttribute(XmlName('paraId', prefix), identity));
    if (textId != null) {
      target.attributes.add(XmlAttribute(XmlName('textId', prefix), textId));
    }
  }
}
