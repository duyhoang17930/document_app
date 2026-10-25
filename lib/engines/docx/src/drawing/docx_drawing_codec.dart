import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:xml/xml.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import '../docx_document.dart';

const drawingPart = 'word/document-app-ink.xml';
const drawingObjectSourcesPart = 'word/document-app-drawing-sources.xml';
const _inkNamespace = 'urn:document-app:ink:1';
const _marker = 'DocumentApp Ink ';
const _w14 = 'http://schemas.microsoft.com/office/word/2010/wordml';

String drawingParagraphId(XmlElement p, int index) =>
    p.getAttribute('paraId', namespace: _w14) ?? 'index:$index';

class PreparedDrawingDocument {
  const PreparedDrawingDocument(
    this.bytes,
    this.ink, {
    this.sources = const {},
  });
  final Uint8List bytes;
  final String? ink;
  final Map<String, String> sources;
}

Map<String, String> readDrawingObjectSourcesPackage(OoxmlPackage package) {
  if (!package.partNames.contains(drawingObjectSourcesPart)) return {};
  return Map<String, String>.from(
    jsonDecode(package.readXml(drawingObjectSourcesPart).rootElement.innerText)
        as Map,
  );
}

/// Worker isolate: recover editable vectors, remove only our preview runs and
/// assign stable paragraph identities shared by native and web layouts.
PreparedDrawingDocument prepareDrawingDocument(Uint8List bytes) {
  return prepareDrawingPackageDocument(OoxmlPackage.open(bytes));
}

PreparedDrawingDocument prepareDrawingPackageDocument(OoxmlPackage package) {
  final sources = readDrawingObjectSourcesPackage(package);
  final ink = prepareDrawingPackage(package);
  return PreparedDrawingDocument(package.encode(), ink, sources: sources);
}

String? prepareDrawingPackage(OoxmlPackage package) {
  String? ink;
  if (package.partNames.contains(drawingPart)) {
    final root = package.readXml(drawingPart).rootElement;
    if (root.namespaceUri != _inkNamespace ||
        root.getAttribute('version') != '1') {
      throw const FormatException('Unsupported document drawing data.');
    }
    ink = root.innerText;
  }
  package.patchXml('word/document.xml', (doc) {
    if (ink != null) {
      for (final run
          in doc.descendants
              .whereType<XmlElement>()
              .where((e) => DocxDocument.isWordElement(e, 'r'))
              .toList()) {
        var removedPreview = false;
        for (final drawing
            in run.childElements
                .where((e) => DocxDocument.isWordElement(e, 'drawing'))
                .toList()) {
          final own = drawing.descendants.whereType<XmlElement>().any(
            (e) =>
                e.name.local == 'docPr' &&
                (e.getAttribute('name') ?? '').startsWith(_marker),
          );
          if (own) {
            run.children.remove(drawing);
            removedPreview = true;
          }
        }
        if (removedPreview &&
            run.childElements.every(
              (e) => DocxDocument.isWordElement(e, 'rPr'),
            )) {
          run.parent?.children.remove(run);
        }
      }
    }
    _normalizeParagraphIds(doc);
  });
  return ink;
}

/// Keep anchors stable when native table operations copy or create paragraphs.
void ensureDrawingParagraphIds(OoxmlPackage package) =>
    package.patchXml('word/document.xml', _normalizeParagraphIds);

void _normalizeParagraphIds(XmlDocument doc) {
  final ids = doc.descendants
      .whereType<XmlElement>()
      .where(DocxDocument.isWordParagraph)
      .map((p) => p.getAttribute('paraId', namespace: _w14))
      .toSet();
  final seen = <String>{};
  var counter = 1;
  for (final p in doc.descendants.whereType<XmlElement>().where(
    DocxDocument.isWordParagraph,
  )) {
    final raw = p.getAttribute('paraId', namespace: _w14);
    final existing = raw != null && !seen.contains(raw) ? raw : null;
    String next() => counter.toRadixString(16).padLeft(8, '0').toUpperCase();
    while (ids.contains(next())) {
      counter++;
    }
    // SuperDoc imports this identity attribute by its canonical prefix.
    // Bind it locally so default/nonstandard Word namespaces remain intact.
    final identity = existing ?? next();
    p.attributes.removeWhere(
      (a) =>
          (a.name.local == 'paraId' && a.namespaceUri == _w14) ||
          (a.name.prefix == 'xmlns' && a.name.local == 'w14'),
    );
    p.attributes.add(XmlAttribute(XmlName('w14', 'xmlns'), _w14));
    p.attributes.add(XmlAttribute(XmlName('paraId', 'w14'), identity));
    ids.add(identity);
    seen.add(identity);
    if (existing == null) counter++;
  }
}

class DrawingPreview {
  const DrawingPreview(
    this.paragraph,
    this.png,
    this.left,
    this.top,
    this.width,
    this.height, {
    this.position = 0,
  });
  final String paragraph;
  final int position;
  final Uint8List png;
  final double left, top, width, height;
}

/// Worker isolate: patch a snapshot, never mutate the live editor or source.
Uint8List encodeDrawingDocument(
  (Uint8List, String, List<DrawingPreview>) input,
) {
  final (bytes, ink, previews) = input;
  final package = OoxmlPackage.open(bytes);
  encodeDrawingPackage(package, ink, previews);
  return package.encode();
}

