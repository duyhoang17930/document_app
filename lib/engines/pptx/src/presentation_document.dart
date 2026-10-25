import 'dart:convert';
import 'dart:typed_data';

import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:xml/xml.dart';

part 'presentation_slides.dart';
part 'presentation_visuals.dart';
part 'presentation_mutations.dart';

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
    this.imageIsSvg = false,
    this.customPathData,
    this.rotationDegrees = 0,
    this.flipHorizontal = false,
    this.flipVertical = false,
    this.cropLeft = 0,
    this.cropTop = 0,
    this.cropRight = 0,
    this.cropBottom = 0,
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
  final bool editable, unsupported, flipHorizontal, flipVertical;
  final PresentationChart? chart;
  final String id, text, preset, fontColor, fontFamily, textAlign;
  final Float64List? customPathData;
  final double left,
      top,
      width,
      height,
      borderWidth,
      fontSize,
      rotationDegrees,
      cropLeft,
      cropTop,
      cropRight,
      cropBottom;
  final String? fill, border;
  final Uint8List? image;
  final bool imageIsSvg;
  final bool bold, italic, underline, strikeThrough;
}

class PresentationDocument {
  PresentationDocument(this.package);

  OoxmlPackage package;
  Object? _visualCacheKey;
  final Map<String, List<PresentationVisual>> _visualCache = {};
  final Map<String, XmlDocument> _visualXmlCache = {};
  final Map<String, Uint8List> _visualMediaCache = {};
  final Map<String, Map<String, XmlElement>> _placeholderCache = {};
  final Map<String, Map<String, String>> _relationshipTargetCache = {};
  final Map<String, Map<String, String?>> _relatedPartCache = {};
  final Map<String, String> _themeColorCache = {};
  ({double width, double height})? _slideSizeCache;
  OoxmlPackage? _visualXmlPackage, _slideSizePackage;
  int _slideSizeRevision = -1;
  int _visualXmlRevision = -1;
  final Map<String, PresentationTextStyle> _textStyles = {};
  final Map<String, PresentationSlideFormat> _slideFormats = {};
  String? selectedObjectId;

  XmlDocument _visualXml(String part) {
    if (!identical(_visualXmlPackage, package) ||
        _visualXmlRevision != package.revision) {
      _visualXmlCache.clear();
      _visualMediaCache.clear();
      _placeholderCache.clear();
      _relationshipTargetCache.clear();
      _relatedPartCache.clear();
      _themeColorCache.clear();
      _slideSizeCache = null;
      _visualXmlPackage = package;
      _slideSizePackage = package;
      _visualXmlRevision = package.revision;
    }
    return _visualXmlCache.putIfAbsent(part, () => package.readXml(part));
  }

