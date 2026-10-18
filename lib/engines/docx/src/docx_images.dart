part of 'docx_document.dart';

const _drawingNs = 'http://schemas.openxmlformats.org/drawingml/2006/main';
const _pictureNs = 'http://schemas.openxmlformats.org/drawingml/2006/picture';
const _inlineNs =
    'http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing';
const _imageRelNs =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';

class DocxImage {
  const DocxImage(
    this.id,
    this.bytes,
    this.width,
    this.height,
    this.alt, {
    this.paragraph,
    this.left = 0,
    this.top = 0,
  });
  final String id;
  final Uint8List bytes;
  final double width;
  final double height;
  final String alt;
  final String? paragraph;
  final double left, top;
  bool get isDrawingObject => paragraph != null;
}

extension DocxImages on DocxDocument {
  List<DocxImage> get images => imagesIn(xml.rootElement);

  List<DocxImage> imagesIn(XmlElement element) {
    final resources = OoxmlResources(package, 'word/document.xml');
    return element.descendants
        .whereType<XmlElement>()
        .where((e) => DocxDocument.isWordElement(e, 'drawing'))
        .map((drawing) {
          final docPr = _drawingChild(drawing, _inlineNs, 'docPr');
          final blip = _drawingChild(drawing, _drawingNs, 'blip');
          final extent = _drawingChild(drawing, _inlineNs, 'extent');
          final embed = blip?.attributes
              .where((a) => a.name.local == 'embed')
              .firstOrNull
              ?.value;
          final path = embed == null ? null : resources.resolve(embed);
          if (path == null ||
              !package.partNames.contains(path) ||
              docPr == null) {
            return null;
          }
          XmlElement? position(String name) => drawing.descendants
              .whereType<XmlElement>()
              .where((e) => e.name.local == name)
              .firstOrNull;
          final docName = docPr.getAttribute('name') ?? '';
          final isAnchor = drawing.name.local == 'anchor' ||
              drawing.descendants
                  .whereType<XmlElement>()
                  .any((e) => e.name.local == 'anchor');
          final isObject =
              docName.startsWith('DocumentApp Drawing ') ||
              docName.startsWith('DocumentApp Ink ') ||
              (isAnchor &&
                  drawing.descendants
                      .whereType<XmlElement>()
                      .any((e) => e.name.local == 'wrapNone')) ||
              (position('positionH')?.getAttribute('relativeFrom') ==
                      'character' &&
                  position('wrapNone') != null);
          final paragraph = drawing.ancestors
              .whereType<XmlElement>()
              .where(DocxDocument.isWordParagraph)
              .firstOrNull;
          double offset(String name) {
            final position = drawing.descendants
                .whereType<XmlElement>()
                .where((e) => e.name.local == name)
                .firstOrNull;
            return (double.tryParse(
                      position?.childElements
                              .where((e) => e.name.local == 'posOffset')
                              .firstOrNull
                              ?.innerText ??
                          '',
                    ) ??
                    0) /
                9525;
          }

          return DocxImage(
            docPr.getAttribute('id') ?? '',
            package.partBytes(path),
            (double.tryParse(extent?.getAttribute('cx') ?? '') ?? 952500) /
                9525,
            (double.tryParse(extent?.getAttribute('cy') ?? '') ?? 952500) /
                9525,
            docPr.getAttribute('descr') ?? '',
            paragraph: isObject
                ? paragraph?.getAttribute(
                    'paraId',
                    namespace:
                        'http://schemas.microsoft.com/office/word/2010/wordml',
                  ) ??
                  (paragraph != null
                      ? 'para:${paragraph.hashCode}'
                      : 'anchored')
                : null,
            left: offset('positionH'),
            top: offset('positionV'),
          );
        })
        .whereType<DocxImage>()
        .toList();
  }

  DocxImage? get selectedImage =>
      images.where((e) => e.id == selectedImageId).firstOrNull;

  void deleteSelectedImage() {
    package.patchXml('word/document.xml', (document) {
      final drawing = _selectedDrawing(document);
      drawing.parent!.children.remove(drawing);
    });
    selectedImageId = null;
  }

