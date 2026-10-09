import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:xml/xml.dart';

class DocxDocument {
  DocxDocument(this.package);

  final OoxmlPackage package;

  String get plainText {
    final document = package.readXml('word/document.xml');
    return document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 't')
        .map((element) => element.innerText)
        .join();
  }

  void replacePlainText(String value) {
    package.patchXml('word/document.xml', (document) {
      final textNodes = document.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .toList();
      if (textNodes.isEmpty) return;
      textNodes.first.innerText = value;
      for (final node in textNodes.skip(1)) {
        node.innerText = '';
      }
    });
  }

  void appendPlainText(String value) {
    final current = plainText;
    replacePlainText(current.isEmpty ? value : '$current\n$value');
  }

  bool get isBold => _hasRunProperty('b');

  bool get isItalic => _hasRunProperty('i');

  bool get isUnderlined => _hasRunProperty('u');

  void toggleBold() => _toggleRunProperty('b', !isBold);

  void toggleItalic() => _toggleRunProperty('i', !isItalic);

  void toggleUnderline() => _toggleRunProperty('u', !isUnderlined);

  bool _hasRunProperty(String localName) {
    final document = package.readXml('word/document.xml');
    final run = document.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'r')
        .firstOrNull;
    return run?.children.whereType<XmlElement>().any(
          (element) => element.name.local == localName,
        ) ??
        false;
  }

  void _toggleRunProperty(String localName, bool enabled) {
    package.patchXml('word/document.xml', (document) {
      final run = document.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'r')
          .firstOrNull;
      if (run == null) return;
      var properties = run.children
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'rPr')
          .firstOrNull;
      if (properties == null && enabled) {
        properties = XmlElement.tag('w:rPr');
        run.children.insert(0, properties);
      }
      if (properties == null) return;
      final existing = properties.children
          .whereType<XmlElement>()
          .where((element) => element.name.local == localName)
          .toList();
      if (enabled) {
        if (existing.isEmpty) {
          properties.children.add(XmlElement.tag('w:$localName'));
        }
      } else {
        for (final element in existing) {
          properties.children.remove(element);
        }
      }
    });
  }
}
