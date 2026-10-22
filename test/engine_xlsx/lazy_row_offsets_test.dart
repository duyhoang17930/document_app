import 'package:document_app/engines/xlsx/src/lazy_row_offsets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/src/services/document_template_library.dart';
import 'package:document_app/src/l10n/app_localizations.dart';

void main() {
  testWidgets('opening a sparse last-row sheet measures only visible rows', (
    tester,
  ) async {
    final sheet = SpreadsheetDocument(
      OoxmlPackage.open(LocalDocumentFactory.xlsx()),
    );
    sheet.setText('A1048576', 'Last row');
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SpreadsheetGrid(document: sheet)),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(TextField).evaluate().length, lessThan(200));
  });
  test('million-row geometry only measures requested prefix and reuses it', () {
    var measured = 0;
    final offsets = LazyRowOffsets(1048576, (row) {
      measured++;
      return row == 2 ? 72 : 48;
    });
    expect(measured, 0);
    expect(offsets[3], 168);
    expect(measured, 3);
    expect(offsets[2], 120);
    expect(measured, 3);
    expect(offsets[4], 216);
    expect(measured, 4);
  });
}