  void moveSelectedDrawing(double dx, double dy) {
    package.patchXml('word/document.xml', (document) {
      final drawing = _selectedDrawing(document);
      for (final direction in {'positionH': dx, 'positionV': dy}.entries) {
        final position = drawing.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == direction.key)
            .firstOrNull;
        final offset = position?.childElements
            .where((e) => e.name.local == 'posOffset')
            .firstOrNull;
        if (offset == null) throw StateError('Select an anchored drawing.');
        offset.innerText =
            '${(int.parse(offset.innerText) + direction.value * 9525).round()}';
      }
    });
  }

  void insertImage(
    Uint8List png,
    double width,
    double height, {
    String alt = '',
  }) {
    _checkImageSize(width, height);
    if (paragraphs.isEmpty) appendPlainText('');
    final rel = _addImage(png);
    final ids = xml.descendants
        .whereType<XmlElement>()
        .where(
          (e) =>
              _drawingNamespaceMatches(e, _inlineNs) && e.name.local == 'docPr',
        )
        .map((e) => int.tryParse(e.getAttribute('id') ?? ''))
        .toSet();
    var number = 1;
    while (ids.contains(number)) {
      number++;
    }
    final id = '$number';
    package.patchXml('word/document.xml', (document) {
      final p = _paragraphAt(document, selectedParagraphIndex);
      final ns = p.namespaceUri!;
      final strict = ns.startsWith('http://purl.oclc.org/');
      String drawingNamespace(String namespace) => strict
          ? namespace.replaceFirst(
              'http://schemas.openxmlformats.org/drawingml/2006/',
              'http://purl.oclc.org/ooxml/drawingml/',
            )
          : namespace;
      final inlineNs = drawingNamespace(_inlineNs);
      final drawingNs = drawingNamespace(_drawingNs);
      final pictureNs = drawingNamespace(_pictureNs);
      final relationshipNs = strict
          ? 'http://purl.oclc.org/ooxml/officeDocument/relationships'
          : _imageRelNs;
      final run = XmlDocument.parse(
        '''<w:r xmlns:w="$ns" xmlns:r="$relationshipNs" xmlns:wp="$inlineNs" xmlns:a="$drawingNs" xmlns:pic="$pictureNs">
<w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0"><wp:extent cx="${(width * 9525).round()}" cy="${(height * 9525).round()}"/>
<wp:docPr id="$id" name="Picture $id"/><wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/></wp:cNvGraphicFramePr>
<a:graphic><a:graphicData uri="$pictureNs"><pic:pic><pic:nvPicPr><pic:cNvPr id="$id" name="Picture $id"/><pic:cNvPicPr/></pic:nvPicPr>
<pic:blipFill><a:blip r:embed="$rel"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill><pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="${(width * 9525).round()}" cy="${(height * 9525).round()}"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic></a:graphicData></a:graphic></wp:inline></w:drawing></w:r>''',
      ).rootElement.copy();
      _drawingChild(run, _inlineNs, 'docPr')!.setAttribute('descr', alt);
      final offset = hasTextSelection
          ? selectionRange.$2
          : DocxDocument.paragraphText(p).length;
      _runsInRange(p, offset, offset); // Split the run at the insertion point.
      var position = 0;
      XmlElement? anchor;
      for (final existing in _runs(p)) {
        if (position >= offset) {
          anchor = existing;
          break;
        }
        position += _length(existing);
      }
      final parent = anchor?.parent ?? p;
      parent.children.insert(
        anchor == null
            ? parent.children.length
            : parent.children.indexOf(anchor),
        run,
      );
    });
    selectedImageId = id;
  }

  void replaceSelectedImage(Uint8List png) {
    if (selectedImage == null) throw StateError('Select an image first.');
    final rel = _addImage(png);
    package.patchXml('word/document.xml', (document) {
      final drawing = _selectedDrawing(document);
      final blip = _drawingChild(drawing, _drawingNs, 'blip')!;
      final attr = blip.attributes.firstWhere((a) => a.name.local == 'embed');
      attr.value = rel;
    });
  }

  void resizeSelectedImage(double width, double height) {
    _checkImageSize(width, height);
    package.patchXml('word/document.xml', (document) {
      final drawing = _selectedDrawing(document);
      for (final extent in drawing.descendants.whereType<XmlElement>().where(
        (e) =>
            (_drawingNamespaceMatches(e, _inlineNs) &&
                e.name.local == 'extent') ||
            (_drawingNamespaceMatches(e, _drawingNs) &&
                e.name.local == 'ext' &&
                e.parentElement?.name.local == 'xfrm'),
      )) {
        extent.setAttribute('cx', '${(width * 9525).round()}');
        extent.setAttribute('cy', '${(height * 9525).round()}');
      }
    });
  }

  String _addImage(
    Uint8List png,
  ) => OoxmlResources(package, 'word/document.xml').addResource(
    bytes: png,
    extension: 'png',
    contentType: 'image/png',
    relationshipType:
        '${xml.rootElement.namespaceUri!.startsWith('http://purl.oclc.org/') ? 'http://purl.oclc.org/ooxml/officeDocument/relationships' : _imageRelNs}/image',
  );

  XmlElement _selectedDrawing(XmlDocument document) => document.descendants
      .whereType<XmlElement>()
      .where((e) => DocxDocument.isWordElement(e, 'drawing'))
      .firstWhere(
        (e) =>
            _drawingChild(e, _inlineNs, 'docPr')?.getAttribute('id') ==
            selectedImageId,
      );
}

XmlElement? _drawingChild(XmlElement node, String ns, String name) => node
    .descendants
    .whereType<XmlElement>()
    .where((e) => _drawingNamespaceMatches(e, ns) && e.name.local == name)
    .firstOrNull;

bool _drawingNamespaceMatches(XmlElement node, String namespace) =>
    node.namespaceUri == namespace ||
    node.namespaceUri ==
        namespace.replaceFirst(
          'http://schemas.openxmlformats.org/drawingml/2006/',
          'http://purl.oclc.org/ooxml/drawingml/',
        );

void _checkImageSize(double width, double height) {
  if (!width.isFinite ||
      !height.isFinite ||
      width < 1 ||
      height < 1 ||
      width > 2000 ||
      height > 2000) {
    throw const FormatException('Image dimensions must be between 1 and 2000.');
  }
}
