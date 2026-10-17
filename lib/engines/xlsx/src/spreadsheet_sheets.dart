part of 'spreadsheet_document.dart';

extension _SpreadsheetSheets on SpreadsheetDocument {
  String addSheet({String? name}) {
    final existing = sheetParts;
    var number = existing.length + 1;
    var part = 'xl/worksheets/sheet$number.xml';
    while (existing.contains(part)) {
      number += 1;
      part = 'xl/worksheets/sheet$number.xml';
    }
    _package.addPart(part, utf8.encode(_emptySheetXml()));
    _registerWorksheet(part, name ?? 'Sheet $number');
    _sheetPart = part;
    return part;
  }

  void renameSheet(String part, String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty || !sheetParts.contains(part)) return;
    final oldName = sheets.firstWhere((sheet) => sheet.part == part).name;
    if (trimmed.length > 31 ||
        RegExp(r'[\\/\?\*\[\]:]').hasMatch(trimmed) ||
        sheets.any(
          (sheet) =>
              sheet.part != part &&
              sheet.name.toLowerCase() == trimmed.toLowerCase(),
        )) {
      throw const FormatException(
        'Use a unique sheet name of at most 31 characters without / \\ ? * [ ] :',
      );
    }
    for (final sheet in sheets) {
      _package.patchXml(sheet.part, (document) {
        for (final formula
            in document.descendants.whereType<XmlElement>().where(
              (e) => e.name.local == 'f',
            )) {
          formula.innerText = _formulaEngine.renameSheetReferences(
            formula.innerText,
            oldName,
            trimmed,
          );
        }
      });
    }
    _patchWorkbook((workbook, relationships) {
      final relationshipId = _relationshipIdForPart(part, _readRelationships());
      final sheet = workbook.descendants.whereType<XmlElement>().firstWhere(
        (element) =>
            element.name.local == 'sheet' &&
            _attribute(element, 'id') == relationshipId,
        orElse: () => XmlElement(XmlName('_missing')),
      );
      if (sheet.name.local == 'sheet') _setAttribute(sheet, 'name', trimmed);
    });
    recalculate();
  }

  void deleteSheet(String part) {
    if (sheetParts.length <= 1 || !sheetParts.contains(part)) return;
    final relationshipId = _relationshipIdForPart(part, _readRelationships());
    _package.removePart(part);
    _patchWorkbook((workbook, relationships) {
      final sheets = _child(workbook.rootElement, 'sheets');
      sheets?.children.removeWhere(
        (node) =>
            node is XmlElement &&
            node.name.local == 'sheet' &&
            _attribute(node, 'id') == relationshipId,
      );
      relationships?.rootElement.children.removeWhere(
        (node) =>
            node is XmlElement && _attribute(node, 'Id') == relationshipId,
      );
    });
    const contentTypesPart = '[Content_Types].xml';
    if (_package.partNames.contains(contentTypesPart)) {
      _package.patchXml(contentTypesPart, (document) {
        document.rootElement.children.removeWhere(
          (node) =>
              node is XmlElement && _attribute(node, 'PartName') == '/$part',
        );
      });
    }
    if (_sheetPart == part) _sheetPart = sheetParts.first;
  }

  void moveSheet(String part, int offset) {
    final current = sheetParts.indexOf(part);
    final target = current + offset;
    if (current < 0 || target < 0 || target >= sheetParts.length) return;
    _patchWorkbook((workbook, _) {
      final sheets = _child(workbook.rootElement, 'sheets');
      if (sheets == null) return;
      final nodes = sheets.children
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'sheet')
          .toList();
      if (current >= nodes.length || target >= nodes.length) return;
      final moving = nodes[current];
      sheets.children.remove(moving);
      final remaining = sheets.children
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'sheet')
          .toList();
      sheets.children.insert(
        target >= remaining.length ? remaining.length : target,
        moving,
      );
    });
  }

  List<SpreadsheetSheet> _readSheets() {
    const workbookPart = 'xl/workbook.xml';
    if (!_package.partNames.contains(workbookPart)) {
      final parts =
          _package.partNames
              .where(
                (name) =>
                    RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(name),
              )
              .toList()
            ..sort();
      return [
        for (final part in parts)
          SpreadsheetSheet(part: part, name: _fallbackName(part)),
      ];
    }
    final workbook = _readXml(workbookPart);
    final relationships = _readRelationships();
    final sheets = _child(workbook.rootElement, 'sheets');
    if (sheets == null) return const [];
    return [
      for (final sheet in sheets.children.whereType<XmlElement>().where(
        (element) => element.name.local == 'sheet',
      ))
        if (_partForRelationship(_attribute(sheet, 'id'), relationships)
            case final part?)
          SpreadsheetSheet(
            part: part,
            name: _attribute(sheet, 'name') ?? _fallbackName(part),
          ),
    ];
  }

  Map<String, String> _readRelationships() {
    const relPart = 'xl/_rels/workbook.xml.rels';
    if (!_package.partNames.contains(relPart)) return const {};
    final document = _readXml(relPart);
    return {
      for (final relation
          in document.rootElement.children.whereType<XmlElement>())
        if (relation.name.local == 'Relationship')
          if (_attribute(relation, 'Id') != null &&
              _attribute(relation, 'Target') != null)
            _attribute(relation, 'Id')!: _relationshipTarget(
              _attribute(relation, 'Target')!,
            ),
    };
  }

  void _registerWorksheet(String part, String name) {
    const workbookPart = 'xl/workbook.xml';
    const relPart = 'xl/_rels/workbook.xml.rels';
    if (!_package.partNames.contains(workbookPart) ||
        !_package.partNames.contains(relPart)) {
      return;
    }
    final relationships = _readRelationships();
    var id = 1;
    while (relationships.containsKey('rId$id')) {
      id += 1;
    }
    final relationshipId = 'rId$id';
    _package.patchXml(relPart, (document) {
      document.rootElement.children.add(
        XmlElement(XmlName('Relationship'), [
          XmlAttribute(XmlName('Id'), relationshipId),
          XmlAttribute(
            XmlName('Type'),
            'http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet',
          ),
          XmlAttribute(XmlName('Target'), part.replaceFirst('xl/', '')),
        ]),
      );
    });
    _package.patchXml(workbookPart, (document) {
      final sheets =
          _child(document.rootElement, 'sheets') ??
          _append(document.rootElement, 'sheets');
      sheets.children.add(
        XmlElement(XmlName('sheet'), [
          XmlAttribute(XmlName('name'), name),
          XmlAttribute(XmlName('sheetId'), '${sheetParts.length + 1}'),
          XmlAttribute(XmlName('r:id'), relationshipId),
        ]),
      );
    });
    const contentTypesPart = '[Content_Types].xml';
    if (_package.partNames.contains(contentTypesPart)) {
      _package.patchXml(contentTypesPart, (document) {
        final exists = document.rootElement.children
            .whereType<XmlElement>()
            .any(
              (element) =>
                  element.name.local == 'Override' &&
                  _attribute(element, 'PartName') == '/$part',
            );
        if (!exists) {
          document.rootElement.children.add(
            XmlElement(XmlName('Override'), [
              XmlAttribute(XmlName('PartName'), '/$part'),
              XmlAttribute(
                XmlName('ContentType'),
                'application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml',
              ),
            ]),
          );
        }
      });
    }
  }

  void _patchWorkbook(
    void Function(XmlDocument workbook, XmlDocument? relationships) patch,
  ) {
    const workbookPart = 'xl/workbook.xml';
    final workbook = _package.partNames.contains(workbookPart)
        ? _package.readXml(workbookPart)
        : XmlDocument(<XmlNode>[XmlElement(XmlName('workbook'))]);
    final relationships =
        _package.partNames.contains('xl/_rels/workbook.xml.rels')
        ? _package.readXml('xl/_rels/workbook.xml.rels')
        : null;
    patch(workbook, relationships);
    if (_package.partNames.contains(workbookPart)) {
      _package.replacePart(
        workbookPart,
        utf8.encode(workbook.toXmlString(pretty: false)),
      );
    }
    if (relationships != null) {
      _package.replacePart(
        'xl/_rels/workbook.xml.rels',
        utf8.encode(relationships.toXmlString(pretty: false)),
      );
    }
  }

  String? _relationshipIdForPart(
    String part,
    Map<String, String> relationships,
  ) => relationships.entries
      .where((entry) => entry.value == part)
      .map((entry) => entry.key)
      .firstOrNull;
  String? _partForRelationship(String? id, Map<String, String> relationships) =>
      id == null ? null : relationships[id];
}
