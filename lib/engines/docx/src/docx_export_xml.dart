import 'dart:convert';

import 'package:xml/xml.dart';
import 'docx_preservation_failure.dart';

part 'docx_export_policy.dart';
part 'docx_export_compatibility.dart';

// Default namespaces apply to elements, never to unprefixed attributes.
String? _attributeNamespace(XmlAttribute attribute) =>
    attribute.name.prefix == null
    ? null
    : attribute.name.prefix == 'xml'
    ? 'http://www.w3.org/XML/1998/namespace'
    : attribute.namespaceUri;

/// Namespace-aware identity for matching retained opaque run contents.
String docxElementSignature(XmlElement element) => _signature(element);

String _signature(XmlElement node) {
  final implicitTrue =
      wordNamespaces.contains(node.namespaceUri) &&
      node.name.local == 'docPartUnique';
  // These schema-defined property containers have element-only content.
  // SuperDoc's XML parser drops formatting indentation between their children.
  // Never apply this to text/field nodes, unknown XML, or xml:space=preserve.
  final ignoreIndentation =
      wordNamespaces.contains(node.namespaceUri) &&
      const {'sdtPr', 'docPartObj', 'docPartList'}.contains(node.name.local) &&
      node.childElements.isNotEmpty &&
      [node, ...node.ancestors.whereType<XmlElement>()]
              .map(
                (e) =>
                    e.getAttribute(
                      'space',
                      namespace: 'http://www.w3.org/XML/1998/namespace',
                    ) ??
                    e.getAttribute('xml:space'),
              )
              .whereType<String>()
              .firstOrNull !=
          'preserve';
  final attrs =
      node.attributes
          .where(
            (a) =>
                a.name.prefix != 'xmlns' &&
                a.name.qualified != 'xmlns' &&
                !(implicitTrue &&
                    wordNamespaces.contains(_attributeNamespace(a)) &&
                    a.name.local == 'val' &&
                    const {'1', 'true', 'on'}.contains(a.value)),
          )
          .map(
            (a) =>
                '${_attributeNamespace(a)}|${a.name.local}=${jsonEncode(a.value)}',
          )
          .toList()
        ..sort();
  final children = node.children
      .where(
        (child) =>
            !(ignoreIndentation &&
                child is XmlText &&
                RegExp(r'^[ \t\r\n]*$').hasMatch(child.value)),
      )
      .toList();
  // The v1 exporter rebuilds id/alias/tag before the control type. These
  // independent singleton properties form a choice, not an ordered story.
  // Unknown/repeated properties and mixed content retain strict ordering.
  final simpleProperties = <String>{};
  final unorderedProperties =
      ignoreIndentation &&
      node.name.local == 'sdtPr' &&
      children.every(
        (child) =>
            child is XmlElement &&
            child.namespaceUri == node.namespaceUri &&
            const {
              'id',
              'alias',
              'tag',
              'richText',
              'text',
              'docPartObj',
              'docPartList',
            }.contains(child.name.local) &&
            simpleProperties.add(child.name.local),
      ) &&
      simpleProperties.intersection({
            'richText',
            'text',
            'docPartObj',
            'docPartList',
          }).length <=
          1;
  final childSignatures = children
      .map(
        (child) => child is XmlElement
            ? _signature(child)
            : child is XmlText
            ? child.value
            : child is XmlCDATA
            ? child.value
            : child.toXmlString(),
      )
      .toList();
  if (unorderedProperties) childSignatures.sort((a, b) => a.compareTo(b));
  return jsonEncode([
    node.namespaceUri,
    node.name.local,
    attrs,
    childSignatures,
  ]);
}

