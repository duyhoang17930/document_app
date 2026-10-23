import 'dart:convert';
import 'dart:typed_data';

import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:xml/xml.dart';

part 'presentation_slides.dart';
part 'presentation_visuals.dart';

class PresentationSnapshot {
  const PresentationSnapshot({
    required this.packageBytes,
    required this.textStyles,
    required this.slideFormats,
  });

  final List<int> packageBytes;
  final Map<String, PresentationTextStyle> textStyles;
  final Map<String, PresentationSlideFormat> slideFormats;
}

class PresentationTextStyle {
  const PresentationTextStyle({
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strikeThrough = false,
  });

  final bool bold;
  final bool italic;
  final bool underline;
  final bool strikeThrough;

  PresentationTextStyle toggle(String action) => switch (action) {
    'Bold' => PresentationTextStyle(
      bold: !bold,
      italic: italic,
      underline: underline,
      strikeThrough: strikeThrough,
    ),
    'Italic' => PresentationTextStyle(
      bold: bold,
      italic: !italic,
      underline: underline,
      strikeThrough: strikeThrough,
    ),
    'Underline' => PresentationTextStyle(
      bold: bold,
      italic: italic,
      underline: !underline,
      strikeThrough: strikeThrough,
    ),
    'Strike' => PresentationTextStyle(
      bold: bold,
      italic: italic,
      underline: underline,
      strikeThrough: !strikeThrough,
    ),
    _ => this,
  };
}

class PresentationSlideFormat {
  const PresentationSlideFormat({
    this.background = 'white',
    this.border = false,
    this.layer = 0,
  });

  final String background;
  final bool border;
  final int layer;

  PresentationSlideFormat copyWith({
    String? background,
    bool? border,
    int? layer,
  }) {
    return PresentationSlideFormat(
      background: background ?? this.background,
      border: border ?? this.border,
      layer: layer ?? this.layer,
    );
  }
}

class PresentationChart {
  const PresentationChart(this.kind, this.categories, this.series, this.names);
  final String kind;
  final List<String> categories, names;
  final List<List<double>> series;
}

class PresentationVisual {
  const PresentationVisual({
    required this.id,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    this.text = '',
    this.image,
    this.preset = 'rect',
    this.fill,
    this.border,
    this.borderWidth = 0,
    this.fontSize = 18,
    this.fontColor = '000000',
    this.fontFamily = 'Arial',
    this.textAlign = 'l',
    this.bold = false,
    this.italic = false,
    this.underline = false,
    this.strikeThrough = false,
    this.editable = true,
    this.chart,
    this.unsupported = false,
  });
  final bool editable, unsupported;
  final PresentationChart? chart;
  final String id, text, preset, fontColor, fontFamily, textAlign;
  final double left, top, width, height, borderWidth, fontSize;
  final String? fill, border;
  final Uint8List? image;
  final bool bold, italic, underline, strikeThrough;
}

class PresentationDocument {
  PresentationDocument(this.package);

  OoxmlPackage package;
  Object? _visualCacheKey;
  final Map<String, List<PresentationVisual>> _visualCache = {};
  final Map<String, PresentationTextStyle> _textStyles = {};
  final Map<String, PresentationSlideFormat> _slideFormats = {};
  String? selectedObjectId;

