part of 'presentation_document.dart';

extension PresentationDocumentMutations on PresentationDocument {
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
        final result = XmlElement(XmlName(name, 'a'));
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
    final layout = _relatedPart(partName, 'slideLayout');
    final master = layout == null ? null : _relatedPart(layout, 'slideMaster');
    final sources = [
      partName,
      if (layout != null) layout,
      if (master != null) master,
    ];
    String? color;
    for (final source in sources) {
      if (!package.partNames.contains(source)) continue;
      final bg = _visualXml(source).descendants
          .whereType<XmlElement>()
          .where((e) => e.name.local == 'bg')
          .firstOrNull;
      color = _themeColor(this, bg, source);
      if (color != null) break;
    }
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
