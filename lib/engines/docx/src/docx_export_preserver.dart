import 'dart:typed_data';
import 'package:xml/xml.dart';

import 'package:document_app/engines/ooxml/engine_ooxml.dart';

import 'docx_export_xml.dart';
import 'docx_export_restore.dart';
import 'docx_export_row_identity.dart';
import 'docx_export_cell_margins.dart';
import 'docx_export_run_properties.dart';

/// Runs off the UI isolate. Patch the source package; never rebuild opaque
/// parts from an editor projection. Refuse exports that lose protected XML.
Uint8List preserveDocxExport((Uint8List, Uint8List) input) {
  final (sourceBytes, exportedBytes) = input;
  final source = OoxmlPackage.open(sourceBytes);
  final exported = OoxmlPackage.open(exportedBytes);
  for (final package in [source, exported]) {
    final root = package.readXml('word/document.xml').rootElement;
    if (root.name.local != 'document' ||
        !wordNamespaces.contains(root.namespaceUri)) {
      throw StateError('Invalid Word document XML.');
    }
    final typesRoot = package.readXml('[Content_Types].xml').rootElement;
    if (typesRoot.name.local != 'Types' ||
        typesRoot.namespaceUri !=
            'http://schemas.openxmlformats.org/package/2006/content-types') {
      throw StateError('Invalid DOCX content types.');
    }
  }
  final editable = <String>{'word/document.xml'};
  const roles = {
    'styles',
    'numbering',
    'settings',
    'header',
    'footer',
    'footnotes',
    'endnotes',
    'comments',
    'commentsExtended',
    'commentsIds',
  };
  for (final package in [source, exported]) {
    const rels = 'word/_rels/document.xml.rels';
    if (!package.partNames.contains(rels)) continue;
    for (final rel in package.readXml(rels).rootElement.childElements) {
      final type = rel.getAttribute('Type') ?? '';
      final target = rel.getAttribute('Target');
      if (target != null &&
          (type.startsWith(
                'http://schemas.openxmlformats.org/officeDocument/2006/relationships/',
              ) ||
              type.startsWith(
                'http://purl.oclc.org/ooxml/officeDocument/relationships/',
              )) &&
          rel.getAttribute('TargetMode') != 'External' &&
          roles.contains(Uri.parse(type).pathSegments.lastOrNull)) {
        editable.add(
          Uri.parse(
            'word/',
          ).resolve(target).path.replaceFirst(RegExp(r'^/'), ''),
        );
      }
    }
  }
  final normalizeFalseRtl = [source, exported].every(
    (package) => editable
        .where(package.partNames.contains)
        .every(
          (name) => package
              .readXml(name)
              .descendants
              .whereType<XmlElement>()
              .every(
                (e) =>
                    !wordNamespaces.contains(e.namespaceUri) ||
                    e.name.local != 'rtl' ||
                    const {'0', 'false', 'off'}.contains(
                      e.getAttribute('val', namespace: e.namespaceUri),
                    ),
              ),
        ),
  );
  final opaque = source.partNames
      .where(
        (name) =>
            name != '[Content_Types].xml' &&
            !name.endsWith('.rels') &&
            !editable.contains(name),
      )
      .toSet();
  for (final name in exported.partNames.toList()) {
    if (opaque.contains(name)) {
      // Opaque source bytes win, including embedded objects and custom XML.
      exported.setPart(name, source.partBytes(name));
    } else if (editable.contains(name) && source.partNames.contains(name)) {
      final original = source.readXml(name);
      exported.patchXml(name, (updated) {
        restoreTableRowIdentities(original, updated);
        restoreTableGridHistory(original, updated);
        restoreFieldWhitespace(original, updated);
        restoreCellMargins(original, updated);
        restoreWebHiddenProperties(original, updated);
        restoreNumberingMetadata(original, updated);
        guardProtectedXml(
          original,
          updated,
          normalizeFalseRtl: normalizeFalseRtl,
        );
      });
    }
  }
  for (final name in source.partNames.toList()) {
    if (name == '[Content_Types].xml' || name.endsWith('.rels')) continue;
    if (!exported.partNames.contains(name)) {
      if (editable.contains(name)) {
        throw StateError(
          'The Word export removed an existing document part: $name',
        );
      }
      exported.addPart(name, source.partBytes(name));
    }
  }
  for (final name
      in source.partNames
          .where(
            (name) => name == '[Content_Types].xml' || name.endsWith('.rels'),
          )
          .toList()) {
    if (!exported.partNames.contains(name)) {
      exported.addPart(name, source.partBytes(name));
      continue;
    }
    if (name != '[Content_Types].xml') {
      final slash = name.lastIndexOf('/_rels/');
      final owner = slash < 0
          ? ''
          : '${name.substring(0, slash)}/${name.substring(slash + 7, name.length - 5)}';
      if (opaque.contains(owner)) {
        exported.setPart(name, source.partBytes(name));
        continue;
      }
    }
    final original = source.readXml(name);
    exported.patchXml(
      name,
      (updated) => mergePackageRecords(name, original, updated, opaque),
    );
  }
  // Validate every retained internal relationship, including opaque stories.
  for (final name in exported.partNames.where(
    (name) => name.endsWith('.rels'),
  )) {
    validateRelationships(
      name,
      exported.readXml(name),
      exported.partNames.toSet(),
    );
  }
  for (final name in editable.where(exported.partNames.contains)) {
    final slash = name.lastIndexOf('/');
    final rels =
        '${name.substring(0, slash)}/_rels/${name.substring(slash + 1)}.rels';
    validateStoryReferences(
      exported.readXml(name),
      exported.partNames.contains(rels) ? exported.readXml(rels) : null,
    );
  }
  return exported.encode();
}
