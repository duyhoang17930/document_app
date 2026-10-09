import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

void main() {
  test('patches one XML part and preserves untouched parts', () {
    final original = _zip({
      'word/document.xml': utf8.encode(
        '<document><text>before</text></document>',
      ),
      'custom/opaque.bin': <int>[1, 2, 3, 4],
    });
    final package = OoxmlPackage.open(original);
    final untouchedBefore = package.partBytes('custom/opaque.bin');

    package.patchXml('word/document.xml', (document) {
      document.rootElement.getElement('text')!.innerText = 'after';
    });
    expect(package.changedPartNames, contains('word/document.xml'));
    final reopened = OoxmlPackage.open(package.encode());

    expect(
      reopened.readXml('word/document.xml').rootElement.innerText,
      'after',
    );
    expect(reopened.partBytes('custom/opaque.bin'), untouchedBefore);
  });

  test('rejects zip-slip entries', () {
    final traversal = _zip({'../outside.xml': utf8.encode('<x/>')});

    expect(
      () => OoxmlPackage.open(traversal),
      throwsA(isA<CorruptFileFailure>()),
    );
  });
}

List<int> _zip(Map<String, List<int>> parts) {
  final archive = Archive();
  for (final entry in parts.entries) {
    archive.addFile(ArchiveFile.bytes(entry.key, entry.value));
  }
  return ZipEncoder().encode(archive);
}