Map<String, int> _protected(
  XmlDocument document, {
  required bool normalizeFalseRtl,
}) {
  final result = <String, int>{};
  void record(String value) =>
      result.update(value, (n) => n + 1, ifAbsent: () => 1);
  void visit(XmlElement node) {
    // The v1 importer represents this specific simple field as a TOC node;
    // its exporter emits an equivalent complex field. Compare the complete
    // instruction, markers and result subtree, without changing either XML.
    // Flags/extension attributes require separate support and remain opaque.
    final instruction = node.getAttribute(
      'instr',
      namespace: node.namespaceUri,
    );
    if (wordNamespaces.contains(node.namespaceUri) &&
        node.name.local == 'fldSimple' &&
        node.parent is XmlElement &&
        wordNamespaces.contains((node.parent as XmlElement).namespaceUri) &&
        (node.parent as XmlElement).name.local == 'p' &&
        instruction != null &&
        RegExp(
          r'^[ \t\r\n]*TOC(?:[ \t\r\n]|$)',
          caseSensitive: false,
        ).hasMatch(instruction) &&
        node.attributes.every(
          (a) =>
              a.name.prefix == 'xmlns' ||
              a.name.qualified == 'xmlns' ||
              (a.namespaceUri == node.namespaceUri && a.name.local == 'instr'),
        )) {
      void marker(String type) => record(
        _signature(
          XmlDocument.parse(
            '<w:fldChar xmlns:w="${node.namespaceUri}" w:fldCharType="$type"/>',
          ).rootElement,
        ),
      );
      marker('begin');
      final text = XmlDocument.parse(
        '<w:instrText xmlns:w="${node.namespaceUri}" xml:space="preserve"/>',
      ).rootElement;
      text.children.add(XmlText(instruction));
      record(_signature(text));
      marker('separate');
      for (final child in node.childElements) {
        visit(child);
      }
      marker('end');
      return;
    }
    final reviewAttributes =
        editableReviewRecords[node.namespaceUri]?[node.name.local];
    // Omission is equivalent only if neither package has an RTL inheritance
    // source (including styles). Otherwise explicit false must be retained.
    if (normalizeFalseRtl &&
        wordNamespaces.contains(node.namespaceUri) &&
        node.name.local == 'rtl' &&
        const {
          '0',
          'false',
          'off',
        }.contains(node.getAttribute('val', namespace: node.namespaceUri)) &&
        node.childElements.isEmpty &&
        node.attributes.every(
          (a) =>
              a.name.prefix == 'xmlns' ||
              a.name.qualified == 'xmlns' ||
              (a.namespaceUri == node.namespaceUri && a.name.local == 'val'),
        )) {
      return;
    }
    // These structures have semantics outside the plain-text projection.
    if ((!_knownNamespaces.contains(node.namespaceUri) &&
            reviewAttributes == null) ||
        (wordNamespaces.contains(node.namespaceUri) &&
            !_editableWord.contains(node.name.local))) {
      record(_signature(node));
      return;
    }
    for (final attribute in node.attributes) {
      if (_recordIgnorableNamespaces(node, attribute, record)) continue;
      // Paragraph identity is supported by the ink anchor layer, and SuperDoc
      // manages w14:textId on paragraphs/rows and strips w14:paraId/textId
      // from tables/cells during export. Row w14:paraId remains guarded and is
      // restored only when paragraph identities prove a surviving row.
      final editableIdentity =
          wordNamespaces.contains(node.namespaceUri) &&
          attribute.namespaceUri ==
              'http://schemas.microsoft.com/office/word/2010/wordml' &&
          ((node.name.local == 'p' &&
                  const {'paraId', 'textId'}.contains(attribute.name.local)) ||
              (node.name.local == 'tr' && attribute.name.local == 'textId') ||
              (const {'tbl', 'tc'}.contains(node.name.local) &&
                  const {'paraId', 'textId'}.contains(attribute.name.local)));
      if (_attributeNamespace(attribute) != null &&
          attribute.name.prefix != 'xmlns' &&
          !editableIdentity &&
          !(reviewAttributes != null &&
              attribute.namespaceUri == node.namespaceUri &&
              reviewAttributes.contains(attribute.name.local)) &&
          !_knownNamespaces.contains(_attributeNamespace(attribute))) {
        record(
          'attribute:${attribute.namespaceUri}|${attribute.name.local}=${attribute.value}',
        );
      }
    }
    for (final child in node.childElements) {
      visit(child);
    }
  }

  visit(document.rootElement);
  return result;
}

void guardProtectedXml(
  XmlDocument source,
  XmlDocument exported, {
  bool normalizeFalseRtl = false,
  String? part,
}) {
  final before = _protected(source, normalizeFalseRtl: normalizeFalseRtl);
  final after = _protected(exported, normalizeFalseRtl: normalizeFalseRtl);
  final missing = before.entries.where((e) => (after[e.key] ?? 0) < e.value);
  if (missing.isNotEmpty) {
    // Report element names only: XML text and attribute values can contain
    // private document content and must never appear in diagnostics.
    final first = missing.first;
    final signature = first.key.startsWith('attribute:')
        ? null
        : jsonDecode(first.key) as List;
    throw PreservationFailure(
      code: 'protected-structure-changed',
      operation: 'protected-xml',
      part: part,
      element: signature == null
          ? 'extension-attribute'
          : wordNamespaces.contains(signature[0])
          ? 'w:${signature[1]}'
          : 'extension-element',
      expected: first.value,
      actual: after[first.key] ?? 0,
      originalStack: StackTrace.current,
    );
  }
}

