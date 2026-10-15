import 'dart:convert';
import 'package:xml/xml.dart';

import 'package:archive/archive.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('range formatting reuses styles across equal source styles', () {
    final archive = Archive()
      ..addFile(
        ArchiveFile.bytes(
          'xl/worksheets/sheet1.xml',
          utf8.encode('<worksheet><sheetData/></worksheet>'),
        ),
      );
    final document = SpreadsheetDocument(
      OoxmlPackage.open(ZipEncoder().encode(archive)),
    );
    document.setCellStyleRange(
      'A1:D100',
      const SpreadsheetCellStyle(bold: true),
    );
    expect(
      document.readCell('A1').styleIndex,
      document.readCell('D100').styleIndex,
    );
    final styles = document.package.readXml('xl/styles.xml');
    expect(styles.findAllElements('cellXfs').single.getAttribute('count'), '2');
  });
  test(
    'range styles preserve independent cell formats and toggle after reopen',
    () {
      final archive = Archive()
        ..addFile(
          ArchiveFile.bytes(
            'xl/worksheets/sheet1.xml',
            utf8.encode('<worksheet><sheetData/></worksheet>'),
          ),
        );
      final document = SpreadsheetDocument(
        OoxmlPackage.open(ZipEncoder().encode(archive)),
      );
      document.setCellStyle(
        'A1',
        const SpreadsheetCellStyle(numberFormat: 'currency'),
      );
      document.setCellStyle(
        'B1',
        const SpreadsheetCellStyle(numberFormat: 'percent'),
      );
      document.toggleRangeStyle('A1:B1', 'Bold');
      document.setCellStyleRange(
        'A1:B1',
        const SpreadsheetCellStyle(fontSize: 18),
      );
      final reopened = SpreadsheetDocument(
        OoxmlPackage.open(document.package.encode()),
      );
      expect(reopened.styleFor('A1').numberFormat, 'currency');
      expect(reopened.styleFor('B1').numberFormat, 'percent');
      expect(reopened.styleFor('B1').bold, isTrue);
      reopened.toggleRangeStyle('A1:B1', 'Bold');
      expect(reopened.styleFor('B1').bold, isFalse);
      expect(reopened.styleFor('B1').fontSize, 18);
    },
  );

  test('unmerge a selected member preserves unrelated merged range', () {
    final archive = Archive()
      ..addFile(
        ArchiveFile.bytes(
          'xl/worksheets/sheet1.xml',
          utf8.encode('<worksheet><sheetData/></worksheet>'),
        ),
      )
      ..addFile(ArchiveFile.bytes('custom.bin', [4, 5, 6]));
    final document = SpreadsheetDocument(
      OoxmlPackage.open(ZipEncoder().encode(archive)),
    );
    document.mergeCells('A1:B2');
    document.mergeCells('D1:E2');
    document.unmergeCells('B2');
    final package = OoxmlPackage.open(document.package.encode());
    final xml = package.readXml('xl/worksheets/sheet1.xml').toXmlString();
    expect(xml, isNot(contains('A1:B2')));
    expect(xml, contains('D1:E2'));
    expect(package.partBytes('custom.bin'), [4, 5, 6]);
  });
  test('reads and patches a worksheet cell without rebuilding other parts', () {
    final archive = Archive()
      ..addFile(
        ArchiveFile.bytes(
          'xl/worksheets/sheet1.xml',
          utf8.encode(
            '<worksheet><sheetData><row r="1"><c r="A1" t="inlineStr"><is><t>before</t></is></c></row></sheetData></worksheet>',
          ),
        ),
      )
      ..addFile(ArchiveFile.bytes('custom.bin', <int>[4, 5, 6]));
    final document = SpreadsheetDocument(
      OoxmlPackage.open(ZipEncoder().encode(archive)),
    );

    expect(document.readCell('A1').value, 'before');
    document.setText('A1', 'after');
    final reopened = SpreadsheetDocument(
      OoxmlPackage.open(document.package.encode()),
    );

    expect(reopened.readCell('A1').value, 'after');
    expect(reopened.package.partBytes('custom.bin'), <int>[4, 5, 6]);
  });
}
