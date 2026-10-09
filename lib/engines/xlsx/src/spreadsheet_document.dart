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
    this.sheetPart = 'xl/worksheets/sheet1.xml',
  });

  final OoxmlPackage package;
  final String sheetPart;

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
}
