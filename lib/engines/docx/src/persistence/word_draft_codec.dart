part of 'word_draft_store.dart';

Uint8List _encodeDraft((Uint8List, Map<String, Object>) input) {
  final (bytes, manifest) = input;
  manifest['payloadHash'] = wordSourceHash(bytes);
  final package = validatedDocxPackage(bytes);
  package.setPart(
    _part,
    utf8.encode(
      XmlElement(
        XmlName('draft'),
        [XmlAttribute(XmlName('xmlns'), _namespace)],
        [XmlText(jsonEncode(manifest))],
      ).toXmlString(),
    ),
  );
  OoxmlResources(
    package,
    'word/document.xml',
  ).ensureContentType(_part, 'application/xml');
  return package.encode();
}

WordDraft _decodeDraft((Uint8List, String, String, Uint8List?) input) {
  final (bytes, id, sourceHash, sourceBytes) = input;
  final package = OoxmlPackage.open(bytes);
  final root = package.readXml(_part).rootElement;
  if (root.namespaceUri != _namespace) {
    throw const FormatException('Invalid Word draft');
  }
  final meta = jsonDecode(root.innerText) as Map<String, dynamic>;
  if (meta['version'] != 1 ||
      meta['documentId'] != id ||
      meta['revision'] is! int ||
      meta['session'] is! String ||
      meta['sourceHash'] is! String ||
      meta['payloadHash'] is! String) {
    throw const FormatException('Invalid Word draft manifest');
  }
  var covered = false;
  if (sourceBytes != null) {
    final source = OoxmlPackage.open(sourceBytes);
    if (source.partNames.contains(_savePart)) {
      final root = source.readXml(_savePart).rootElement;
      if (root.namespaceUri == _namespace) {
        final stamps = jsonDecode(root.innerText) as Map<String, dynamic>;
        covered =
            stamps[meta['session']] is int &&
            (stamps[meta['session']] as int) >= (meta['revision'] as int);
      }
    }
  }
  final kind =
      meta['dirty'] == false || covered || sourceHash == meta['payloadHash']
      ? WordDraftKind.none
      : sourceHash == meta['sourceHash']
      ? WordDraftKind.available
      : WordDraftKind.conflict;
  // Keep the recovery manifest in the restored package as opaque provenance.
  // It is removed explicitly by source/copy snapshots before committing.
  return WordDraft(
    kind,
    bytes: bytes,
    session: meta['session'] as String,
    revision: meta['revision'] as int,
  );
}

Uint8List removeWordDraftManifest(Uint8List bytes) {
  final package = OoxmlPackage.open(bytes);
  if (!package.partNames.contains(_part)) return bytes;
  package.patchXml(
    '[Content_Types].xml',
    (xml) => xml.rootElement.children.removeWhere(
      (node) =>
          node is XmlElement && node.getAttribute('PartName') == '/$_part',
    ),
  );
  final archive = Archive();
  for (final name in package.partNames.where((name) => name != _part)) {
    archive.addFile(ArchiveFile.bytes(name, package.partBytes(name)));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// The source commit records covered draft revisions in the same atomic DOCX
/// as its content, so a crash before sidecar cleanup cannot resurrect a draft.
Uint8List stampWordSnapshot((Uint8List, Map<String, int>) input) {
  final package = OoxmlPackage.open(input.$1);
  stampWordPackage(package, input.$2);
  return package.encode();
}

void stampWordPackage(OoxmlPackage package, Map<String, int> revisions) {
  if (package.partNames.contains(_part)) {
    package.removePart(_part);
    package.patchXml(
      '[Content_Types].xml',
      (xml) => xml.rootElement.children.removeWhere(
        (node) =>
            node is XmlElement && node.getAttribute('PartName') == '/$_part',
      ),
    );
  }
  final stamps = <String, int>{};
  if (package.partNames.contains(_savePart)) {
    final previous = package.readXml(_savePart).rootElement;
    if (previous.namespaceUri != _namespace) {
      throw const FormatException('Conflicting Word save metadata');
    }
    stamps.addAll(Map<String, int>.from(jsonDecode(previous.innerText) as Map));
  }
  for (final entry in revisions.entries) {
    stamps.update(
      entry.key,
      (old) => old > entry.value ? old : entry.value,
      ifAbsent: () => entry.value,
    );
  }
  package.setPart(
    _savePart,
    utf8.encode(
      XmlElement(
        XmlName('saved'),
        [XmlAttribute(XmlName('xmlns'), _namespace)],
        [XmlText(jsonEncode(stamps))],
      ).toXmlString(),
    ),
  );
  OoxmlResources(
    package,
    'word/document.xml',
  ).ensureContentType(_savePart, 'application/xml');
}
