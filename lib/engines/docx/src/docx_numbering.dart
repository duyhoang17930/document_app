part of 'docx_document.dart';

const _wordNs = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
const _relsNs = 'http://schemas.openxmlformats.org/package/2006/relationships';
const _numberingType =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships/numbering';

extension DocxNumbering on DocxDocument {
  String get _numberingPath {
    const relPath = 'word/_rels/document.xml.rels';
    if (!package.partNames.contains(relPath)) return 'word/numbering.xml';
    final relationship = package
        .readXml(relPath)
        .rootElement
        .childElements
        .where(
          (e) =>
              e.getAttribute('Type') == _numberingType &&
              e.getAttribute('TargetMode') != 'External',
        )
        .firstOrNull;
    final target = relationship?.getAttribute('Target');
    return target == null
        ? 'word/numbering.xml'
        : Uri.parse(
            'word/',
          ).resolve(target).path.replaceFirst(RegExp(r'^/'), '');
  }

  String? _listFormat(XmlElement? paragraph) {
    final num = _child(_child(paragraph, 'pPr'), 'numPr');
    final id = _val(_child(num, 'numId'));
    if (id == null ||
        id == '0' ||
        !package.partNames.contains(_numberingPath)) {
      return null;
    }
    final root = package.readXml(_numberingPath).rootElement;
    final instance = root.childElements
        .where((e) => e.name.local == 'num' && _val(e, 'numId') == id)
        .firstOrNull;
    final abstractId = _val(_child(instance, 'abstractNumId'));
    final definition = root.childElements
        .where(
          (e) =>
              e.name.local == 'abstractNum' &&
              _val(e, 'abstractNumId') == abstractId,
        )
        .firstOrNull;
    final levelId = _val(_child(num, 'ilvl')) ?? '0';
    final level = definition?.childElements
        .where((e) => e.name.local == 'lvl' && _val(e, 'ilvl') == levelId)
        .firstOrNull;
    return _val(_child(level, 'numFmt'));
  }

  bool get isBulletList => _listFormat(_selectedParagraph) == 'bullet';
  bool get isNumberedList => _listFormat(_selectedParagraph) == 'decimal';
  String? listLabel(int paragraphIndex) {
    final list = paragraphs;
    final paragraph = list[paragraphIndex];
    final format = _listFormat(paragraph);
    if (format == 'bullet') return '• ';
    if (format != 'decimal') return null;
    String? numId(XmlElement p) =>
        _val(_child(_child(_child(p, 'pPr'), 'numPr'), 'numId'));
    final id = numId(paragraph);
    final count = list
        .take(paragraphIndex + 1)
        .where((p) => numId(p) == id)
        .length;
    return '$count. ';
  }

  void toggleBulletList() => _toggleList('bullet');
  void toggleNumberedList() => _toggleList('decimal');
  void _storeXml(String name, XmlDocument xml) {
    if (package.partNames.contains(name)) {
      package.patchXml(name, (original) {
        original.children.clear();
        original.children.addAll(xml.children.map((node) => node.copy()));
      });
    } else {
      package.addPart(name, utf8.encode(xml.toXmlString()));
    }
  }

