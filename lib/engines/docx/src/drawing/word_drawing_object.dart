import 'dart:convert';
import 'dart:typed_data';
import 'package:xml/xml.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import '../docx_document.dart';
import 'docx_drawing_codec.dart';
import 'word_drawing_model.dart';

const drawingObjectPrefix = 'DocumentApp Drawing ';
const _sourcesPart = 'word/document-app-drawing-sources.xml';

/// Compatibility entry point: finishing must preserve every stroke and anchor.
String drawingObjectSnapshot(
  String snapshot,
  List<WordDrawingAnchor> anchors,
) => (WordDrawingModel()..restore(snapshot)).encode();

void insertDrawingObject(
  DocxDocument document,
  DrawingPreview preview,
  String objectId,
) {
  final paragraph = document.paragraphs.indexed
      .where((p) => drawingParagraphId(p.$2, p.$1) == preview.paragraph)
      .firstOrNull;
  if (paragraph == null) throw StateError('Missing drawing paragraph.');
  document.selectText(paragraph.$1, 0, 0);
  document.insertImage(
    preview.png,
    preview.width,
    preview.height,
    alt: 'Drawing',
  );
  final id = document.selectedImageId!;
  document.package.patchXml('word/document.xml', (xml) {
    final properties = xml.descendants.whereType<XmlElement>().firstWhere(
      (e) => e.name.local == 'docPr' && e.getAttribute('id') == id,
    );
    properties.setAttribute('name', '$drawingObjectPrefix$objectId');
    final inline = properties.parentElement!;
    final prefix = inline.name.prefix;
    XmlElement tag(
      String name, [
      String? value,
      String? relative,
    ]) => XmlElement(
      XmlName(name, prefix),
      relative == null ? [] : [XmlAttribute(XmlName('relativeFrom'), relative)],
      value == null
          ? []
          : [
              XmlElement(XmlName('posOffset', prefix), [], [XmlText(value)]),
            ],
    );
    final anchor = XmlElement(
      XmlName('anchor', prefix),
      [
        for (final entry in {
          'distT': '0',
          'distB': '0',
          'distL': '0',
          'distR': '0',
          'simplePos': '0',
          'relativeHeight': '251658240',
          'behindDoc': '0',
          'locked': '0',
          'layoutInCell': '1',
          'allowOverlap': '1',
        }.entries)
          XmlAttribute(XmlName(entry.key), entry.value),
      ],
      [
        XmlElement(XmlName('simplePos', prefix), [
          XmlAttribute(XmlName('x'), '0'),
          XmlAttribute(XmlName('y'), '0'),
        ]),
        tag('positionH', '${(preview.left * 9525).round()}', 'character'),
        tag('positionV', '${(preview.top * 9525).round()}', 'paragraph'),
        for (final child in inline.children) ...[
          if (child is XmlElement && child.name.local == 'docPr')
            tag('wrapNone'),
          child.copy(),
        ],
      ],
    );
    final parent = inline.parent!;
    parent.children[parent.children.indexOf(inline)] = anchor;
  });
}

Map<String, String> readDrawingObjectSources(Uint8List bytes) {
  final package = OoxmlPackage.open(bytes);
  if (!package.partNames.contains(_sourcesPart)) return {};
  return Map<String, String>.from(
    jsonDecode(package.readXml(_sourcesPart).rootElement.innerText) as Map,
  );
}

Uint8List writeDrawingObjectSources((Uint8List, Map<String, String>) input) {
  final (bytes, sources) = input;
  if (sources.isEmpty) return bytes;
  final package = OoxmlPackage.open(bytes);
  writeDrawingObjectSourcesPackage(package, sources);
  return package.encode();
}

void writeDrawingObjectSourcesPackage(
  OoxmlPackage package,
  Map<String, String> sources,
) {
  if (sources.isEmpty) return;
  final root = XmlElement(
    XmlName('drawingSources'),
    [XmlAttribute(XmlName('xmlns'), 'urn:document-app:drawing-sources:1')],
    [XmlText(jsonEncode(sources))],
  );
  package.setPart(_sourcesPart, utf8.encode(root.toXmlString()));
  final resources = OoxmlResources(package, 'word/document.xml');
  resources.ensureContentType(_sourcesPart, 'application/xml');
  if (!resources.relationships.rootElement.childElements.any(
    (r) => r.getAttribute('Target') == 'document-app-drawing-sources.xml',
  )) {
    final strict = package
        .readXml('word/document.xml')
        .rootElement
        .namespaceUri!
        .startsWith('http://purl.');
    resources.addRelationship(
      type: strict
          ? 'http://purl.oclc.org/ooxml/officeDocument/relationships/customXml'
          : 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/customXml',
      target: 'document-app-drawing-sources.xml',
    );
  }
}
