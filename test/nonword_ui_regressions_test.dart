import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/src/services/document_template_library.dart';
import 'package:document_app/src/widgets/ink_capture_dialog.dart';
import 'package:document_app/src/l10n/app_localizations.dart';

Widget app(Widget child) => MaterialApp(
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: child),
);
void main() {
  testWidgets('touch range selection works without a keyboard', (tester) async {
    final model = SpreadsheetDocument(
      OoxmlPackage.open(LocalDocumentFactory.xlsx()),
    );
    String? selection;
    await tester.pumpWidget(
      app(
        SpreadsheetGrid(
          document: model,
          onSelectionChanged: (value) => selection = value,
        ),
      ),
    );
    await tester.tap(find.byTooltip('Select range'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.byType(TextField),
      ),
      'A1:C4',
    );
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();
    expect(selection, 'A1:C4');
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'vertical merge is one editable area and frozen rows fit a phone',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final model = SpreadsheetDocument(
        OoxmlPackage.open(LocalDocumentFactory.xlsx()),
      );
      model.mergeCells('A1:B3');
      await tester.pumpWidget(app(SpreadsheetGrid(document: model)));
      final cell = find.bySemanticsLabel('A1');
      expect(cell, findsOneWidget);
      expect(tester.getSize(cell).height, greaterThanOrEqualTo(144));
      expect(find.bySemanticsLabel('B2'), findsNothing);
      model.setFreezePanes(rows: 12, columns: 1);
      await tester.pumpWidget(app(SpreadsheetGrid(document: model)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('a large vertical merge keeps row widgets virtualized', (
    tester,
  ) async {
    final model = SpreadsheetDocument(
      OoxmlPackage.open(LocalDocumentFactory.xlsx()),
    );
    model.mergeCells('A1:B10000');
    await tester.pumpWidget(app(SpreadsheetGrid(document: model)));
    expect(find.byType(TextField).evaluate().length, lessThan(200));
    final list = find.byType(ListView).first;
    await tester.dragFrom(const Offset(600, 400), const Offset(0, -1200));
    await tester.pumpAndSettle();
    expect(tester.widget<ListView>(list).controller!.offset, greaterThan(0));
    expect(find.byType(TextField).evaluate().length, lessThan(200));
    expect(tester.takeException(), isNull);
  });

  testWidgets('ink repaints and returns normalized points on small screens', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    List<List<Offset>>? result;
    await tester.pumpWidget(
      app(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              result = await showInkCaptureDialog(
                context,
                color: Colors.blue,
                strokeWidth: 9,
              );
            },
            child: const Text('Draw'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Draw'));
    await tester.pumpAndSettle();
    final paint = find
        .descendant(
          of: find.byType(InkCaptureDialog),
          matching: find.byWidgetPredicate(
            (widget) =>
                widget is CustomPaint &&
                widget.painter.runtimeType.toString() == '_InkPainter',
          ),
        )
        .last;
    final before = tester.widget<CustomPaint>(paint).painter!;
    expect((before as dynamic).color, Colors.blue);
    expect((before as dynamic).strokeWidth, 9);
    final box = tester.getRect(paint);
    final gesture = await tester.startGesture(
      box.topLeft + Offset(box.width * .1, box.height * .2),
    );
    await gesture.moveTo(box.center);
    await gesture.moveTo(box.topLeft + Offset(box.width * .9, box.height * .8));
    await gesture.up();
    await tester.pump();
    expect(
      tester.widget<CustomPaint>(paint).painter!.shouldRepaint(before),
      isTrue,
    );
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(result, isNotEmpty);
    expect(result!.last.last.dx, closeTo(.9, .02));
    expect(result!.last.last.dy, closeTo(.8, .02));
  });
}
