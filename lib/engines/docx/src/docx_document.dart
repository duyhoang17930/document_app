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
}
