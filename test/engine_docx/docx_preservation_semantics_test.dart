import 'package:flutter_test/flutter_test.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import 'package:document_app/engines/docx/src/docx_export_preserver.dart';
import 'package:document_app/engines/docx/src/docx_export_xml.dart';
import 'package:document_app/engines/docx/src/docx_preservation_failure.dart';
import 'package:document_app/engines/docx/src/persistence/word_snapshot_builder.dart';
import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';

import 'docx_export_preserver_test.dart' as fixture;

void main() {
  test(
    'simple TOC and equivalent complex field retain instructions and new text',
    () {
      const instruction = ' TOC \\o &quot;1-3&quot; \\h ';
      const simple =
          '<w:fldSimple w:instr="$instruction"><w:r><w:t>Old result</w:t></w:r></w:fldSimple>';
      const complex =
          '<w:r><w:fldChar w:fldCharType="begin"/></w:r>'
          '<w:r><w:instrText xml:space="preserve"> TOC \\o "1-3" \\h </w:instrText></w:r>'
          '<w:r><w:fldChar w:fldCharType="separate"/></w:r>'
          '<w:r><w:t>New result</w:t></w:r>'
          '<w:r><w:fldChar w:fldCharType="end"/></w:r>';
      final result = OoxmlPackage.open(
        preserveDocxExport((
          fixture.package('Before', extension: simple),
          fixture.package('After', extension: complex),
        )),
      );
      expect(
        result.readXml('word/document.xml').innerText,
        contains('New result'),
      );
      for (final protected in [
        simple.replaceFirst('w:instr=', 'w:fldLock="true" w:instr='),
        simple.replaceFirst('w:instr=', 'x:extra="PRIVATE" w:instr='),
      ]) {
        expect(
          () => preserveDocxExport((
            fixture.package('Before', extension: protected),
            fixture.package('After', extension: complex),
          )),
          throwsStateError,
        );
      }
      expect(
        () => preserveDocxExport((
          fixture.package('Before', extension: simple),
          fixture.package(
            'After',
            extension: complex.replaceFirst('1-3', '1-4'),
          ),
        )),
        throwsStateError,
      );
    },
  );
  test(
    'the predefined xml namespace has the same QName with or without declaration',
    () {
      final a = XmlDocument.parse(
        '<w:future xmlns:w="${fixture.ns}" xml:space="preserve"> Text </w:future>',
      ).rootElement;
      final b = XmlDocument.parse(
        '<w:future xmlns:w="${fixture.ns}" xmlns:xml="http://www.w3.org/XML/1998/namespace" xml:space="preserve"> Text </w:future>',
      ).rootElement;
      expect(docxElementSignature(a), docxElementSignature(b));
    },
  );
  String control(String properties) =>
      '<w:sdt><w:sdtPr>$properties</w:sdtPr>'
      '<w:sdtContent><w:r><w:t>Control</w:t></w:r></w:sdtContent></w:sdt>';
  void reject(String before, String after) {
    expect(
      () => preserveDocxExport((
        fixture.package('Before', extension: before),
        fixture.package('After', extension: after),
      )),
      throwsA(
        isA<PreservationFailure>().having(
          (e) => e.code,
          'code',
          'protected-structure-changed',
        ),
      ),
    );
  }

  test('element-only content-control properties tolerate indentation', () {
    const sourceControl = '''<w:sdt><w:sdtPr>
      <w:alias w:val="Fixture control"/>
      <w:id w:val="100001"/>
      <w:richText/>
    </w:sdtPr><w:sdtContent><w:r><w:t>Control</w:t></w:r></w:sdtContent></w:sdt>''';
    const exportedControl =
        '<w:sdt><w:sdtPr><w:alias w:val="Fixture control"/>'
        '<w:id w:val="100001"/><w:richText/></w:sdtPr><w:sdtContent>'
        '<w:r><w:t>Control</w:t></w:r></w:sdtContent></w:sdt>';
    final result = OoxmlPackage.open(
      preserveDocxExport((
        fixture.package('Before', extension: sourceControl),
        fixture.package('After', extension: exportedControl),
      )),
    );
    expect(
      result.readXml('word/document.xml').rootElement.innerText,
      contains('After'),
    );
    expect(
      result
          .readXml('word/document.xml')
          .findAllElements('w:alias')
          .single
          .getAttribute('w:val'),
      'Fixture control',
    );
  });
  test(
    'v1 property reordering retains identities, attributes and edited text',
    () {
      final result = OoxmlPackage.open(
        preserveDocxExport((
          fixture.package(
            'Before',
            extension: control(
              '<w:alias w:val="Alias"/><w:id w:val="7"/><w:richText/>',
            ),
          ),
          fixture.package(
            'After',
            extension: control(
              '<w:id w:val="7"/><w:alias w:val="Alias"/><w:richText/>',
            ),
          ),
        )),
      );
      expect(result.readXml('word/document.xml').innerText, contains('After'));
      expect(result.partBytes('custom/opaque.bin'), [0, 255, 128, 42]);
      reject(
        control('<w:id w:val="7"/><w:alias w:val="Alias"/>'),
        control('<w:alias w:val="Alias"/><w:id w:val="8"/>'),
      );
      reject(control('<w:alias w:val="Alias"/>'), control(''));
    },
  );
  test(
    'unknown and duplicate properties never get a generic unordered merge',
    () {
      reject(
        control('<w:id w:val="1"/><w:id w:val="2"/>'),
        control('<w:id w:val="2"/><w:id w:val="1"/>'),
      );
      reject(
        control('<w:future/><w:id w:val="1"/>'),
        control('<w:id w:val="1"/><w:future/>'),
      );
      reject(
        '<w:future> <w:child/> </w:future>',
        '<w:future><w:child/></w:future>',
      );
    },
  );
  test('text, deleted text, field whitespace and xml:space remain significant', () {
    for (final node in ['instrText', 'future']) {
      reject('<w:$node> VALUE </w:$node>', '<w:$node>VALUE</w:$node>');
    }
    reject(
      '<w:sdt><w:sdtPr xml:space="preserve"> <w:id w:val="1"/> </w:sdtPr></w:sdt>',
      '<w:sdt><w:sdtPr xml:space="preserve"><w:id w:val="1"/></w:sdtPr></w:sdt>',
    );
    reject(
      '<w:sdt><w:sdtPr>\u00a0<w:id w:val="1"/></w:sdtPr></w:sdt>',
      '<w:sdt><w:sdtPr><w:id w:val="1"/></w:sdtPr></w:sdt>',
    );
  });
  test(
    'worker retains part, counts and original structured failure across isolate',
    () async {
      final source = fixture.package(
        'PRIVATE',
        extension: '<w:future w:val="PRIVATE"/>',
      );
      try {
        await runWordSnapshot(
          WordSnapshotInput(source: source, bytes: fixture.package('New')),
        );
        fail('Expected preservation to reject real structure loss');
      } on WordSnapshotFailure catch (error) {
        expect(error.phase, 'preservation');
        expect(error.failureCode, 'protected-structure-changed');
        expect(error.deterministic, isTrue);
        final detail = error.preservationFailure!;
        expect(detail.part, 'word/document.xml');
        expect(detail.expected, 1);
        expect(detail.actual, 0);
        expect(detail.originalStack, isNotNull);
        expect(detail.diagnostic.toString(), isNot(contains('PRIVATE')));
      }
    },
  );
  test(
    'diagnostics classify limits and XML errors without message matching',
    () {
      final errors = <Object, String>{
        const FileTooLargeFailure(99): 'resource-limit',
        const CorruptFileFailure(): 'corrupt-package',
        const FormatException('PRIVATE'): 'invalid-format',
      };
      try {
        XmlDocument.parse('<w:broken');
      } catch (error) {
        errors[error] = 'xml-parse';
      }
      for (final entry in errors.entries) {
        final context = PreservationContext()..operation = 'source-open';
        try {
          context.run<void>(() => throw entry.key);
          fail('Expected failure');
        } on PreservationFailure catch (error) {
          expect(error.code, entry.value);
          expect(identical(error.cause, entry.key), isTrue);
          expect(error.originalStack, isNotNull);
          expect(error.toString(), isNot(contains('PRIVATE')));
        }
      }
    },
  );
  test(
    'source CRC and resource failures retain their specific reason',
    () async {
      final source = OoxmlPackage.open(fixture.package('Original'));
      final archive = Archive();
      for (final name in source.partNames) {
        final bytes = source.partBytes(name);
        archive.addFile(ArchiveFile.noCompress(name, bytes.length, bytes));
      }
      final corrupt = Uint8List.fromList(ZipEncoder().encode(archive));
      corrupt[latin1.decode(corrupt).indexOf('Original')] = 'X'.codeUnitAt(0);
      await expectLater(
        runWordSnapshot(
          WordSnapshotInput(source: corrupt, bytes: fixture.package('Edited')),
        ),
        throwsA(
          isA<WordSnapshotFailure>()
              .having((e) => e.phase, 'phase', 'preservation')
              .having((e) => e.failureCode, 'code', 'crc-mismatch')
              .having(
                (e) => e.preservationFailure!.operation,
                'operation',
                'source-open',
              )
              .having(
                (e) => e.preservationFailure!.part,
                'part',
                'word/document.xml',
              )
              .having(
                (e) => e.preservationFailure!.cause,
                'original cause',
                isA<CorruptFileFailure>(),
              ),
        ),
      );
      final context = PreservationContext()..operation = 'source-open';
      expect(
        () => context.run(
          () => OoxmlPackage.open(
            fixture.package('Text'),
            maxPartBytes: 2,
            diagnostics: context.opening,
          ),
        ),
        throwsA(
          isA<PreservationFailure>()
              .having((e) => e.code, 'code', 'resource-limit')
              .having((e) => e.expected, 'limit', 2)
              .having((e) => e.actual, 'measured bytes', greaterThan(2)),
        ),
      );
    },
  );
}
