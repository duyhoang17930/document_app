part of 'presentation_document.dart';

extension PresentationSlides on PresentationDocument {
  String addSlide(String after) {
    final part = duplicateSlide(after, includeNotes: false);
    package.patchXml(part, (document) {
      final tree = document.descendants.whereType<XmlElement>().firstWhere(
        (e) => e.name.local == 'spTree',
      );
      tree.children.removeWhere(
        (e) =>
            e is XmlElement &&
            {
              'sp',
              'pic',
              'graphicFrame',
              'cxnSp',
              'grpSp',
            }.contains(e.name.local),
      );
    });
    insertShape(part, 'Text box');
    replaceSlideText(part, '');
    return part;
  }

  void borderSelectedObject(String part) {
    package.patchXml(part, (document) {
      final shape = _textRoot(document);
      final properties = shape.childElements
          .where((e) => e.name.local == 'spPr')
          .firstOrNull;
      if (properties == null) throw StateError('Select a shape');
      properties.children.removeWhere(
        (e) => e is XmlElement && e.name.local == 'ln',
      );
      properties.children.add(
        XmlElement(
          XmlName('a:ln'),
          [XmlAttribute(XmlName('w'), '25400')],
          [
            XmlElement(XmlName('a:solidFill'), [], [
              XmlElement(XmlName('a:srgbClr'), [
                XmlAttribute(XmlName('val'), '1D4ED8'),
              ]),
            ]),
          ],
        ),
      );
    });
  }

