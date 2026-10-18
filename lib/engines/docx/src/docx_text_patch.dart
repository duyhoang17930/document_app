part of 'docx_document.dart';

Iterable<XmlElement> _textContent(XmlElement container) sync* {
  for (final node in container.childElements) {
    if (!DocxDocument.isWordElement(node)) continue;
    if (const ['t', 'tab', 'br', 'cr'].contains(node.name.local)) {
      yield node;
    } else if (const [
      'r',
      'hyperlink',
      'ins',
      'sdt',
      'sdtContent',
      'customXml',
      'smartTag',
    ].contains(node.name.local)) {
      yield* _textContent(node);
    }
  }
}

// Keep untouched break/tab nodes themselves, including type, clear, and
// extension attributes. A displayed newline may represent a page/column break.
void _replaceTextNode(XmlElement node, int start, int end, String inserted) {
  final parent = node.parent!;
  final index = parent.children.indexOf(node);
  final replacements = <XmlNode>[];
  if (node.name.local == 't') {
    final text = node.innerText;
    replacements.addAll(
      _textNodes(
        node,
        text.substring(0, start) + inserted + text.substring(end),
      ),
    );
  } else {
    if (start == 1) replacements.add(node.copy());
    replacements.addAll(_textNodes(node, inserted));
    if (end == 0) replacements.add(node.copy());
  }
  parent.children.replaceRange(index, index + 1, replacements);
}

Iterable<XmlElement> _textNodes(XmlElement template, String value) sync* {
  final parts = value.split(RegExp(r'[\n\t]'));
  final separators = RegExp(r'[\n\t]').allMatches(value).toList();
  var reusedTemplate = false;
  for (var i = 0; i < parts.length; i++) {
    if (parts[i].isNotEmpty || (value.isEmpty && template.name.local == 't')) {
      final text = template.name.local == 't' && !reusedTemplate
          ? template.copy()
          : _newWordElement(template, 't');
      reusedTemplate = true;
      text.innerText = parts[i];
      text.setAttribute('xml:space', 'preserve');
      yield text;
    }
    if (i < separators.length) {
      yield _newWordElement(
        template,
        separators[i].group(0) == '\t' ? 'tab' : 'br',
      );
    }
  }
}

XmlElement _newWordElement(XmlElement template, String name) =>
    XmlElement(XmlName(name, template.name.prefix), [
      XmlAttribute(
        template.name.prefix == null
            ? XmlName('xmlns')
            : XmlName(template.name.prefix!, 'xmlns'),
        template.namespaceUri!,
      ),
    ]);
