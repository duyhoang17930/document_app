import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'edits blank cells, evaluates formulas, and preserves unrelated parts',
    () {
      final document = SpreadsheetDocument(_package());

      document.setText('A1', '2');
      document.setText('B1', '3');
      document.setFormula('C1', '=SUM(A1:B1)');

      expect(document.readCell('C1').formula, 'SUM(A1:B1)');
      expect(document.readCell('C1').value, '5');
      expect(document.package.partBytes('custom.bin'), <int>[1, 2, 3]);
    },
  );

  test('supports sheet lifecycle operations', () {
    final document = SpreadsheetDocument(_package(withWorkbook: true));
    final added = document.addSheet(name: 'Budget');

    expect(document.sheets.last.name, 'Budget');
    document.renameSheet(added, 'Forecast');
    expect(document.sheets.last.name, 'Forecast');
    document.moveSheet(added, -1);
    expect(document.sheets.first.name, 'Forecast');
    document.deleteSheet(added);
    expect(document.sheets, hasLength(1));
  });

  test('cell formatting actions merge with existing style', () {
    final document = SpreadsheetDocument(_package());

    document.setCellStyle(
      'A1',
      const SpreadsheetCellStyle(bold: true, fillColor: '#DBEAFE'),
    );
    document.setCellStyle(
      'A1',
      const SpreadsheetCellStyle(horizontalAlignment: 'center'),
    );

    final style = document.styleFor('A1');
    expect(style.bold, isTrue);
    expect(style.fillColor, contains('DBEAFE'));
    expect(style.horizontalAlignment, 'center');
  });
}

OoxmlPackage _package({bool withWorkbook = false}) {
  final archive = Archive()
    ..addFile(
      ArchiveFile.bytes(
        'xl/worksheets/sheet1.xml',
        utf8.encode(
          '<worksheet><sheetData><row r="1"><c r="A1" t="inlineStr"><is><t></t></is></c></row></sheetData></worksheet>',
        ),
      ),
    )
    ..addFile(ArchiveFile.bytes('custom.bin', <int>[1, 2, 3]));
  if (withWorkbook) {
    archive
      ..addFile(
        ArchiveFile.bytes(
          'xl/workbook.xml',
          utf8.encode(
            '<workbook xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Sheet 1" sheetId="1" r:id="rId1"/></sheets></workbook>',
          ),
        ),
      )
      ..addFile(
        ArchiveFile.bytes(
          'xl/_rels/workbook.xml.rels',
          utf8.encode(
            '<Relationships><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>',
          ),
        ),
      );
  }
  return OoxmlPackage.open(ZipEncoder().encode(archive));
}
