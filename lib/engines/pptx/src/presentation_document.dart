import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:xml/xml.dart';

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

class PresentationDocument {
  PresentationDocument(this.package);

  OoxmlPackage package;
  final Map<String, PresentationTextStyle> _textStyles = {};
  final Map<String, PresentationSlideFormat> _slideFormats = {};

  static final _slideNamePattern = RegExp(r'^ppt/slides/slide(\d+)\.xml$');

  List<String> get slidePartNames {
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
      final textNodes = document.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .toList();
      if (textNodes.isNotEmpty) textNodes.first.innerText = value;
      for (final node in textNodes.skip(1)) {
        node.innerText = '';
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
        insertShapeLabel(partName, shapeName);
        return;
      }
      final id = _nextShapeId(tree);
      final preset = _shapePreset(shapeName);
      tree.children.add(
        XmlElement(XmlName('p:sp'), const <XmlAttribute>[], [
          XmlElement(XmlName('p:nvSpPr'), const <XmlAttribute>[], [
            XmlElement(XmlName('p:cNvPr'), [
              XmlAttribute(XmlName('id'), '$id'),
              XmlAttribute(XmlName('name'), shapeName),
            ]),
            XmlElement(XmlName('p:cNvSpPr')),
            XmlElement(XmlName('p:nvPr')),
          ]),
          XmlElement(XmlName('p:spPr'), const <XmlAttribute>[], [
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
            XmlElement(XmlName('a:prstGeom'), [
              XmlAttribute(XmlName('prst'), preset),
            ], [XmlElement(XmlName('a:avLst'))]),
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

  int _nextShapeId(XmlElement tree) {
    final ids = tree.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'cNvPr')
        .map(
          (element) => int.tryParse(
                element.attributes
                        .where((attribute) => attribute.name.local == 'id')
                        .firstOrNull
                        ?.value ??
                    '',
              ) ??
              0,
        );
    return (ids.isEmpty ? 1 : ids.reduce((left, right) => left > right ? left : right)) + 1;
  }

  String _shapePreset(String value) => switch (value) {
    'Diamond' => 'diamond',
    'Round speech bubble' => 'wedgeRoundRectCallout',
    'Rectangle speech bubble' => 'wedgeRectCallout',
    'Pentagon' => 'homePlate',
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
    final current = readSlideText(partName);
    replaceSlideText(partName, current.isEmpty ? value : '$current\n$value');
  }

  PresentationTextStyle textStyleFor(String partName) {
    return _textStyles[partName] ?? const PresentationTextStyle();
  }

  void toggleTextStyle(String partName, String action) {
    final style = textStyleFor(partName).toggle(action);
    _textStyles[partName] = style;
    _patchFirstRunStyle(partName, style);
  }

  PresentationSlideFormat slideFormatFor(String partName) {
    return _slideFormats[partName] ?? const PresentationSlideFormat();
  }

  void setSlideFormat(
    String partName, {
    String? background,
    bool? border,
    int? layer,
  }) {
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
      final textNode = document.descendants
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
