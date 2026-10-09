import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