  XmlElement _textRoot(XmlDocument document) {
    final shapes = document.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'sp' || e.name.local == 'pic')
        .toList();
    return shapes
            .where(
              (shape) => shape.descendants.whereType<XmlElement>().any(
                (e) =>
                    e.name.local == 'cNvPr' &&
                    e.getAttribute('id') == selectedObjectId,
              ),
            )
            .firstOrNull ??
        shapes.firstOrNull ??
        document.rootElement;
  }

  ({double width, double height}) get slideSize {
    final size = package.partNames.contains('ppt/presentation.xml')
        ? package
              .readXml('ppt/presentation.xml')
              .descendants
              .whereType<XmlElement>()
              .where((e) => e.name.local == 'sldSz')
              .firstOrNull
        : null;
    return (
      width:
          (double.tryParse(size?.getAttribute('cx') ?? '') ?? 12192000) / 12700,
      height:
          (double.tryParse(size?.getAttribute('cy') ?? '') ?? 6858000) / 12700,
    );
  }

  List<PresentationVisual> visualObjects(String part) {
    final key = (package, package.revision);
    if (_visualCacheKey != key) {
      _visualCache.clear();
      _visualCacheKey = key;
    }
    final cached = _visualCache[part];
    if (cached != null) return cached;
    final result = List<PresentationVisual>.unmodifiable(
      _readVisualObjects(part),
    );
    // Bound retained image data while navigating large presentations.
    if (_visualCache.length >= 8) _visualCache.remove(_visualCache.keys.first);
    _visualCache[part] = result;
    return result;
  }

  List<PresentationVisual> _readVisualObjects(String part) {
    final document = package.readXml(part);
    final tree = document.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'spTree')
        .firstOrNull;
    if (tree == null) return [];
    XmlElement? child(XmlElement? node, String name) =>
        node?.childElements.where((e) => e.name.local == name).firstOrNull;
    XmlElement? descendant(XmlElement? node, String name) => node?.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == name)
        .firstOrNull;
    final size = package.partNames.contains('ppt/presentation.xml')
        ? descendant(
            package.readXml('ppt/presentation.xml').rootElement,
            'sldSz',
          )
        : null;
    final slideWidth =
        double.tryParse(size?.getAttribute('cx') ?? '') ?? 12192000;
    final slideHeight =
        double.tryParse(size?.getAttribute('cy') ?? '') ?? 6858000;
    final relPart = _relationshipsPartName(part);
    final targets = <String, String>{
      if (package.partNames.contains(relPart))
        for (final rel in package.readXml(relPart).rootElement.childElements)
          if (rel.getAttribute('TargetMode') != 'External')
            rel.getAttribute('Id')!: _resolveRelationshipTarget(
              part,
              rel.getAttribute('Target')!,
            ),
    };
    final result = <PresentationVisual>[];
    for (final entry in _flattenVisualNodes(part)) {
      final object = entry.$1;
      if (entry.$2 != part) {
        final sourceRels = _relationshipsPartName(entry.$2);
        if (package.partNames.contains(sourceRels)) {
          for (final rel
              in package.readXml(sourceRels).rootElement.childElements) {
            if (rel.getAttribute('TargetMode') != 'External') {
              targets['${entry.$2}:${rel.getAttribute('Id')}'] =
                  _resolveRelationshipTarget(
                    entry.$2,
                    rel.getAttribute('Target')!,
                  );
            }
          }
        }
      }
      final id = descendant(object, 'cNvPr')?.getAttribute('id') ?? '';
      final transform = descendant(object, 'xfrm');
      final offset = child(transform, 'off');
      final extent = child(transform, 'ext');
      final properties = child(object, 'spPr');
      final line = child(properties, 'ln');
      final textProperties = descendant(object, 'rPr');
      final blip = descendant(object, 'blip');
      final embed = blip?.attributes
          .where((a) => a.name.local == 'embed')
          .firstOrNull
          ?.value;
      final chartRef = descendant(object, 'chart');
      final chartId = chartRef?.attributes
          .where((a) => a.name.local == 'id')
          .firstOrNull
          ?.value;
      final chartPart =
          targets[entry.$2 == part ? chartId : '${entry.$2}:$chartId'];
      final chart = chartPart == null ? null : readChart(chartPart);
      final target = targets[entry.$2 == part ? embed : '${entry.$2}:$embed'];
      result.add(
        PresentationVisual(
          id: entry.$3 ? id : '${entry.$2}:$id',
          editable: entry.$3,
          chart: chart,
          unsupported:
              object.getAttribute('unsupported') == '1' ||
              (chartRef != null &&
                  (chart == null || chart.series.every((s) => s.isEmpty))),
          left:
              (double.tryParse(offset?.getAttribute('x') ?? '') ?? 0) /
              slideWidth,
          top:
              (double.tryParse(offset?.getAttribute('y') ?? '') ?? 0) /
              slideHeight,
          width:
              (double.tryParse(extent?.getAttribute('cx') ?? '') ??
                  slideWidth) /
              slideWidth,
          height:
              (double.tryParse(extent?.getAttribute('cy') ?? '') ??
                  slideHeight) /
              slideHeight,
          text: chartRef != null && chart == null
              ? 'This chart requires its original presentation viewer.'
              : object.descendants
                    .whereType<XmlElement>()
                    .where((e) => e.name.local == 'p')
                    .map(
                      (p) => p.descendants
                          .whereType<XmlElement>()
                          .where((e) => e.name.local == 't')
                          .map((e) => e.innerText)
                          .join(),
                    )
                    .join('\n'),
          image: target != null && package.partNames.contains(target)
              ? package.partBytes(target)
              : null,
          preset:
              descendant(properties, 'prstGeom')?.getAttribute('prst') ??
              'rect',
          fill: descendant(
            child(properties, 'solidFill'),
            'srgbClr',
          )?.getAttribute('val'),
          border: descendant(line, 'srgbClr')?.getAttribute('val'),
          borderWidth:
              (double.tryParse(line?.getAttribute('w') ?? '') ?? 0) / 12700,
          fontSize:
              (double.tryParse(textProperties?.getAttribute('sz') ?? '') ??
                  1800) /
              100,
          fontColor:
              descendant(textProperties, 'srgbClr')?.getAttribute('val') ??
              '000000',
          fontFamily:
              descendant(textProperties, 'latin')?.getAttribute('typeface') ??
              'Arial',
          textAlign: descendant(object, 'pPr')?.getAttribute('algn') ?? 'l',
          bold: textProperties?.getAttribute('b') == '1',
          italic: textProperties?.getAttribute('i') == '1',
          underline:
              textProperties?.getAttribute('u') != null &&
              textProperties?.getAttribute('u') != 'none',
          strikeThrough:
              textProperties?.getAttribute('strike') != null &&
              textProperties?.getAttribute('strike') != 'noStrike',
        ),
      );
    }
    return result;
  }

  String editableText(String partName) => _textRoot(package.readXml(partName))
      .descendants
      .whereType<XmlElement>()
      .where((e) => e.name.local == 'p')
      .map(
        (p) => p.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == 't')
            .map((e) => e.innerText)
            .join(),
      )
      .join('\n');

  static final _slideNamePattern = RegExp(r'^ppt/slides/slide(\d+)\.xml$');

  List<String> get slidePartNames {
    if (package.partNames.contains('ppt/presentation.xml') &&
        package.partNames.contains('ppt/_rels/presentation.xml.rels')) {
      final targets = <String, String>{
        for (final relation
            in package
                .readXml('ppt/_rels/presentation.xml.rels')
                .rootElement
                .childElements)
          if (relation.getAttribute('Type')?.endsWith('/slide') ?? false)
            relation.getAttribute('Id')!: _resolveRelationshipTarget(
              'ppt/presentation.xml',
              relation.getAttribute('Target')!,
            ),
      };
      return [
        for (final slide
            in package
                .readXml('ppt/presentation.xml')
                .descendants
                .whereType<XmlElement>()
                .where((e) => e.name.local == 'sldId'))
          for (final attr in slide.attributes.where(
            (a) => a.name.local == 'id' && a.name.prefix != null,
          ))
            if (targets[attr.value] != null) targets[attr.value]!,
      ];
    }
    final names = package.partNames
        .where((name) => _slideNamePattern.hasMatch(name))
        .toList();
    names.sort((left, right) {
      final leftNumber = int.parse(
        _slideNamePattern.firstMatch(left)!.group(1)!,
      );
      final rightNumber = int.parse(
        _slideNamePattern.firstMatch(right)!.group(1)!,
      );
      return leftNumber.compareTo(rightNumber);
    });
    return names;
  }

  List<String> get slideTexts {
    return slidePartNames.map(_readSlideText).toList(growable: false);
  }

  String readSlideText(String partName) {
    return _readSlideText(partName);
  }

  void replaceSlideText(String partName, String value) {
    package.patchXml(partName, (document) {
      final body = _textRoot(
        document,
      ).childElements.where((e) => e.name.local == 'txBody').firstOrNull;
      if (body == null) {
        throw StateError('Selected object has no editable text body');
      }
      final paragraphs = body.childElements
          .where((e) => e.name.local == 'p')
          .toList();
      final lines = value.split('\n');
      for (var i = 0; i < lines.length; i++) {
        final paragraph = i < paragraphs.length
            ? paragraphs[i]
            : XmlElement(XmlName('a:p'));
        if (paragraph.parent == null) {
          final properties = paragraphs.lastOrNull?.childElements
              .where((e) => e.name.local == 'pPr')
              .firstOrNull;
          if (properties != null) paragraph.children.add(properties.copy());
          body.children.add(paragraph);
        }
        final nodes = paragraph.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == 't')
            .toList();
        final old = nodes.map((e) => e.innerText).join();
        final next = lines[i];
        if (old == next) continue;
        if (nodes.isEmpty) {
          paragraph.children.add(
            XmlElement(XmlName('a:r'), [], [
              XmlElement(XmlName('a:t'), [], [XmlText(next)]),
            ]),
          );
          continue;
        }
        var prefix = 0;
        while (prefix < old.length &&
            prefix < next.length &&
            old[prefix] == next[prefix]) {
          prefix++;
        }
        var suffix = 0;
        while (suffix < old.length - prefix &&
            suffix < next.length - prefix &&
            old[old.length - suffix - 1] == next[next.length - suffix - 1]) {
          suffix++;
        }
        final inserted = next.substring(prefix, next.length - suffix);
        var offset = 0;
        var added = false;
        for (final node in nodes) {
          final text = node.innerText;
          final end = offset + text.length;
          final keepBefore = (prefix - offset).clamp(0, text.length);
          final keepAfter = (old.length - suffix - offset).clamp(
            0,
            text.length,
          );
          var updated = text.substring(0, keepBefore);
          if (!added && prefix <= end) {
            updated += inserted;
            added = true;
          }
          updated += text.substring(keepAfter);
          node.innerText = updated;
          offset = end;
        }
      }
      for (final paragraph in paragraphs.skip(lines.length)) {
        body.children.remove(paragraph);
      }
    });
  }

  void insertShapeLabel(String partName, String shapeName) {
    final current = readSlideText(partName);
    replaceSlideText(
      partName,
      current.isEmpty ? '[$shapeName]' : '$current\n[$shapeName]',
    );
  }

  void insertShape(String partName, String shapeName) {
    package.patchXml(partName, (document) {
      final tree = document.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'spTree')
          .firstOrNull;
      if (tree == null) {
        throw StateError('This slide has no native shape tree.');
      }
      final id = _nextShapeId(tree);
      selectedObjectId = '$id';
      final preset = _shapePreset(shapeName);
      tree.children.add(
        XmlElement(XmlName('p:sp'), const <XmlAttribute>[], [
          XmlElement(XmlName('p:nvSpPr'), const <XmlAttribute>[], [
            XmlElement(XmlName('p:cNvPr'), [
              XmlAttribute(XmlName('id'), '$id'),
              XmlAttribute(XmlName('name'), shapeName),
            ]),
            XmlElement(XmlName('p:cNvSpPr'), [
              if (shapeName == 'Text box') XmlAttribute(XmlName('txBox'), '1'),
            ]),
            XmlElement(XmlName('p:nvPr')),
          ]),
          XmlElement(XmlName('p:spPr'), const <XmlAttribute>[], [
            if (shapeName != 'Text box') ...[
              XmlElement(XmlName('a:solidFill'), [], [
                XmlElement(XmlName('a:srgbClr'), [
                  XmlAttribute(XmlName('val'), 'DBEAFE'),
                ]),
              ]),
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
            ],
            XmlElement(XmlName('a:xfrm'), const <XmlAttribute>[], [
              XmlElement(XmlName('a:off'), [
                XmlAttribute(XmlName('x'), '914400'),
                XmlAttribute(XmlName('y'), '914400'),
              ]),
              XmlElement(XmlName('a:ext'), [
                XmlAttribute(XmlName('cx'), '3657600'),
                XmlAttribute(XmlName('cy'), '1828800'),
              ]),
            ]),
            XmlElement(
              XmlName('a:prstGeom'),
              [XmlAttribute(XmlName('prst'), preset)],
              [XmlElement(XmlName('a:avLst'))],
            ),
          ]),
          XmlElement(XmlName('p:txBody'), const <XmlAttribute>[], [
            XmlElement(XmlName('a:bodyPr')),
            XmlElement(XmlName('a:lstStyle')),
            XmlElement(XmlName('a:p'), const <XmlAttribute>[], [
              XmlElement(XmlName('a:r'), const <XmlAttribute>[], [
                XmlElement(XmlName('a:rPr'), [
                  XmlAttribute(XmlName('lang'), 'en-US'),
                ]),
                XmlElement(XmlName('a:t'), const <XmlAttribute>[], [
                  XmlText(shapeName),
                ]),
              ]),
            ]),
          ]),
        ]),
      );
    });
  }

  /// Embeds an image in the presentation and adds a native `p:pic` element
  /// to the selected slide. The package relationship is kept in the slide's
  /// relationship part so PowerPoint can resolve the image on open.
  void insertImage(
    String partName,
    Uint8List bytes, {
    required String extension,
  }) {
    final normalizedExtension = extension.toLowerCase() == 'jpeg'
        ? 'jpg'
        : extension.toLowerCase();
    if (!const {'png', 'jpg'}.contains(normalizedExtension)) {
      throw ArgumentError.value(extension, 'extension', 'Use PNG or JPG.');
    }
    final mediaName = _nextMediaName(normalizedExtension);
    package.addPart(mediaName, bytes);

    final relationshipsName = _relationshipsPartName(partName);
    final relationships = package.partNames.contains(relationshipsName)
        ? package.readXml(relationshipsName)
        : XmlDocument([XmlElement(XmlName('Relationships'))]);
    final relationshipId = _nextRelationshipId(relationships);
    relationships.rootElement.children.add(
      XmlElement(XmlName('Relationship'), [
        XmlAttribute(XmlName('Id'), relationshipId),
        XmlAttribute(
          XmlName('Type'),
          'http://schemas.openxmlformats.org/officeDocument/2006/relationships/image',
        ),
        XmlAttribute(
          XmlName('Target'),
          '../media/${mediaName.split('/').last}',
        ),
      ]),
    );
    if (package.partNames.contains(relationshipsName)) {
      package.replacePart(
        relationshipsName,
        Uint8List.fromList(
          utf8.encode(relationships.toXmlString(pretty: false)),
        ),
      );
    } else {
      package.addPart(
        relationshipsName,
        Uint8List.fromList(
          utf8.encode(relationships.toXmlString(pretty: false)),
        ),
      );
    }

    _ensureImageContentType(normalizedExtension);
    package.patchXml(partName, (document) {
      final tree = document.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'spTree')
          .firstOrNull;
      if (tree == null) return;
      final id = _nextShapeId(tree);
      tree.children.add(_pictureElement(id, relationshipId));
    });
  }

  int imageCount(String partName) {
    final document = package.readXml(partName);
    return document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'pic')
        .length;
  }

  List<Uint8List> imageBytes(String partName) {
    final document = package.readXml(partName);
    final relationshipsName = _relationshipsPartName(partName);
    if (!package.partNames.contains(relationshipsName)) return const [];
    final relationships = package.readXml(relationshipsName);
    final targets = <String, String>{
      for (final relation
          in relationships.rootElement.children.whereType<XmlElement>().where(
            (element) => element.name.local == 'Relationship',
          ))
        if (relation.getAttribute('Type')?.endsWith('/image') ?? false)
          relation.getAttribute('Id')!: relation.getAttribute('Target')!,
    };
    final result = <Uint8List>[];
    for (final picture in document.descendants.whereType<XmlElement>().where(
      (element) => element.name.local == 'pic',
    )) {
      final blip = picture.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'blip')
          .firstOrNull;
      final relationshipId = blip?.attributes
          .where((attribute) => attribute.name.local == 'embed')
          .firstOrNull
          ?.value;
      final target = relationshipId == null ? null : targets[relationshipId];
      if (target == null) continue;
      final packageName = _resolveRelationshipTarget(partName, target);
      if (package.partNames.contains(packageName)) {
        result.add(package.partBytes(packageName));
      }
    }
    return result;
  }

  int _nextShapeId(XmlElement tree) {
    final ids = tree.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'cNvPr')
        .map(
          (element) =>
              int.tryParse(
                element.attributes
                        .where((attribute) => attribute.name.local == 'id')
                        .firstOrNull
                        ?.value ??
                    '',
              ) ??
              0,
        );
    return (ids.isEmpty
            ? 1
            : ids.reduce((left, right) => left > right ? left : right)) +
        1;
  }

  String _nextMediaName(String extension) {
    var index = 1;
    while (package.partNames.contains('ppt/media/image$index.$extension')) {
      index++;
    }
    return 'ppt/media/image$index.$extension';
  }

  String _relationshipsPartName(String partName) {
    final slash = partName.lastIndexOf('/');
    final directory = partName.substring(0, slash);
    final fileName = partName.substring(slash + 1);
    return '$directory/_rels/$fileName.rels';
  }

  String _nextRelationshipId(XmlDocument relationships) {
    final ids = relationships.rootElement.children
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'Relationship')
        .map(
          (element) =>
              int.tryParse(
                (element.getAttribute('Id') ?? '').replaceFirst('rId', ''),
              ) ??
              0,
        );
    final next = ids.isEmpty
        ? 1
        : ids.reduce((left, right) => left > right ? left : right) + 1;
    return 'rId$next';
  }

  String _resolveRelationshipTarget(String partName, String target) {
    final slash = partName.lastIndexOf('/');
    final directory = partName.substring(0, slash);
    final segments = '$directory/$target'.split('/');
    final resolved = <String>[];
    for (final segment in segments) {
      if (segment.isEmpty || segment == '.') continue;
      if (segment == '..') {
        if (resolved.isNotEmpty) resolved.removeLast();
      } else {
        resolved.add(segment);
      }
    }
    return resolved.join('/');
  }

  void _ensureImageContentType(String extension) {
    const contentTypes = '[Content_Types].xml';
    if (!package.partNames.contains(contentTypes)) return;
    package.patchXml(contentTypes, (document) {
      final hasDefault = document.rootElement.children
          .whereType<XmlElement>()
          .any(
            (element) =>
                element.name.local == 'Default' &&
                element.getAttribute('Extension') == extension,
          );
      if (hasDefault) return;
      document.rootElement.children.add(
        XmlElement(XmlName('Default'), [
          XmlAttribute(XmlName('Extension'), extension),
          XmlAttribute(
            XmlName('ContentType'),
            extension == 'png' ? 'image/png' : 'image/jpeg',
          ),
        ]),
      );
    });
  }

  XmlElement _pictureElement(int id, String relationshipId) {
    return XmlElement(XmlName('p:pic'), const <XmlAttribute>[], [
      XmlElement(XmlName('p:nvPicPr'), const <XmlAttribute>[], [
        XmlElement(XmlName('p:cNvPr'), [
          XmlAttribute(XmlName('id'), '$id'),
          XmlAttribute(XmlName('name'), 'Picture $id'),
        ]),
        XmlElement(XmlName('p:cNvPicPr')),
        XmlElement(XmlName('p:nvPr')),
      ]),
      XmlElement(XmlName('p:blipFill'), const <XmlAttribute>[], [
        XmlElement(XmlName('a:blip'), [
          XmlAttribute(XmlName('r:embed'), relationshipId),
        ]),
        XmlElement(XmlName('a:stretch'), const <XmlAttribute>[], [
          XmlElement(XmlName('a:fillRect')),
        ]),
      ]),
      XmlElement(XmlName('p:spPr'), const <XmlAttribute>[], [
        XmlElement(XmlName('a:xfrm'), const <XmlAttribute>[], [
          XmlElement(XmlName('a:off'), [
            XmlAttribute(XmlName('x'), '914400'),
            XmlAttribute(XmlName('y'), '914400'),
          ]),
          XmlElement(XmlName('a:ext'), [
            XmlAttribute(XmlName('cx'), '3657600'),
            XmlAttribute(XmlName('cy'), '2743200'),
          ]),
        ]),
        XmlElement(
          XmlName('a:prstGeom'),
          [XmlAttribute(XmlName('prst'), 'rect')],
          [XmlElement(XmlName('a:avLst'))],
        ),
      ]),
    ]);
  }

  String _shapePreset(String value) => switch (value) {
    'Diamond' => 'diamond',
    'Round speech bubble' => 'wedgeRoundRectCallout',
    'Rectangle speech bubble' => 'wedgeRectCallout',
    'Pentagon' => 'pentagon',
    'Star' => 'star5',
    'Circle' => 'ellipse',
    'Triangle' => 'triangle',
    'Arrow' => 'rightArrow',
    'Double arrow' => 'leftRightArrow',
    'Text box' => 'rect',
    'Line' => 'line',
    'Arrow line' => 'line',
    'Square' => 'rect',
    'Rounded rectangle' => 'roundRect',
    _ => 'rect',
  };

  void appendSlideText(String partName, String value) {
    final current = editableText(partName);
    replaceSlideText(partName, current.isEmpty ? value : '$current\n$value');
  }

  PresentationTextStyle textStyleFor(String partName) {
    final properties = _textRoot(package.readXml(partName)).descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'rPr')
        .firstOrNull;
    return PresentationTextStyle(
      bold: properties?.getAttribute('b') == '1',
      italic: properties?.getAttribute('i') == '1',
      underline: properties?.getAttribute('u') == 'sng',
      strikeThrough: properties?.getAttribute('strike') == 'sng',
    );
  }

  void formatSelectedText(
    String partName, {
    String? fontFamily,
    double? fontSize,
    String? color,
    String? fill,
    String? alignment,
  }) {
    if (selectedObjectId == null) return;
    package.patchXml(partName, (document) {
      final root = _textRoot(document);
      XmlElement ensure(XmlElement parent, String name) {
        final found = parent.childElements
            .where((e) => e.name.local == name)
            .firstOrNull;
        if (found != null) return found;
        final result = XmlElement(XmlName('a:$name'));
        if (name == 'pPr' || name == 'rPr') {
          parent.children.insert(0, result);
        } else {
          parent.children.add(result);
        }
        return result;
      }

      void setColor(XmlElement properties, String value) {
        properties.children.removeWhere(
          (e) =>
              e is XmlElement &&
              {
                'solidFill',
                'noFill',
                'gradFill',
                'pattFill',
                'blipFill',
                'grpFill',
              }.contains(e.name.local),
        );
        properties.children.insert(
          0,
          XmlElement(XmlName('a:solidFill'), [], [
            XmlElement(XmlName('a:srgbClr'), [
              XmlAttribute(
                XmlName('val'),
                value.replaceAll('#', '').toUpperCase(),
              ),
            ]),
          ]),
        );
      }

      if (fill != null) {
        final properties = root.childElements
            .where((e) => e.name.local == 'spPr')
            .firstOrNull;
        if (properties != null) setColor(properties, fill);
      }
      for (final paragraph
          in root.descendants
              .whereType<XmlElement>()
              .where((e) => e.name.local == 'p')
              .toList()) {
        if (alignment != null) {
          ensure(paragraph, 'pPr').setAttribute('algn', alignment);
        }
        final properties = <XmlElement>[
          ensure(ensure(paragraph, 'pPr'), 'defRPr'),
          ensure(paragraph, 'endParaRPr'),
        ];
        for (final run
            in paragraph.childElements
                .where((e) => e.name.local == 'r')
                .toList()) {
          properties.add(ensure(run, 'rPr'));
        }
        for (final prop in properties) {
          if (fontFamily != null) {
            ensure(prop, 'latin').setAttribute('typeface', fontFamily);
          }
          if (fontSize != null) {
            prop.setAttribute('sz', '${(fontSize.clamp(8, 96) * 100).round()}');
          }
          if (color != null) setColor(prop, color);
        }
      }
    });
  }

  void deleteSelectedObject(String partName) {
    if (selectedObjectId == null) return;
    package.patchXml(partName, (document) {
      final shape = _textRoot(document);
      shape.parent?.children.remove(shape);
    });
    selectedObjectId = null;
  }

  void toggleTextStyle(String partName, String action) {
    final style = textStyleFor(partName).toggle(action);
    _textStyles[partName] = style;
    _patchFirstRunStyle(partName, style);
  }

  PresentationSlideFormat slideFormatFor(String partName) {
    if (_slideFormats.containsKey(partName)) return _slideFormats[partName]!;
    final bg = package
        .readXml(partName)
        .descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'bg')
        .firstOrNull;
    final color = bg?.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'srgbClr')
        .firstOrNull
        ?.getAttribute('val');
    return PresentationSlideFormat(
      background: switch (color) {
        'DBEAFE' => 'blue',
        'FEF3C7' => 'yellow',
        'DCFCE7' => 'green',
        _ => color == null ? 'white' : '#$color',
      },
    );
  }

  void setSlideFormat(
    String partName, {
    String? background,
    bool? border,
    int? layer,
  }) {
    if (background != null) {
      final rgb = switch (background) {
        'blue' => 'DBEAFE',
        'yellow' => 'FEF3C7',
        'green' => 'DCFCE7',
        _ => background.replaceAll('#', '').toUpperCase(),
      };
      if (!RegExp(r'^[0-9A-F]{6}$').hasMatch(rgb)) {
        throw ArgumentError('Invalid background color');
      }
      package.patchXml(partName, (document) {
        final common = document.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == 'cSld')
            .firstOrNull;
        if (common == null) return;
        common.children.removeWhere(
          (e) => e is XmlElement && e.name.local == 'bg',
        );
        common.children.insert(
          0,
          XmlElement(XmlName('p:bg'), [], [
            XmlElement(XmlName('p:bgPr'), [], [
              XmlElement(XmlName('a:solidFill'), [], [
                XmlElement(XmlName('a:srgbClr'), [
                  XmlAttribute(XmlName('val'), rgb),
                ]),
              ]),
              XmlElement(XmlName('a:effectLst')),
            ]),
          ]),
        );
      });
    }
    _slideFormats[partName] = slideFormatFor(
      partName,
    ).copyWith(background: background, border: border, layer: layer);
  }

  PresentationSnapshot snapshot() {
    return PresentationSnapshot(
      packageBytes: package.encode(),
      textStyles: Map<String, PresentationTextStyle>.from(_textStyles),
      slideFormats: Map<String, PresentationSlideFormat>.from(_slideFormats),
    );
  }

  void restore(PresentationSnapshot snapshot) {
    package = OoxmlPackage.open(snapshot.packageBytes);
    _textStyles
      ..clear()
      ..addAll(snapshot.textStyles);
    _slideFormats
      ..clear()
      ..addAll(snapshot.slideFormats);
  }

  void _patchFirstRunStyle(String partName, PresentationTextStyle style) {
    package.patchXml(partName, (document) {
      final textNode = _textRoot(document).descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .firstOrNull;
      if (textNode == null) return;
      XmlElement? run;
      var parent = textNode.parent;
      while (parent is XmlElement) {
        if (parent.name.local == 'r') {
          run = parent;
          break;
        }
        parent = parent.parent;
      }
      if (run == null) return;
      final properties = run.children
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'rPr')
          .firstOrNull;
      final rPr = properties ?? XmlElement(XmlName('a:rPr'));
      if (properties == null) run.children.insert(0, rPr);
      _setOptionalAttribute(rPr, 'b', style.bold ? '1' : null);
      _setOptionalAttribute(rPr, 'i', style.italic ? '1' : null);
      _setOptionalAttribute(rPr, 'u', style.underline ? 'sng' : null);
      _setOptionalAttribute(rPr, 'strike', style.strikeThrough ? 'sng' : null);
    });
  }

  void _setOptionalAttribute(XmlElement element, String name, String? value) {
    if (value == null) {
      element.attributes.removeWhere(
        (attribute) => attribute.name.local == name,
      );
    } else {
      element.setAttribute(name, value);
    }
  }

  String _readSlideText(String partName) {
    final document = package.readXml(partName);
    return document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 't')
        .map((element) => element.innerText)
        .join();
  }
}
