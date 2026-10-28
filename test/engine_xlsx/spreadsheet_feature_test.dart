import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:document_app/core/document_app_core.dart';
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
    document.setCellStyleRange(
      'A1:B1',
      const SpreadsheetCellStyle(
        wrapText: true,
        borderStyle: 'thin',
        borderColor: '#94A3B8',
      ),
    );

    final style = document.styleFor('A1');
    expect(style.bold, isTrue);
    expect(style.fillColor, contains('DBEAFE'));
    expect(style.horizontalAlignment, 'center');
    expect(style.wrapText, isTrue);
    expect(style.borderStyle, 'thin');
    expect(style.borderColor, contains('94A3B8'));
  });

  test('updates formula and merge references when inserting rows', () {
    final document = SpreadsheetDocument(_package());
    document.setText('A1', '2');
    document.setFormula('B1', '=A1+1');
    document.mergeCells('A1:B1');
    document.insertRows(1);

    expect(document.readCell('B2').formula, 'A2+1');
    expect(
      document.package.readXml('xl/worksheets/sheet1.xml').toXmlString(),
      contains('ref="A2:B2"'),
    );
  });

  test('supports cross-sheet formulas, dependency tracking, and cycles', () {
    final document = SpreadsheetDocument(_multiSheetPackage());
    document.setText('A1', '2');
    document.setText('A2', '3');
    document.selectSheet('xl/worksheets/sheet2.xml');
    document.setFormula('B1', "=SUM('Data Sheet'!A1:A2)");

    expect(document.readCell('B1').value, '5');
    expect(
      document.formulaDependencies().values.expand((items) => items),
      contains('xl/worksheets/sheet1.xml!A1'),
    );

    document.selectSheet('xl/worksheets/sheet1.xml');
    document.setFormula('C1', '=D1+1');
    document.setFormula('D1', '=C1+1');
    expect(document.readCell('C1').value, '#CIRCULAR!');
    expect(document.formulaErrors().values, contains('#CIRCULAR!'));
  });

  test('supports TSV paste, fill translation, replace, and sorting', () {
    final document = SpreadsheetDocument(_package());
    document.pasteTsv('A1', '2\tbanana\n1\tapple');
    expect(document.copyRangeAsTsv('A1:B2'), '2\tbanana\n1\tapple');

    document.setFormula('C1', '=A1');
    document.fillDown('C1:C2');
    expect(document.readCell('C2').formula, 'A2');
    expect(document.findAndReplace('apple', 'apricot'), 1);
    document.sortRange('A1:B2');
    expect(document.readCell('A1').value, '1');
    expect(document.readCell('B1').value, 'apricot');
  });

  test(
    'validates and reopens the saved XLSX while preserving package parts',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'document-app-xlsx-',
      );
      final target = File(
        '${directory.path}${Platform.pathSeparator}saved.xlsx',
      );
      try {
        await target.writeAsBytes([0]);
        final document = SpreadsheetDocument(_package());
        document.setText('A1', 'saved');
        await const XlsxEngine().save(document, Uri.file(target.path));

        final reopened = await const XlsxEngine().open(Uri.file(target.path));
        expect(reopened.readCell('A1').value, 'saved');
        expect(reopened.package.partBytes('custom.bin'), <int>[1, 2, 3]);
      } finally {
        if (await directory.exists()) await directory.delete(recursive: true);
      }
    },
  );

  test('rejects an XLSX package without worksheets', () {
    final archive = Archive()
      ..addFile(ArchiveFile.bytes('custom.bin', <int>[1, 2, 3]));
    final package = OoxmlPackage.open(ZipEncoder().encode(archive));
    expect(
      () => XlsxPackageValidator.validate(package),
      throwsA(isA<CorruptFileFailure>()),
    );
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

OoxmlPackage _multiSheetPackage() {
  final archive = Archive()
    ..addFile(
      ArchiveFile.bytes(
        'xl/worksheets/sheet1.xml',
        utf8.encode(
          '<worksheet><sheetData><row r="1"></row><row r="2"></row></sheetData></worksheet>',
        ),
      ),
    )
    ..addFile(
      ArchiveFile.bytes(
        'xl/worksheets/sheet2.xml',
        utf8.encode(
          '<worksheet><sheetData><row r="1"></row></sheetData></worksheet>',
        ),
      ),
    )
    ..addFile(
      ArchiveFile.bytes(
        'xl/workbook.xml',
        utf8.encode(
          '<workbook xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">'
          '<sheets><sheet name="Data Sheet" sheetId="1" r:id="rId1"/>'
          '<sheet name="Summary" sheetId="2" r:id="rId2"/></sheets></workbook>',
        ),
      ),
    )
    ..addFile(
      ArchiveFile.bytes(
        'xl/_rels/workbook.xml.rels',
        utf8.encode(
          '<Relationships>'
          '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>'
          '<Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet2.xml"/>'
          '</Relationships>',
        ),
      ),
    )
    ..addFile(ArchiveFile.bytes('custom.bin', <int>[1, 2, 3]));
  return OoxmlPackage.open(ZipEncoder().encode(archive));
}