  Map<String, XmlElement> _placeholderDefinitions(String part) =>
      _placeholderCache.putIfAbsent(part, () {
        final tree = _visualXml(part).descendants
            .whereType<XmlElement>()
            .where((element) => element.name.local == 'spTree')
            .firstOrNull;
        return {
          for (final element in _visualShapes(tree))
            if ({
              'sp',
              'pic',
              'cxnSp',
              'graphicFrame',
            }.contains(element.name.local))
              if (_placeholderKey(element) case final String key) key: element,
        };
      });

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
    if (identical(_slideSizePackage, package) &&
        _slideSizeRevision == package.revision &&
        _slideSizeCache != null) {
      return _slideSizeCache!;
    }
    final size = package.partNames.contains('ppt/presentation.xml')
        ? _visualXml('ppt/presentation.xml').descendants
              .whereType<XmlElement>()
              .where((e) => e.name.local == 'sldSz')
              .firstOrNull
        : null;
    final resolved = (
      width:
          (double.tryParse(size?.getAttribute('cx') ?? '') ?? 12192000) / 12700,
      height:
          (double.tryParse(size?.getAttribute('cy') ?? '') ?? 6858000) / 12700,
    );
    _slideSizeCache = resolved;
    _slideSizePackage = package;
    _slideSizeRevision = package.revision;
    return resolved;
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
    // Keep parsed slide visuals for the whole deck. Image bytes are references
    // into the package, so revisiting slides does not duplicate their data.
    _visualCache[part] = result;
    return result;
  }

  /// Prepare the first visible slide in the opening isolate, but do not send
  /// its large temporary XML trees across to the UI isolate.
  void prepareInitialPreview() {
    final first = slidePartNames.firstOrNull;
    if (first != null) visualObjects(first);
    _placeholderCache.clear();
    _visualXmlCache.clear();
  }

  List<PresentationVisual> _readVisualObjects(String part) {
    final document = _visualXml(part);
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
        ? descendant(_visualXml('ppt/presentation.xml').rootElement, 'sldSz')
        : null;
    final slideWidth =
        double.tryParse(size?.getAttribute('cx') ?? '') ?? 12192000;
    final slideHeight =
        double.tryParse(size?.getAttribute('cy') ?? '') ?? 6858000;
    final flattened = _flattenVisualNodes(part);
    final targetsBySource = <String, Map<String, String>>{
      for (final source in {part, for (final entry in flattened) entry.$2})
        source: _relationshipTargets(source),
    };
    final result = <PresentationVisual>[];
    for (final entry in flattened) {
      final object = entry.$1;
      final targets = targetsBySource[entry.$2] ?? const <String, String>{};
      final id = descendant(object, 'cNvPr')?.getAttribute('id') ?? '';
      final transform = descendant(object, 'xfrm');
      final offset = child(transform, 'off');
      final extent = child(transform, 'ext');
      final properties = child(object, 'spPr');
      final line = child(properties, 'ln');
      final pictureCrop = descendant(
        child(object, 'blipFill') ?? child(properties, 'blipFill'),
        'srcRect',
      );
      double crop(String side) =>
          ((_vNum(pictureCrop, side) / 100000).clamp(0, .98)).toDouble();
      final textBody = child(object, 'txBody');
      final textProperties = descendant(textBody, 'rPr');
      final inheritedPlaceholder = _matchingPlaceholder(this, part, object);
      final inheritedProperties = child(inheritedPlaceholder, 'spPr');
      final inheritedLine = child(inheritedProperties, 'ln');
      final geometry =
          properties?.childElements
              .where(
                (e) => e.name.local == 'custGeom' || e.name.local == 'prstGeom',
              )
              .firstOrNull ??
          inheritedProperties?.childElements
              .where(
                (e) => e.name.local == 'custGeom' || e.name.local == 'prstGeom',
              )
              .firstOrNull;
      final inheritedTextProperties = child(inheritedPlaceholder, 'txBody')
          ?.descendants
          .whereType<XmlElement>()
          .where(
            (element) =>
                element.name.local == 'defRPr' ||
                element.name.local == 'rPr' ||
                element.name.local == 'endParaRPr',
          )
          .firstOrNull;
      final effectiveTextProperties =
          textProperties?.getAttribute('sz') != null ||
              descendant(textProperties, 'solidFill') != null
          ? textProperties
          : inheritedTextProperties ?? textProperties;
      final blip = descendant(
        child(object, 'blipFill') ?? child(properties, 'blipFill'),
        'blip',
      );
      final embed = blip?.attributes
          .where((a) => a.name.local == 'embed')
          .firstOrNull
          ?.value;
      final chartRef = object.name.local == 'graphicFrame'
          ? descendant(object, 'chart')
          : null;
      final chartId = chartRef?.attributes
          .where((a) => a.name.local == 'id')
          .firstOrNull
          ?.value;
      final chartPart = chartId == null ? null : targets[chartId];
      final chart = chartPart == null ? null : readChart(chartPart);
      final target = embed == null ? null : targets[embed];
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
          rotationDegrees: (_vNum(transform, 'rot') / 60000).remainder(360),
          flipHorizontal: transform?.getAttribute('flipH') == '1',
          flipVertical: transform?.getAttribute('flipV') == '1',
          cropLeft: crop('l'),
          cropTop: crop('t'),
          cropRight: crop('r'),
          cropBottom: crop('b'),
          text: chartRef != null && chart == null
              ? 'This chart requires its original presentation viewer.'
              : (textBody?.descendants ?? const <XmlNode>[])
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
              ? _visualMediaCache.putIfAbsent(
                  target,
                  () => package.partBytesView(target),
                )
              : null,
          imageIsSvg: target?.toLowerCase().endsWith('.svg') ?? false,
          preset:
              geometry?.getAttribute('prst') ??
              (geometry?.name.local == 'custGeom' ? 'custom' : 'rect'),
          customPathData: _normalizedCustomPath(
            geometry?.name.local == 'custGeom' ? geometry : null,
          ),
          fill: _themeColor(this, child(properties, 'solidFill'), entry.$2),
          border: _themeColor(this, line ?? inheritedLine, entry.$2),
          borderWidth: _lineWidth(line ?? inheritedLine) / 12700,
          fontSize:
              (double.tryParse(
                    effectiveTextProperties?.getAttribute('sz') ?? '',
                  ) ??
                  1800) /
              100,
          fontColor:
              _themeColor(
                this,
                child(textProperties, 'solidFill') ??
                    child(effectiveTextProperties, 'solidFill'),
                entry.$2,
              ) ??
              '000000',
          fontFamily:
              descendant(textProperties, 'latin')?.getAttribute('typeface') ??
              'Arial',
          textAlign:
              descendant(textBody, 'pPr')?.getAttribute('algn') ??
              descendant(
                inheritedPlaceholder,
                'lvl1pPr',
              )?.getAttribute('algn') ??
              'l',
          bold: effectiveTextProperties?.getAttribute('b') == '1',
          italic: effectiveTextProperties?.getAttribute('i') == '1',
          underline:
              effectiveTextProperties?.getAttribute('u') != null &&
              effectiveTextProperties?.getAttribute('u') != 'none',
          strikeThrough:
              effectiveTextProperties?.getAttribute('strike') != null &&
              effectiveTextProperties?.getAttribute('strike') != 'noStrike',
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
}
