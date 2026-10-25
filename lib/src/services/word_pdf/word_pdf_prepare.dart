import 'dart:convert';
import 'dart:typed_data';
import 'package:xml/xml.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/engines/docx/src/drawing/docx_drawing_codec.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'word_pdf_codec.dart';

/// Disposable render input only. A break-only paragraph has no painted origin
/// in SuperDoc. Give ink anchored before its page break a zero-width text run,
/// so the engine measures the original paragraph rather than dropping it.
/// The source/snapshot kept by Save, Share and the live editor is untouched.
PreparedDrawingDocument prepareWordPdfDocument(Uint8List snapshot) {
  final package = validateWordPdfInputPackage(snapshot);
  final prepared = prepareDrawingPackageDocument(package);
  if (prepared.ink == null) return prepared;
  final ink = jsonDecode(prepared.ink!) as Map<String, dynamic>;
  final ids = (ink['strokes'] as List? ?? [])
      .whereType<Map>()
      .map((s) => s['paragraph'])
      .toSet();
  if (ids.isEmpty) return prepared;
  final inkPackage = OoxmlPackage.open(prepared.bytes);
  var changed = false;
  inkPackage.patchXml('word/document.xml', (doc) {
    for (final p
        in doc.descendants
            .whereType<XmlElement>()
            .where(DocxDocument.isWordParagraph)
            .toList()) {
      if (!ids.contains(
        p.getAttribute(
          'paraId',
          namespace: 'http://schemas.microsoft.com/office/word/2010/wordml',
        ),
      )) {
        continue;
      }
      final elements = p.descendants.whereType<XmlElement>().toList();
      final hasPageBreak = elements.any(
        (e) =>
            DocxDocument.isWordElement(e, 'br') &&
            e.getAttribute('type', namespace: e.namespaceUri) == 'page',
      );
      final hasContent = elements.any(
        (e) =>
            (DocxDocument.isWordElement(e, 't') && e.innerText.isNotEmpty) ||
            ['drawing', 'pict', 'object', 'oMath'].contains(e.name.local),
      );
      if (!hasPageBreak || hasContent) continue;
      final prefix = p.name.prefix;
      final run = XmlElement(XmlName('r', prefix), [], [
        XmlElement(XmlName('t', prefix), [], [XmlText('\u200B')]),
      ]);
      final firstRun = p.children.indexWhere(
        (e) => e is XmlElement && DocxDocument.isWordElement(e, 'r'),
      );
      p.children.insert(firstRun < 0 ? p.children.length : firstRun, run);
      changed = true;
    }
  });
  return changed
      ? PreparedDrawingDocument(inkPackage.encode(), prepared.ink)
      : prepared;
}

/// Hide markup in the renderer's private copy, retaining every revision and
/// comment. The editable document, its saved file, and editor view are untouched.
Uint8List prepareWordPdfReview(Uint8List snapshot) {
  final doc = DocxDocument(validateWordPdfInputPackage(snapshot));
  doc.hideReviewMarkupForOutput();
  return doc.package.encode();
}