String relationshipTarget(String part, String target) {
  final slash = part.lastIndexOf('/_rels/');
  final base = slash < 0 ? '' : '${part.substring(0, slash)}/';
  return Uri.parse(base).resolve(target).path.replaceFirst(RegExp(r'^/'), '');
}

XmlElement _recordCopy(XmlElement entry) {
  final copy = entry.copy();
  // Entries can use prefixes declared on the old manifest's root, including
  // prefixes on extension attributes. Keep their bindings when moving them.
  for (final ancestor in entry.ancestors.whereType<XmlElement>()) {
    for (final attribute in ancestor.attributes) {
      if ((attribute.name.prefix == 'xmlns' ||
              attribute.name.qualified == 'xmlns') &&
          copy.getAttribute(attribute.name.qualified) == null) {
        copy.attributes.add(attribute.copy());
      }
    }
  }
  return copy;
}

void mergePackageRecords(
  String name,
  XmlDocument source,
  XmlDocument updated,
  Set<String> opaque,
) {
  final types = name == '[Content_Types].xml';
  for (final entry in source.rootElement.childElements) {
    final key = types
        ? entry.getAttribute('PartName') ?? entry.getAttribute('Extension')
        : entry.getAttribute('Id');
    final target = entry.getAttribute('Target');
    final retain =
        types ||
        (target != null && opaque.contains(relationshipTarget(name, target))) ||
        !(entry.getAttribute('Type') ?? '').startsWith(
              'http://schemas.openxmlformats.org/officeDocument/2006/relationships/',
            ) &&
            !(entry.getAttribute('Type') ?? '').startsWith(
              'http://purl.oclc.org/ooxml/officeDocument/relationships/',
            );
    if (!retain || key == null) continue;
    final existing = updated.rootElement.childElements
        .where(
          (e) =>
              e.name.local == entry.name.local &&
              (types
                      ? e.getAttribute('PartName') ??
                            e.getAttribute('Extension')
                      : e.getAttribute('Id')) ==
                  key,
        )
        .firstOrNull;
    if (existing == null) {
      updated.rootElement.children.add(_recordCopy(entry));
    } else {
      final attributes = types
          ? ['ContentType']
          : ['Type', 'Target', 'TargetMode'];
      if (attributes.any(
        (attr) => existing.getAttribute(attr) != entry.getAttribute(attr),
      )) {
        throw PreservationFailure(
          code: 'record-conflict',
          operation: 'merge-records',
          part: name,
          originalStack: StackTrace.current,
        );
      }
      final parent = existing.parent!;
      final index = parent.children.indexOf(existing);
      parent.children[index] = _recordCopy(entry);
    }
  }
}

void validateRelationships(
  String name,
  XmlDocument document,
  Set<String> parts,
) {
  if (document.rootElement.name.local != 'Relationships' ||
      document.rootElement.namespaceUri !=
          'http://schemas.openxmlformats.org/package/2006/relationships') {
    throw PreservationFailure(
      code: 'relationship-envelope',
      operation: 'relationships',
      part: name,
    );
  }
  final ids = <String>{};
  for (final rel in document.rootElement.childElements) {
    final id = rel.getAttribute('Id');
    final target = rel.getAttribute('Target');
    if (id == null || !ids.add(id) || target == null) {
      throw PreservationFailure(
        code: 'relationship-record',
        operation: 'relationships',
        part: name,
      );
    }
    if (rel.getAttribute('TargetMode') == 'External') continue;
    if (!parts.contains(relationshipTarget(name, target))) {
      throw PreservationFailure(
        code: 'relationship-target-missing',
        operation: 'relationships',
        part: name,
      );
    }
  }
}

void validateStoryReferences(
  XmlDocument story,
  XmlDocument? relationships, {
  String? part,
}) {
  final ids =
      relationships?.rootElement.childElements
          .map((e) => e.getAttribute('Id'))
          .toSet() ??
      <String?>{};
  for (final element in story.descendants.whereType<XmlElement>()) {
    for (final attribute in element.attributes) {
      if (const {
            'http://schemas.openxmlformats.org/officeDocument/2006/relationships',
            'http://purl.oclc.org/ooxml/officeDocument/relationships',
          }.contains(attribute.namespaceUri) &&
          const {'id', 'embed', 'link'}.contains(attribute.name.local) &&
          !ids.contains(attribute.value)) {
        throw PreservationFailure(
          code: 'story-reference-missing',
          operation: 'story-references',
          part: part,
        );
      }
    }
  }
}
