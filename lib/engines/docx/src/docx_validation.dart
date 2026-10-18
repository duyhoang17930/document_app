import 'dart:typed_data';

import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:xml/xml.dart';

import 'docx_export_xml.dart';

const _contentTypesNamespace =
    'http://schemas.openxmlformats.org/package/2006/content-types';
const _mainContentType =
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml';

/// Structural/integrity validation, not a guarantee of Word layout fidelity.
/// Call in a worker isolate for user documents.
void validateDocxBytes(Uint8List bytes) => validatedDocxPackage(bytes);

OoxmlPackage validatedDocxPackage(Uint8List bytes) {
  final package = OoxmlPackage.open(bytes, verify: true);
  final names = package.partNames.toSet();
  final types = package.readXml('[Content_Types].xml');
  if (types.rootElement.name.local != 'Types' ||
      types.rootElement.namespaceUri != _contentTypesNamespace) {
    throw const FormatException('Invalid DOCX content types.');
  }
  final mainTypes = types.rootElement.childElements.where(
    (node) =>
        node.name.local == 'Override' &&
        node.getAttribute('PartName') == '/word/document.xml',
  );
  if (mainTypes.length != 1 ||
      mainTypes.single.getAttribute('ContentType') != _mainContentType) {
    throw const FormatException('Missing DOCX main content type.');
  }
  final stories = <String, XmlDocument>{};
  for (final name in names) {
    if (name.endsWith('.rels')) {
      validateRelationships(name, package.readXml(name), names);
    } else if (name.endsWith('.xml')) {
      final xml = package.readXml(name);
      if (wordNamespaces.contains(xml.rootElement.namespaceUri)) {
        stories[name] = xml;
      }
    }
  }
  final document = stories['word/document.xml'];
  if (document == null ||
      document.rootElement.name.local != 'document' ||
      document.rootElement.childElements
              .where(
                (node) =>
                    node.name.local == 'body' &&
                    node.namespaceUri == document.rootElement.namespaceUri,
              )
              .length !=
          1) {
    throw const FormatException('Invalid DOCX document body.');
  }
  final rootRelationships = package.readXml('_rels/.rels');
  final mainRelationships = rootRelationships.rootElement.childElements.where(
    (node) => const {
      'http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument',
      'http://purl.oclc.org/ooxml/officeDocument/relationships/officeDocument',
    }.contains(node.getAttribute('Type')),
  );
  if (mainRelationships.length != 1 ||
      mainRelationships.single.getAttribute('TargetMode') == 'External' ||
      relationshipTarget(
            '_rels/.rels',
            mainRelationships.single.getAttribute('Target')!,
          ) !=
          'word/document.xml') {
    throw const FormatException('Invalid DOCX main relationship.');
  }
  for (final entry in stories.entries) {
    final slash = entry.key.lastIndexOf('/');
    if (slash < 0) continue;
    final rels =
        '${entry.key.substring(0, slash)}/_rels/'
        '${entry.key.substring(slash + 1)}.rels';
    validateStoryReferences(
      entry.value,
      names.contains(rels) ? package.readXml(rels) : null,
    );
  }
  return package;
}
