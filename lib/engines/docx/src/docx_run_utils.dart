part of 'docx_document.dart';

XmlElement? _child(XmlElement? node, String name) => node?.childElements
    .where((element) => DocxDocument.isWordElement(element, name))
    .firstOrNull;
String? _val(XmlElement? node, [String name = 'val']) => node?.attributes
    .where(
      (attribute) =>
          attribute.name.local == name &&
          (attribute.namespaceUri == _wordNs ||
              attribute.namespaceUri ==
                  'http://purl.oclc.org/ooxml/wordprocessingml/main'),
    )
    .firstOrNull
    ?.value;
XmlElement _paragraphAt(XmlDocument document, int index) => document.descendants
    .whereType<XmlElement>()
    .where(DocxDocument.isWordParagraph)
    .elementAt(index);

// XML default namespaces never apply to attributes. Give Word attributes an
// explicit binding without overwriting an imported prefix used by extensions.
String _wordAttributePrefix(XmlElement owner) {
  if (owner.name.prefix != null) return owner.name.prefix!;
  var prefix = 'word';
  var suffix = 0;
  final bindings = owner.ancestors
      .followedBy([owner])
      .whereType<XmlElement>()
      .expand((e) => e.attributes)
      .where((a) => a.name.prefix == 'xmlns')
      .map((a) => a.name.local)
      .toSet();
  while (bindings.contains(prefix)) {
    prefix = 'word${++suffix}';
  }
  owner.setAttribute('xmlns:$prefix', owner.namespaceUri ?? _wordNs);
  return prefix;
}

void _setProperty(
  XmlElement owner,
  String container,
  String name,
  Map<String, String>? attributes,
) {
  var properties = _child(owner, container);
  if (properties == null) {
    if (attributes == null) return;
    properties = XmlElement(XmlName(container, owner.name.prefix));
    owner.children.insert(0, properties);
  }
  final existing = _child(properties, name);
  properties.children.removeWhere(
    (node) => node is XmlElement && DocxDocument.isWordElement(node, name),
  );
  if (attributes != null) {
    final property =
        existing?.copy() ?? XmlElement(XmlName(name, owner.name.prefix));
    final change = _child(properties, '${container}Change');
    // In WordprocessingML, the previous-properties snapshot follows the live
    // properties. New formatting must stay before that snapshot.
    if (change == null) {
      properties.children.add(property);
    } else {
      properties.children.insert(properties.children.indexOf(change), property);
    }
    final prefix = _wordAttributePrefix(property);
    for (final entry in attributes.entries) {
      property.attributes.removeWhere(
        (a) =>
            a.name.local == entry.key &&
            (a.namespaceUri == owner.namespaceUri || a.namespaceUri == _wordNs),
      );
      property.attributes.add(
        XmlAttribute(XmlName(entry.key, prefix), entry.value),
      );
    }
  }
}

List<XmlElement> _runs(XmlElement paragraph) => _textContent(paragraph)
    .map(
      (node) => node.ancestors
          .whereType<XmlElement>()
          .where((parent) => DocxDocument.isWordElement(parent, 'r'))
          .firstOrNull,
    )
    .whereType<XmlElement>()
    .toSet()
    .toList();
int _length(XmlElement run) => DocxDocument.paragraphText(run).length;

// Split at UTF-16 offsets (the same units as Flutter TextSelection), copying
// run properties and retaining non-text children such as drawings and fields.
void _splitRun(XmlElement run, int cut) {
  final left = run.copy()..children.clear();
  final right = run.copy()..children.clear();
  var offset = 0;
  for (final child in run.children) {
    if (child is XmlElement && DocxDocument.isWordElement(child, 'rPr')) {
      left.children.add(child.copy());
      right.children.add(child.copy());
      continue;
    }
    final length = child is XmlElement && DocxDocument.isWordElement(child)
        ? switch (child.name.local) {
            't' => child.innerText.length,
            'tab' || 'br' || 'cr' => 1,
            _ => 0,
          }
        : 0;
    if (child is XmlElement &&
        DocxDocument.isWordElement(child, 't') &&
        offset < cut &&
        offset + length > cut) {
      final first = child.copy()
        ..innerText = child.innerText.substring(0, cut - offset);
      final last = child.copy()
        ..innerText = child.innerText.substring(cut - offset);
      first.setAttribute('xml:space', 'preserve');
      last.setAttribute('xml:space', 'preserve');
      left.children.add(first);
      right.children.add(last);
    } else {
      (offset < cut ? left : right).children.add(child.copy());
    }
    offset += length;
  }
  final parent = run.parent!;
  final index = parent.children.indexOf(run);
  parent.children.replaceRange(index, index + 1, [left, right]);
}

List<XmlElement> _runsInRange(XmlElement paragraph, int start, int end) {
  for (final boundary in [end, start]) {
    var offset = 0;
    for (final run in _runs(paragraph)) {
      final length = _length(run);
      if (offset < boundary && boundary < offset + length) {
        _splitRun(run, boundary - offset);
        break;
      }
      offset += length;
    }
  }
  var offset = 0;
  final selected = <XmlElement>[];
  for (final run in _runs(paragraph)) {
    final length = _length(run);
    if (offset < end && offset + length > start) selected.add(run);
    offset += length;
  }
  return selected;
}

/// Insert a floating preview at its character anchor, retaining run properties,
/// fields, hyperlinks and text. Offsets use the editor's UTF-16 units.
void insertWordRunAtOffset(
  XmlElement paragraph,
  XmlElement inserted,
  int offset,
) {
  _runsInRange(paragraph, offset, offset);
  var position = 0;
  for (final run in _runs(paragraph)) {
    if (position >= offset) {
      run.parent!.children.insert(run.parent!.children.indexOf(run), inserted);
      return;
    }
    position += _length(run);
  }
  paragraph.children.add(inserted);
}
