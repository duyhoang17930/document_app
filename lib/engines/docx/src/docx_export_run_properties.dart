import 'dart:convert';
import 'package:xml/xml.dart';
import 'docx_export_xml.dart';
import 'docx_export_restore.dart';

const _w14 = 'http://schemas.microsoft.com/office/word/2010/wordml';
bool _word(XmlElement e, String name) =>
    wordNamespaces.contains(e.namespaceUri) && e.name.local == name;

/// The exporter drops web-only visibility from field markers/instructions and
/// empty runs. Restore it only in uniquely identified surviving paragraphs and
/// matched, unchanged run contents. Never replace the paragraph or its text.
void restoreWebHiddenProperties(XmlDocument source, XmlDocument exported) {
  final targets = <String, List<XmlElement>>{};
  for (final p in exported.descendants.whereType<XmlElement>().where(
    (e) => _word(e, 'p'),
  )) {
    final id = p.getAttribute('paraId', namespace: _w14);
    if (id != null) (targets[id] ??= []).add(p);
  }
  String key(XmlElement r) => jsonEncode(
    r.childElements
        .where((e) => !_word(e, 'rPr'))
        .map(docxElementSignature)
        .toList(),
  );
  Map<String, List<XmlElement>> runs(XmlElement p) {
    final result = <String, List<XmlElement>>{};
    for (final r in p.descendants.whereType<XmlElement>().where(
      (e) => _word(e, 'r'),
    )) {
      (result[key(r)] ??= []).add(r);
    }
    return result;
  }

  for (final p in source.descendants.whereType<XmlElement>().where(
    (e) => _word(e, 'p'),
  )) {
    final matches = targets[p.getAttribute('paraId', namespace: _w14)];
    if (matches == null || matches.length != 1) continue;
    final target = matches.single;
    final after = runs(target);
    for (final group in runs(p).entries) {
      final candidates = after[group.key] ?? [];
      for (var i = 0; i < group.value.length; i++) {
        final original = group.value[i];
        final properties = original.childElements
            .where((e) => _word(e, 'rPr'))
            .firstOrNull;
        final hidden = properties?.childElements
            .where((e) => _word(e, 'webHidden'))
            .firstOrNull;
        if (hidden == null) continue;
        if (group.key == '[]' && i >= candidates.length) {
          target.children.add(copyDocxElement(original));
          continue;
        }
        if (candidates.length != group.value.length) continue;
        final run = candidates[i];
        var rPr = run.childElements.where((e) => _word(e, 'rPr')).firstOrNull;
        if (rPr == null) {
          rPr = XmlElement(XmlName('rPr', run.name.prefix));
          run.children.insert(0, rPr);
        }
        if (!rPr.childElements.any((e) => _word(e, 'webHidden'))) {
          rPr.children.add(copyDocxElement(hidden));
        }
      }
    }
  }
}
