import 'dart:typed_data';
import 'dart:convert';
import 'package:xml/xml.dart';

import 'package:document_app/engines/ooxml/engine_ooxml.dart';

import 'docx_export_xml.dart';
import 'docx_export_restore.dart';
import 'docx_export_row_identity.dart';
import 'docx_export_cell_margins.dart';
import 'docx_export_run_properties.dart';
import 'docx_preservation_failure.dart';

/// Runs off the UI isolate. Patch the source package; never rebuild opaque
/// parts from an editor projection. Refuse exports that lose protected XML.
Uint8List preserveDocxExport((Uint8List, Uint8List) input) {
  final (sourceBytes, exportedBytes) = input;
  return preserveDocxExportPackage(
    OoxmlPackage.open(sourceBytes),
    OoxmlPackage.open(exportedBytes),
  ).encode();
}

/// In-place working package; callers may add drawing/settings/stamps before
/// the single final ZIP encode. The same protection guards apply.
OoxmlPackage preserveDocxExportPackage(
  OoxmlPackage source,
  OoxmlPackage exported,
) {
  final context = PreservationContext();
  return context.run(() => _preservePackage(source, exported, context));
}

OoxmlPackage _preservePackage(
  OoxmlPackage source,
  OoxmlPackage exported,
  PreservationContext context,
) {
  for (final package in [source, exported]) {
    context.operation = 'document-envelope';
    context.part = 'word/document.xml';
    final root = package.readXml('word/document.xml').rootElement;
    if (root.name.local != 'document' ||
        !wordNamespaces.contains(root.namespaceUri)) {
      throw PreservationFailure(
        code: 'document-envelope',
        operation: context.operation,
        part: context.part,
      );
    }
    context.part = '[Content_Types].xml';
    final typesRoot = package.readXml(context.part).rootElement;
    if (typesRoot.name.local != 'Types' ||
        typesRoot.namespaceUri !=
            'http://schemas.openxmlformats.org/package/2006/content-types') {
      throw PreservationFailure(
        code: 'content-types-envelope',
        operation: context.operation,
        part: context.part,
      );
    }
  }
  final editable = <String>{'word/document.xml'};
  final commentParts = <String>{};
  final emptyReviewParts = <String>{};
  const commentRoles = {
    'comments',
    'commentsExtended',
    'commentsIds',
    'commentsExtensible',
  };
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
    'commentsExtensible',
  };
  for (final package in [source, exported]) {
    const rels = 'word/_rels/document.xml.rels';
    context.operation = 'discover-stories';
    context.part = rels;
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
              ) ||
              const {
                'http://schemas.microsoft.com/office/2011/relationships/commentsExtended',
                'http://schemas.microsoft.com/office/2016/09/relationships/commentsIds',
                'http://schemas.microsoft.com/office/2018/08/relationships/commentsExtensible',
              }.contains(type)) &&
          rel.getAttribute('TargetMode') != 'External' &&
          roles.contains(Uri.parse(type).pathSegments.lastOrNull)) {
        final path = Uri.parse(
          'word/',
        ).resolve(target).path.replaceFirst(RegExp(r'^/'), '');
        editable.add(path);
        if (commentRoles.contains(Uri.parse(type).pathSegments.lastOrNull)) {
          commentParts.add(path);
        }
      }
    }
  }
  final normalizeFalseRtl = [source, exported].every(
    (package) => editable.where(package.partNames.contains).every((name) {
      context.operation = 'rtl-inheritance';
      context.part = name;
      return package
          .readXml(name)
          .descendants
          .whereType<XmlElement>()
          .every(
            (e) =>
                !wordNamespaces.contains(e.namespaceUri) ||
                e.name.local != 'rtl' ||
                const {
                  '0',
                  'false',
                  'off',
                }.contains(e.getAttribute('val', namespace: e.namespaceUri)),
          );
    }),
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
    context.operation = 'restore-story';
    context.part = name;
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
          part: name,
        );
      });
    }
  }
  // SuperDoc omits all comment parts after deleting the last thread. Restore
  // empty, declared parts rather than resurrecting their old records. This is
  // allowed only when every exported story has no remaining comments/anchors,
  // and the normal guard proves no unsupported payload would be discarded.
  bool noExportedComments() => editable
      .where(exported.partNames.contains)
      .every(
        (name) => exported
            .readXml(name)
            .descendants
            .whereType<XmlElement>()
            .every(
              (node) =>
                  !wordNamespaces.contains(node.namespaceUri) ||
                  !{
                    'comment',
                    'commentRangeStart',
                    'commentRangeEnd',
                    'commentReference',
                  }.contains(node.name.local),
            ),
      );
  for (final name in source.partNames.toList()) {
    context.operation = 'retain-parts';
    context.part = name;
    if (name == '[Content_Types].xml' || name.endsWith('.rels')) continue;
    if (!exported.partNames.contains(name)) {
      if (commentParts.contains(name) && noExportedComments()) {
        final original = source.readXml(name);
        final empty = original.copy()..rootElement.children.clear();
        guardProtectedXml(
          original,
          empty,
          normalizeFalseRtl: normalizeFalseRtl,
          part: name,
        );
        exported.addPart(name, utf8.encode(empty.toXmlString()));
        emptyReviewParts.add(name);
        continue;
      }
      if (editable.contains(name)) {
        throw PreservationFailure(
          code: 'document-part-missing',
          operation: 'retain-parts',
          part: name,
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
    context.operation = 'merge-records';
    context.part = name;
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
      (updated) => mergePackageRecords(name, original, updated, {
        ...opaque,
        ...emptyReviewParts,
      }),
    );
  }
  // Validate every retained internal relationship, including opaque stories.
  for (final name in exported.partNames.where(
    (name) => name.endsWith('.rels'),
  )) {
    context.operation = 'relationships';
    context.part = name;
    validateRelationships(
      name,
      exported.readXml(name),
      exported.partNames.toSet(),
    );
  }
  for (final name in editable.where(exported.partNames.contains)) {
    context.operation = 'story-references';
    context.part = name;
    final slash = name.lastIndexOf('/');
    final rels =
        '${name.substring(0, slash)}/_rels/${name.substring(slash + 1)}.rels';
    validateStoryReferences(
      exported.readXml(name),
      exported.partNames.contains(rels) ? exported.readXml(rels) : null,
      part: name,
    );
  }
  return exported;
}
