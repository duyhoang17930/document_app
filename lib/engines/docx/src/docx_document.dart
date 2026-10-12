import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:xml/xml.dart';

class DocxDocument {
  DocxDocument(this.package);

  final OoxmlPackage package;

  XmlDocument get xml => package.readXml('word/document.xml');

  String get documentXml => xml.toXmlString();

  void restoreXml(String value) {
    final restored = XmlDocument.parse(value);
    package.patchXml('word/document.xml', (document) {
      document.children.clear();
      document.children.addAll(restored.children.map((node) => node.copy()));
    });
  }

  List<XmlElement> get paragraphs => xml.descendants
      .whereType<XmlElement>()
      .where((element) => element.name.local == 'p')
      .toList();

  static String paragraphText(XmlElement paragraph) => paragraph.descendants
      .whereType<XmlElement>()
      .map(
        (element) => switch (element.name.local) {
          't' => element.innerText,
          'tab' => '\t',
          'br' || 'cr' => '\n',
          _ => '',
        },
      )
      .join();

  String get plainText => paragraphs.map(paragraphText).join('\n');

  // Whole-document replacement is only safe for a single plain paragraph.
  void replacePlainText(String value) {
    if (paragraphs.length != 1 ||
        xml.descendants.whereType<XmlElement>().any(
          (node) => node.name.local == 'tbl',
        )) {
      throw StateError('Use paragraph editing for structured documents.');
    }
    replaceParagraphText(0, value);
  }

  void replaceParagraphText(int index, String value) {
    package.patchXml('word/document.xml', (document) {
      final paragraph = document.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'p')
          .elementAt(index);
      final nodes = paragraph.descendants
          .whereType<XmlElement>()
          .where(
            (element) =>
                const ['t', 'tab', 'br', 'cr'].contains(element.name.local),
          )
          .toList();
      final before = paragraphText(paragraph);
      if (before == value) return;
      if (nodes.isEmpty) {
        final prefix = paragraph.name.prefix;
        final run = XmlElement(XmlName('r', prefix));
        final text = XmlElement(XmlName('t', prefix), [], [XmlText(value)]);
        run.children.add(text);
        paragraph.children.add(run);
        _writeText(text, value);
        return;
      }
      var start = 0;
      while (start < before.length &&
          start < value.length &&
          before[start] == value[start]) {
        start++;
      }
      var end = before.length;
      var newEnd = value.length;
      while (end > start &&
          newEnd > start &&
          before[end - 1] == value[newEnd - 1]) {
        end--;
        newEnd--;
      }
      final inserted = value.substring(start, newEnd);
      var offset = 0;
      var insertedOnce = false;
      for (final node in nodes) {
        final original = switch (node.name.local) {
          't' => node.innerText,
          'tab' => '\t',
          _ => '\n',
        };
        final nodeEnd = offset + original.length;
        if (nodeEnd >= start && offset <= end) {
          final left = (start - offset).clamp(0, original.length);
          final right = (end - offset).clamp(0, original.length);
          final replacement =
              original.substring(0, left) +
              (insertedOnce ? '' : inserted) +
              original.substring(right);
          insertedOnce = true;
          if (replacement != original) _writeText(node, replacement);
        }
        offset = nodeEnd;
      }
    });
  }

  // Word stores line breaks and tabs as elements rather than literal text.
  static void _writeText(XmlElement node, String value) {
    final parent = node.parent!;
    final index = parent.children.indexOf(node);
    final parts = value.split(RegExp(r'([\n\t])'));
    final separators = RegExp(r'[\n\t]').allMatches(value).toList();
    final replacements = <XmlNode>[];
    for (var i = 0; i < parts.length; i++) {
      replacements.add(
        XmlElement(
          XmlName('t', node.name.prefix),
          [XmlAttribute(XmlName('space', 'xml'), 'preserve')],
          [XmlText(parts[i])],
        ),
      );
      if (i < separators.length) {
        replacements.add(
          XmlElement(
            XmlName(
              separators[i].group(0) == '\t' ? 'tab' : 'br',
              node.name.prefix,
            ),
          ),
        );
      }
    }
    parent.children.replaceRange(index, index + 1, replacements);
  }

  void appendPlainText(String value) {
    package.patchXml('word/document.xml', (document) {
      final body = document.descendants.whereType<XmlElement>().firstWhere(
        (element) => element.name.local == 'body',
      );
      final prefix = body.name.prefix;
      final paragraph = XmlElement(XmlName('p', prefix), [], [
        XmlElement(XmlName('r', prefix), [], [
          XmlElement(
            XmlName('t', prefix),
            [XmlAttribute(XmlName('space', 'xml'), 'preserve')],
            [XmlText(value)],
          ),
        ]),
      ]);
      final section = body.children.indexWhere(
        (node) => node is XmlElement && node.name.local == 'sectPr',
      );
      body.children.insert(
        section < 0 ? body.children.length : section,
        paragraph,
      );
    });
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
    return run?.descendants.whereType<XmlElement>().any(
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
