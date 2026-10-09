import 'dart:convert';

import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:xml/xml.dart';

class SpreadsheetCell {
  const SpreadsheetCell({required this.address, this.value, this.formula});

  final String address;
  final String? value;
  final String? formula;
}

class SpreadsheetDocument {
  SpreadsheetDocument(
    this.package, {
    String sheetPart = 'xl/worksheets/sheet1.xml',
  }) : _sheetPart = sheetPart;

  final OoxmlPackage package;
  String _sheetPart;

  String get sheetPart => _sheetPart;

  List<String> get sheetParts {
    final parts = package.partNames
        .where(
          (name) => RegExp(r'^xl/worksheets/sheet\d+\.xml$').hasMatch(name),
        )
        .toList();
    parts.sort();
    return parts;
  }

  void selectSheet(String partName) {
    if (sheetParts.contains(partName)) _sheetPart = partName;
  }

  String addSheet() {
    final existing = sheetParts;
    var number = existing.length + 1;
    var part = 'xl/worksheets/sheet$number.xml';
    while (existing.contains(part)) {
      number += 1;
      part = 'xl/worksheets/sheet$number.xml';
    }
    package.addPart(part, utf8.encode(_emptySheetXml()));
    _sheetPart = part;
    return part;
  }

  SpreadsheetCell readCell(String address) {
    final cell = _findCell(package.readXml(sheetPart), address);
    if (cell == null) return SpreadsheetCell(address: address);
    final value =
        _descendant(cell, 't')?.innerText ?? _descendant(cell, 'v')?.innerText;
    final formula = _descendant(cell, 'f')?.innerText;
    return SpreadsheetCell(address: address, value: value, formula: formula);
  }

  void setText(String address, String value) {
    package.patchXml(sheetPart, (document) {
      final cell = _findCell(document, address);
      if (cell == null) return;
      final text = _descendant(cell, 't');
      if (text != null) {
        text.innerText = value;
      }
    });
  }

  void setFormula(String address, String formula) {
    package.patchXml(sheetPart, (document) {
      final cell = _findCell(document, address);
      if (cell == null) return;
      final formulaNode = _descendant(cell, 'f');
      if (formulaNode != null) {
        formulaNode.innerText = formula.startsWith('=')
            ? formula.substring(1)
            : formula;
      } else {
        cell.children.add(
          XmlElement(XmlName('f'), const <XmlAttribute>[], <XmlNode>[
            XmlText(formula.startsWith('=') ? formula.substring(1) : formula),
          ]),
        );
      }
    });
  }

  XmlElement? _findCell(XmlDocument document, String address) {
    return document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'c')
        .where((element) => element.getAttribute('r') == address)
        .firstOrNull;
  }

  XmlElement? _descendant(XmlElement element, String localName) {
    return element.descendants
        .whereType<XmlElement>()
        .where((node) => node.name.local == localName)
        .firstOrNull;
  }

  String _emptySheetXml() {
    final rows = StringBuffer();
    for (var row = 1; row <= 20; row++) {
      rows.write('<row r="$row">');
      for (var column = 0; column < 6; column++) {
        final address = '${String.fromCharCode(65 + column)}$row';
        rows.write('<c r="$address" t="inlineStr"><is><t></t></is></c>');
      }
      rows.write('</row>');
    }
    return '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
        '<sheetData>$rows</sheetData></worksheet>';
  }
}
