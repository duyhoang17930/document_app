import 'package:xml/xml.dart';
import 'docx_export_xml.dart';
import 'docx_export_restore.dart';

const _w14 = 'http://schemas.microsoft.com/office/word/2010/wordml';
bool _word(XmlElement e, String name) =>
    wordNamespaces.contains(e.namespaceUri) && e.name.local == name;
XmlElement? _cell(XmlElement p) => p.ancestors
    .whereType<XmlElement>()
    .where((e) => _word(e, 'tc'))
    .firstOrNull;

/// Restore unsupported cell margins only when paragraph IDs prove a one-to-one
/// cell correspondence. Merged/split/ambiguous cells still fail preservation.
void restoreCellMargins(XmlDocument source, XmlDocument exported) {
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
  final forward = <XmlElement, Set<XmlElement>>{};
  final reverse = <XmlElement, Set<XmlElement>>{};
  for (final entry in before.entries) {
    final matches = after[entry.key];
    if (entry.value.length != 1 || matches == null || matches.isEmpty) {
      continue;
    }
    final a = _cell(entry.value.single);
    if (a == null) continue;
    final targetCells = <XmlElement>{};
    var outsideCell = false;
    for (final match in matches) {
      final cell = _cell(match);
      if (cell == null) {
        outsideCell = true;
        break;
      }
      targetCells.add(cell);
    }
    if (outsideCell) continue;
    for (final b in targetCells) {
      (forward[a] ??= {}).add(b);
      (reverse[b] ??= {}).add(a);
    }
  }
  for (final entry in forward.entries) {
    if (entry.value.length != 1) continue;
    final target = entry.value.single;
    if (reverse[target]!.length != 1) continue;
    final sourcePr = entry.key.childElements
        .where((e) => _word(e, 'tcPr'))
        .firstOrNull;
    final margins = sourcePr?.childElements
        .where((e) => _word(e, 'tcMar'))
        .firstOrNull;
    if (margins == null) continue;
    var targetPr = target.childElements
        .where((e) => _word(e, 'tcPr'))
        .firstOrNull;
    if (targetPr == null) {
      targetPr = XmlElement(XmlName('tcPr', target.name.prefix));
      target.children.insert(0, targetPr);
    }
    if (!targetPr.childElements.any((e) => _word(e, 'tcMar'))) {
      targetPr.children.add(copyDocxElement(margins));
    }
  }
}