  void _toggleList(String format) {
    if (_selectedParagraph == null) return;
    if (_listFormat(_selectedParagraph) == format) {
      // Explicit zero overrides numbering inherited from a paragraph style.
      _setNumbering('0');
      return;
    }
    final numbering = package.partNames.contains(_numberingPath)
        ? package.readXml(_numberingPath)
        : XmlDocument.parse('<w:numbering xmlns:w="$_wordNs"/>');
    final root = numbering.rootElement;
    final attributePrefix = _wordAttributePrefix(root);
    // Use our own definitions; preserve imported numbering and its overrides.
    final name = 'DocumentApp-$format';
    var definition = root.childElements
        .where(
          (e) =>
              e.name.local == 'abstractNum' && _val(_child(e, 'name')) == name,
        )
        .firstOrNull;
    int nextId(String element, String attribute) =>
        root.childElements
            .where((e) => e.name.local == element)
            .map((e) => int.tryParse(_val(e, attribute) ?? '') ?? 0)
            .fold(0, (a, b) => a > b ? a : b) +
        1;
    if (definition == null) {
      final abstractId = nextId('abstractNum', 'abstractNumId');
      definition = XmlElement(XmlName('abstractNum', root.name.prefix), [
        XmlAttribute(XmlName('abstractNumId', attributePrefix), '$abstractId'),
      ]);
      final prefix = root.name.prefix;
      XmlElement element(String local, Map<String, String> attrs) => XmlElement(
        XmlName(local, prefix),
        attrs.entries.map(
          (e) => XmlAttribute(XmlName(e.key, attributePrefix), e.value),
        ),
      );
      definition.children.add(element('name', {'val': name}));
      for (var level = 0; level < 9; level++) {
        final lvl = element('lvl', {'ilvl': '$level'});
        lvl.children.addAll([
          element('start', {'val': '1'}),
          element('numFmt', {'val': format}),
          element('lvlText', {
            'val': format == 'bullet' ? '•' : '%${level + 1}.',
          }),
          element('lvlJc', {'val': 'left'}),
        ]);
        definition.children.add(lvl);
      }
      root.children.insert(0, definition);
    }
    final abstractId = _val(definition, 'abstractNumId')!;
    var instance = root.childElements
        .where(
          (e) =>
              e.name.local == 'num' &&
              _val(_child(e, 'abstractNumId')) == abstractId,
        )
        .firstOrNull;
    if (instance == null) {
      instance = XmlElement(
        XmlName('num', root.name.prefix),
        [
          XmlAttribute(
            XmlName('numId', attributePrefix),
            '${nextId('num', 'numId')}',
          ),
        ],
        [
          XmlElement(XmlName('abstractNumId', root.name.prefix), [
            XmlAttribute(XmlName('val', attributePrefix), abstractId),
          ]),
        ],
      );
      root.children.add(instance);
    }
    _storeXml(_numberingPath, numbering);
    _registerNumbering();
    _setNumbering(_val(instance, 'numId')!);
  }

  void _setNumbering(String id) {
    package.patchXml('word/document.xml', (document) {
      final p = _paragraphAt(document, selectedParagraphIndex);
      _setProperty(p, 'pPr', 'numPr', {});
      final num = _child(_child(p, 'pPr'), 'numPr')!;
      num.children.removeWhere(
        (node) =>
            node is XmlElement &&
            (DocxDocument.isWordElement(node, 'ilvl') ||
                DocxDocument.isWordElement(node, 'numId')),
      );
      for (final entry in {'ilvl': '0', 'numId': id}.entries) {
        final child = XmlElement(XmlName(entry.key, p.name.prefix));
        num.children.add(child);
        child.attributes.add(
          XmlAttribute(
            XmlName('val', _wordAttributePrefix(child)),
            entry.value,
          ),
        );
      }
    });
  }

  void _registerNumbering() {
    const relPath = 'word/_rels/document.xml.rels';
    final rels = package.partNames.contains(relPath)
        ? package.readXml(relPath)
        : XmlDocument.parse('<Relationships xmlns="$_relsNs"/>');
    if (!rels.rootElement.childElements.any(
      (e) => e.getAttribute('Type') == _numberingType,
    )) {
      final ids = rels.rootElement.childElements
          .map((e) => e.getAttribute('Id'))
          .toSet();
      var i = 1;
      while (ids.contains('rId$i')) {
        i++;
      }
      rels.rootElement.children.add(
        XmlElement(XmlName('Relationship', rels.rootElement.name.prefix), [
          XmlAttribute(XmlName('Id'), 'rId$i'),
          XmlAttribute(XmlName('Type'), _numberingType),
          XmlAttribute(XmlName('Target'), 'numbering.xml'),
        ]),
      );
      _storeXml(relPath, rels);
    }
    const typesPath = '[Content_Types].xml';
    final types = package.partNames.contains(typesPath)
        ? package.readXml(typesPath)
        : XmlDocument.parse(
            '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"/>',
          );
    if (!types.rootElement.childElements.any(
      (e) => e.getAttribute('PartName') == '/$_numberingPath',
    )) {
      types.rootElement.children.add(
        XmlElement(XmlName('Override', types.rootElement.name.prefix), [
          XmlAttribute(XmlName('PartName'), '/$_numberingPath'),
          XmlAttribute(
            XmlName('ContentType'),
            'application/vnd.openxmlformats-officedocument.wordprocessingml.numbering+xml',
          ),
        ]),
      );
      _storeXml(typesPath, types);
    }
  }
}
