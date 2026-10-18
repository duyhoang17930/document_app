import 'dart:convert';
import 'dart:typed_data';

import 'package:document_app/engines/docx/src/docx_export_preserver.dart';
import 'package:document_app/engines/docx/src/docx_validation.dart';
import 'package:document_app/engines/docx/src/web/offline_word_controller.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_prepare.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xml/xml.dart';

import 'docx_export_preserver_test.dart' as fixture;

const _mc = 'http://schemas.openxmlformats.org/markup-compatibility/2006';
const _w14 = 'http://schemas.microsoft.com/office/word/2010/wordml';
const _wp14 =
    'http://schemas.microsoft.com/office/word/2010/wordprocessingDrawing';

Uint8List _document(
  String text,
  String prefixes, {
  String w14Prefix = 'w14',
  String w14Namespace = _w14,
  String extension = '',
}) {
  final package = OoxmlPackage.open(
    fixture.package(text, extension: extension),
  );
  package.patchXml('word/document.xml', (xml) {
    final root = xml.rootElement;
    root.setAttribute('xmlns:mc', _mc);
    root.setAttribute('xmlns:$w14Prefix', w14Namespace);
    root.setAttribute('xmlns:wp14', _wp14);
    root.setAttribute('mc:Ignorable', prefixes);
  });
  return package.encode();
}

void main() {
  test(
    'editor snapshot accepts added, reordered and renamed namespace prefixes',
    () async {
      final source = _document('Before', 'wp14 w14');
      final exported = _document(
        'Edited',
        'w15 alias wp14',
        w14Prefix: 'alias',
      );
      final package = OoxmlPackage.open(exported);
      package.patchXml('word/document.xml', (xml) {
        xml.rootElement.setAttribute('xmlns:w15', 'urn:test:word15');
      });
      final bytes = package.encode();
      final controller = OfflineWordController(sourceBytes: source);
      addTearDown(controller.dispose);
      controller.receive('{"type":"ready"}');
      controller.receive('{"type":"changed","revision":1}');
      controller.attach((script) async {
        final id = int.parse(
          RegExp(r'\((\d+)\)').firstMatch(script)!.group(1)!,
        );
        controller.receive(
          jsonEncode({
            'type': 'exportChunk',
            'id': id,
            'content': base64Encode(bytes),
          }),
        );
        controller.receive(
          jsonEncode({'type': 'exportDone', 'id': id, 'revision': 1}),
        );
      });
      // The same live snapshot feeds manual save, autosave and editor PDF.
      for (var i = 0; i < 2; i++) {
        final snapshot = await controller.exportDocument();
        validateDocxBytes(snapshot.bytes);
        expect(
          OoxmlPackage.open(
            snapshot.bytes,
          ).readXml('word/document.xml').rootElement.innerText,
          'Edited',
        );
        expect(
          OoxmlPackage.open(snapshot.bytes).partBytes('custom/opaque.bin'),
          [0, 255, 128, 42],
        );
        final pdfInput = prepareWordPdfDocument(snapshot.bytes);
        validateDocxBytes(pdfInput.bytes);
        expect(
          controller.isDirty,
          isTrue,
        ); // Export alone is not a saved commit.
      }
    },
  );

  test('duplicate prefixes for one namespace have set semantics', () {
    final source = _document('Before', 'w14 w14 wp14');
    expect(
      () => preserveDocxExport((source, _document('After', 'wp14 w14'))),
      returnsNormally,
    );
  });

  test(
    'removing or rebinding an original compatibility namespace is rejected',
    () {
      final source = _document('Before', 'w14 wp14');
      for (final after in [
        _document('After', 'w14'),
        _document('After', 'w14 wp14', w14Namespace: 'urn:changed'),
        _document('After', 'w14 wp14 undeclared'),
      ]) {
        expect(() => preserveDocxExport((source, after)), throwsStateError);
      }
    },
  );

  test(
    'compatibility changes cannot hide lost unsupported XML or attributes',
    () {
      final source = _document(
        'Before',
        'w14',
        extension: '<x:keep x:value="1"/>',
      );
      final after = _document('After', 'wp14 w14');
      expect(() => preserveDocxExport((source, after)), throwsStateError);
      final withAttribute = OoxmlPackage.open(after);
      withAttribute.patchXml('word/document.xml', (xml) {
        xml.rootElement.setAttribute('x:important', 'retain');
      });
      expect(
        () => preserveDocxExport((withAttribute.encode(), after)),
        throwsStateError,
      );
    },
  );
}