  ({double left, double top, double width, double height}) shapeBounds(
    String part,
    String id,
  ) {
    final shape = package
        .readXml(part)
        .descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'sp')
        .firstWhere(
          (s) => s.descendants.whereType<XmlElement>().any(
            (e) => e.name.local == 'cNvPr' && e.getAttribute('id') == id,
          ),
        );
    final transform = shape.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'xfrm')
        .firstOrNull;
    final off = transform?.childElements
        .where((e) => e.name.local == 'off')
        .firstOrNull;
    final ext = transform?.childElements
        .where((e) => e.name.local == 'ext')
        .firstOrNull;
    final size = package.partNames.contains('ppt/presentation.xml')
        ? package
              .readXml('ppt/presentation.xml')
              .descendants
              .whereType<XmlElement>()
              .where((e) => e.name.local == 'sldSz')
              .firstOrNull
        : null;
    final width = double.tryParse(size?.getAttribute('cx') ?? '') ?? 12192000;
    final height = double.tryParse(size?.getAttribute('cy') ?? '') ?? 6858000;
    return (
      left: (double.tryParse(off?.getAttribute('x') ?? '') ?? 0) / width,
      top: (double.tryParse(off?.getAttribute('y') ?? '') ?? 0) / height,
      width: (double.tryParse(ext?.getAttribute('cx') ?? '') ?? width) / width,
      height:
          (double.tryParse(ext?.getAttribute('cy') ?? '') ?? height) / height,
    );
  }

  String duplicateSlide(String source, {bool includeNotes = true}) {
    final sourceRelations = _relationshipsPartName(source);
    final presentation = package.readXml('ppt/presentation.xml');
    final list = presentation.descendants.whereType<XmlElement>().firstWhere(
      (e) => e.name.local == 'sldIdLst',
    );
    final relationships = package.readXml('ppt/_rels/presentation.xml.rels');
    var number = 1;
    while (package.partNames.contains('ppt/slides/slide$number.xml')) {
      number++;
    }
    final target = 'ppt/slides/slide$number.xml';
    final relationshipId = _nextRelationshipId(relationships);
    final ids = list.childElements.map(
      (e) => int.tryParse(e.getAttribute('id') ?? '') ?? 255,
    );
    final nextId = ids.fold<int>(255, (a, b) => a > b ? a : b) + 1;
    final position = slidePartNames.indexOf(source) + 1;
    final nodes = list.childElements.toList();
    final node = XmlElement(XmlName('p:sldId'), [
      XmlAttribute(XmlName('id'), '$nextId'),
      XmlAttribute(XmlName('r:id'), relationshipId),
    ]);
    if (position < nodes.length) {
      list.children.insert(list.children.indexOf(nodes[position]), node);
    } else {
      list.children.add(node);
    }
    relationships.rootElement.children.add(
      XmlElement(XmlName('Relationship'), [
        XmlAttribute(XmlName('Id'), relationshipId),
        XmlAttribute(
          XmlName('Type'),
          'http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide',
        ),
        XmlAttribute(XmlName('Target'), 'slides/slide$number.xml'),
      ]),
    );
    package.addPart(target, package.partBytes(source));
    if (package.partNames.contains(sourceRelations)) {
      final cloned = package.readXml(sourceRelations);
      for (final relation in cloned.rootElement.childElements.toList()) {
        if (!(relation.getAttribute('Type')?.endsWith('/notesSlide') ??
            false)) {
          continue;
        }
        if (!includeNotes) {
          cloned.rootElement.children.remove(relation);
          continue;
        }
        final notesSource = _resolveRelationshipTarget(
          source,
          relation.getAttribute('Target')!,
        );
        var noteNumber = 1;
        while (package.partNames.contains(
          'ppt/notesSlides/notesSlide$noteNumber.xml',
        )) {
          noteNumber++;
        }
        final notesTarget = 'ppt/notesSlides/notesSlide$noteNumber.xml';
        package.addPart(notesTarget, package.partBytes(notesSource));
        relation.setAttribute(
          'Target',
          '../notesSlides/notesSlide$noteNumber.xml',
        );
        final notesRels = _relationshipsPartName(notesSource);
        if (package.partNames.contains(notesRels)) {
          final xml = package.readXml(notesRels);
          for (final rel in xml.rootElement.childElements) {
            if (rel.getAttribute('Type')?.endsWith('/slide') ?? false) {
              rel.setAttribute('Target', '../slides/slide$number.xml');
            }
          }
          package.addPart(
            _relationshipsPartName(notesTarget),
            utf8.encode(xml.toXmlString()),
          );
        }
        package.patchXml(
          '[Content_Types].xml',
          (xml) => xml.rootElement.children.add(
            XmlElement(XmlName('Override'), [
              XmlAttribute(XmlName('PartName'), '/$notesTarget'),
              XmlAttribute(
                XmlName('ContentType'),
                'application/vnd.openxmlformats-officedocument.presentationml.notesSlide+xml',
              ),
            ]),
          ),
        );
      }
      package.addPart(
        _relationshipsPartName(target),
        utf8.encode(cloned.toXmlString()),
      );
    }
    package.replacePart(
      'ppt/presentation.xml',
      utf8.encode(presentation.toXmlString()),
    );
    package.replacePart(
      'ppt/_rels/presentation.xml.rels',
      utf8.encode(relationships.toXmlString()),
    );
    package.patchXml(
      '[Content_Types].xml',
      (xml) => xml.rootElement.children.add(
        XmlElement(XmlName('Override'), [
          XmlAttribute(XmlName('PartName'), '/$target'),
          XmlAttribute(
            XmlName('ContentType'),
            'application/vnd.openxmlformats-officedocument.presentationml.slide+xml',
          ),
        ]),
      ),
    );
    return target;
  }

  void moveSlide(String part, int to) {
    final from = slidePartNames.indexOf(part);
    if (from < 0 || to < 0 || to >= slidePartNames.length) {
      throw RangeError('Slide index');
    }
    package.patchXml('ppt/presentation.xml', (document) {
      final list = document.descendants.whereType<XmlElement>().firstWhere(
        (e) => e.name.local == 'sldIdLst',
      );
      final nodes = list.childElements.toList();
      final moving = nodes.removeAt(from);
      nodes.insert(to, moving);
      list.children.clear();
      list.children.addAll(nodes);
    });
  }

  void deleteSlide(String part) {
    final parts = slidePartNames;
    if (parts.length <= 1) throw StateError('Keep at least one slide.');
    final index = parts.indexOf(part);
    if (index < 0) throw ArgumentError('Slide not found');
    String? relationId;
    package.patchXml('ppt/presentation.xml', (document) {
      final list = document.descendants.whereType<XmlElement>().firstWhere(
        (e) => e.name.local == 'sldIdLst',
      );
      final node = list.childElements.elementAt(index);
      relationId = node.attributes
          .firstWhere((a) => a.name.prefix == 'r' && a.name.local == 'id')
          .value;
      list.children.remove(node);
    });
    package.patchXml(
      'ppt/_rels/presentation.xml.rels',
      (document) => document.rootElement.children.removeWhere(
        (e) => e is XmlElement && e.getAttribute('Id') == relationId,
      ),
    );
    // Remove deck membership, retaining the part and its content type so notes
    // back-references and internal hyperlinks never become dangling targets.
  }

  List<({String id, String name, String preset})> shapes(String part) => [
    for (final shape
        in package
            .readXml(part)
            .descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == 'sp'))
      for (final identity
          in shape.descendants
              .whereType<XmlElement>()
              .where((e) => e.name.local == 'cNvPr')
              .take(1))
        (
          id: identity.getAttribute('id') ?? '',
          name: identity.getAttribute('name') ?? '',
          preset:
              shape.descendants
                  .whereType<XmlElement>()
                  .where((e) => e.name.local == 'prstGeom')
                  .firstOrNull
                  ?.getAttribute('prst') ??
              'rect',
        ),
  ];

  bool canOrderSelectedObject(String part, String action) {
    final tree = package
        .readXml(part)
        .descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'spTree')
        .firstOrNull;
    final objects =
        tree?.childElements
            .where(
              (e) => {
                'sp',
                'pic',
                'graphicFrame',
                'cxnSp',
                'grpSp',
              }.contains(e.name.local),
            )
            .toList() ??
        [];
    final index = objects.indexWhere(
      (shape) => shape.descendants.whereType<XmlElement>().any(
        (e) =>
            e.name.local == 'cNvPr' && e.getAttribute('id') == selectedObjectId,
      ),
    );
    return index >= 0 &&
        (action == 'Top' || action == 'Bring forward'
            ? index < objects.length - 1
            : index > 0);
  }

  void orderSelectedObject(String part, String action) {
    package.patchXml(part, (document) {
      final tree = document.descendants.whereType<XmlElement>().firstWhere(
        (e) => e.name.local == 'spTree',
      );
      final objects = tree.childElements
          .where(
            (e) => {
              'sp',
              'pic',
              'graphicFrame',
              'cxnSp',
              'grpSp',
            }.contains(e.name.local),
          )
          .toList();
      final selected = objects
          .where(
            (shape) => shape.descendants.whereType<XmlElement>().any(
              (e) =>
                  e.name.local == 'cNvPr' &&
                  e.getAttribute('id') == selectedObjectId,
            ),
          )
          .firstOrNull;
      if (selected == null) throw StateError('Select an object first');
      final from = objects.indexOf(selected);
      final to = switch (action) {
        'Top' => objects.length - 1,
        'Bottom' => 0,
        'Bring forward' => (from + 1).clamp(0, objects.length - 1),
        _ => (from - 1).clamp(0, objects.length - 1),
      };
      if (from == to) return;
      final anchor = objects[to];
      tree.children.remove(selected);
      tree.children.insert(
        tree.children.indexOf(anchor) + (to > from ? 1 : 0),
        selected,
      );
    });
  }
}