void encodeDrawingPackage(
  OoxmlPackage package,
  String ink,
  List<DrawingPreview> previews,
) {
  prepareDrawingPackage(package);
  final doc = package.readXml('word/document.xml');
  final paragraphs = doc.descendants
      .whereType<XmlElement>()
      .where(DocxDocument.isWordParagraph)
      .toList();
  final resources = OoxmlResources(package, 'word/document.xml');
  final oldAssets = package.partNames.contains(drawingPart)
      ? (package.readXml(drawingPart).rootElement.getAttribute('assets') ?? '')
            .split(' ')
            .toSet()
      : <String>{};
  final assets = <String>[];
  final aliases = <String, String>{
    for (final p in paragraphs.indexed)
      'index:${p.$1}': drawingParagraphId(p.$2, p.$1),
  };
  final paragraphIds = aliases.values.toSet();
  final data = jsonDecode(ink) as Map<String, dynamic>;
  final strokes = data['strokes'] as List;
  // Deleting an owning paragraph removes its ink, while text undo can still
  // restore it from the live drawing history until the document is closed.
  strokes.removeWhere(
    (s) => !paragraphIds.contains(aliases[s['paragraph']] ?? s['paragraph']),
  );
  for (final stroke in strokes) {
    stroke['paragraph'] = aliases[stroke['paragraph']] ?? stroke['paragraph'];
  }
  var id =
      doc.descendants
          .whereType<XmlElement>()
          .where((e) => e.name.local == 'docPr')
          .map((e) => int.tryParse(e.getAttribute('id') ?? '') ?? 0)
          .fold<int>(0, max) +
      1;
  for (var i = 0; i < previews.length; i++) {
    final preview = previews[i];
    final paragraph = paragraphs.indexed
        .where(
          (p) =>
              drawingParagraphId(p.$2, p.$1) == preview.paragraph ||
              preview.paragraph == 'index:${p.$1}',
        )
        .firstOrNull
        ?.$2;
    if (paragraph == null) {
      continue;
    }
    var suffix = 0;
    String candidate() =>
        'word/media/document-app-ink-$i${suffix == 0 ? '' : '-$suffix'}.png';
    while (package.partNames.contains(candidate()) &&
        !oldAssets.contains(candidate())) {
      suffix++;
    }
    final path = candidate();
    final target = path.substring(5);
    assets.add(path);
    package.setPart(path, preview.png);
    resources.ensureContentType(path, 'image/png');
    final strict = paragraph.namespaceUri!.startsWith('http://purl.');
    final relNs = strict
        ? 'http://purl.oclc.org/ooxml/officeDocument/relationships'
        : 'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
    final existing = resources.relationships.rootElement.childElements
        .where(
          (r) =>
              r.getAttribute('Target') == target &&
              r.getAttribute('Type') == '$relNs/image' &&
              r.getAttribute('TargetMode') != 'External',
        )
        .firstOrNull;
    final rel =
        existing?.getAttribute('Id') ??
        resources.addRelationship(type: '$relNs/image', target: target);
    String ns(String suffix) => strict
        ? 'http://purl.oclc.org/ooxml/drawingml/$suffix'
        : 'http://schemas.openxmlformats.org/drawingml/2006/$suffix';
    final wp = ns('wordprocessingDrawing'), a = ns('main'), pic = ns('picture');
    int emu(double px) => (px * 9525).round();
    final cx = emu(preview.width), cy = emu(preview.height);
    final run = XmlDocument.parse(
      '''<w:r xmlns:w="${paragraph.namespaceUri}" xmlns:wp="$wp" xmlns:a="$a" xmlns:pic="$pic" xmlns:r="$relNs">
<w:drawing><wp:anchor distT="0" distB="0" distL="0" distR="0" simplePos="0" relativeHeight="${251658240 + i}" behindDoc="0" locked="0" layoutInCell="1" allowOverlap="1">
<wp:simplePos x="0" y="0"/><wp:positionH relativeFrom="character"><wp:posOffset>${emu(preview.left)}</wp:posOffset></wp:positionH><wp:positionV relativeFrom="${preview.position == 0 ? 'paragraph' : 'line'}"><wp:posOffset>${emu(preview.top)}</wp:posOffset></wp:positionV>
<wp:extent cx="$cx" cy="$cy"/><wp:wrapNone/><wp:docPr id="$id" name="$_marker$id" descr="Handwritten drawing"/>
<wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/></wp:cNvGraphicFramePr><a:graphic><a:graphicData uri="$pic"><pic:pic><pic:nvPicPr><pic:cNvPr id="$id" name="Ink $id"/><pic:cNvPicPr/></pic:nvPicPr><pic:blipFill><a:blip r:embed="$rel"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="$cx" cy="$cy"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:anchor></w:drawing></w:r>''',
    ).rootElement.copy();
    insertWordRunAtOffset(paragraph, run, preview.position);
    id++;
  }
  package.setPart('word/document.xml', utf8.encode(doc.toXmlString()));
  final root = XmlElement(
    XmlName('ink'),
    [
      XmlAttribute(XmlName('xmlns'), _inkNamespace),
      XmlAttribute(XmlName('version'), '1'),
      XmlAttribute(XmlName('assets'), assets.join(' ')),
    ],
    [XmlText(jsonEncode(data))],
  );
  package.setPart(drawingPart, utf8.encode(root.toXmlString()));
  resources.ensureContentType(drawingPart, 'application/xml');
  if (!resources.relationships.rootElement.childElements.any(
    (r) => r.getAttribute('Target') == 'document-app-ink.xml',
  )) {
    final strict = doc.rootElement.namespaceUri!.startsWith('http://purl.');
    resources.addRelationship(
      type: strict
          ? 'http://purl.oclc.org/ooxml/officeDocument/relationships/customXml'
          : 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/customXml',
      target: 'document-app-ink.xml',
    );
  }
}
