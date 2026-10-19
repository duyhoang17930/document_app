import 'dart:io';
import 'dart:convert';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/docx/src/docx_export_xml.dart';
import 'package:document_app/engines/docx/src/docx_export_restore.dart';
import 'package:document_app/engines/docx/src/docx_export_row_identity.dart';
import 'package:document_app/engines/docx/src/docx_export_cell_margins.dart';
import 'package:document_app/engines/docx/src/docx_export_run_properties.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

void main() {
  const root = String.fromEnvironment('PRIVATE_DIAGNOSTIC_ROOT');
  test('inspect field signatures without logging document contents', () async {
    final source = OoxmlPackage.open(
      await File('$root/prepared.docx').readAsBytes(),
    ).readXml('word/document.xml');
    final raw = OoxmlPackage.open(
      await File('$root/raw-1.docx').readAsBytes(),
    ).readXml('word/document.xml');
    final updated = raw.copy();
    restoreTableRowIdentities(source, updated);
    restoreTableGridHistory(source, updated);
    restoreFieldWhitespace(source, updated);
    restoreCellMargins(source, updated);
    restoreWebHiddenProperties(source, updated);
    restoreNumberingMetadata(source, updated);
    final before = source.findAllElements('w:instrText').toList();
    final after = updated.findAllElements('w:instrText').toList();
    final rows = <Map<String, Object?>>[];
    List<({XmlElement begin, List<XmlElement> instructions})> fields(
      XmlDocument xml,
    ) {
      final all = <({XmlElement begin, List<XmlElement> instructions})>[];
      final stack = <({XmlElement begin, List<XmlElement> instructions})>[];
      for (final node in xml.descendants.whereType<XmlElement>()) {
        if (node.name.local == 'fldChar') {
          final type = node.getAttribute(
            'fldCharType',
            namespace: node.namespaceUri,
          );
          if (type == 'begin') {
            final f = (begin: node, instructions: <XmlElement>[]);
            all.add(f);
            stack.add(f);
          }
          if (type == 'end' && stack.isNotEmpty) stack.removeLast();
        } else if (node.name.local == 'instrText' && stack.isNotEmpty) {
          stack.last.instructions.add(node);
        }
      }
      return all;
    }

    final sourceFields = fields(source), targetFields = fields(updated);
    for (final e in before) {
      final sig = docxElementSignature(e);
      final expected = before
          .where((f) => docxElementSignature(f) == sig)
          .length;
      final actual = after.where((f) => docxElementSignature(f) == sig).length;
      if (actual >= expected) continue;
      final p = e.ancestors
          .whereType<XmlElement>()
          .where((n) => n.name.local == 'p')
          .first;
      final id = p.getAttribute(
        'paraId',
        namespace: 'http://schemas.microsoft.com/office/word/2010/wordml',
      );
      final sourceParagraphs = source
          .findAllElements('w:p')
          .where(
            (n) =>
                n.getAttribute(
                  'paraId',
                  namespace:
                      'http://schemas.microsoft.com/office/word/2010/wordml',
                ) ==
                id,
          )
          .toList();
      final targets = updated
          .findAllElements('w:p')
          .where(
            (n) =>
                n.getAttribute(
                  'paraId',
                  namespace:
                      'http://schemas.microsoft.com/office/word/2010/wordml',
                ) ==
                id,
          )
          .toList();
      final oldFields = p.findAllElements('w:instrText').toList();
      final newFields = targets
          .expand((n) => n.findAllElements('w:instrText'))
          .toList();
      final field = sourceFields
          .where((f) => f.instructions.contains(e))
          .firstOrNull;
      final beginParagraph = field?.begin.ancestors
          .whereType<XmlElement>()
          .where((n) => n.name.local == 'p')
          .firstOrNull;
      final beginId = beginParagraph?.getAttribute(
        'paraId',
        namespace: 'http://schemas.microsoft.com/office/word/2010/wordml',
      );
      final mapped = targetFields
          .where(
            (f) =>
                f.begin.ancestors
                    .whereType<XmlElement>()
                    .where((n) => n.name.local == 'p')
                    .firstOrNull
                    ?.getAttribute(
                      'paraId',
                      namespace:
                          'http://schemas.microsoft.com/office/word/2010/wordml',
                    ) ==
                beginId,
          )
          .toList();
      final keyword = e.innerText.trim().split(RegExp(r'\s+')).first;
      rows.add({
        'expected': expected,
        'actual': actual,
        'hasIdentity': id != null,
        'fieldKeyword':
            const {
              'TOC',
              'PAGE',
              'NUMPAGES',
              'PAGEREF',
              'REF',
              'SEQ',
              'STYLEREF',
            }.contains(keyword)
            ? keyword
            : 'other',
        'instructionInBeginParagraph': identical(p, beginParagraph),
        'mappedBeginFields': mapped.length,
        'mappedBeginInstructionCounts': mapped
            .map((f) => f.instructions.length)
            .toList(),
        'fieldConcatenationEqual':
            field != null &&
            mapped.any(
              (f) =>
                  f.instructions.map((n) => n.innerText).join().trim() ==
                  field.instructions.map((n) => n.innerText).join().trim(),
            ),
        'sourceIdentityCount': sourceParagraphs.length,
        'exportIdentityCount': targets.length,
        'oldInstructionNodes': oldFields.length,
        'newInstructionNodes': newFields.length,
        'concatenationEqual':
            oldFields.map((n) => n.innerText).join().trim() ==
            newFields.map((n) => n.innerText).join().trim(),
        'trimmedMatchAnywhere': after.any(
          (n) => n.innerText.trim() == e.innerText.trim(),
        ),
        'sourceAttributeNames': e.attributes
            .map((a) => a.name.qualified)
            .toList(),
        'targetAttributeNames': newFields
            .map((n) => n.attributes.map((a) => a.name.qualified).toList())
            .toList(),
      });
    }
    await File('$root/field-diagnostic.json').writeAsString(jsonEncode(rows));
  }, skip: root.isEmpty);
}
