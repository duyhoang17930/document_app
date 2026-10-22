import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/src/editing/editor_action.dart';
import 'package:document_app/src/editing/editor_shell.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_document/pdf_document.dart';

void main() {
  test(
    'PDF view settings preserve bytes and placement clears on page change',
    () async {
      final fixture = pw.Document()
        ..addPage(pw.Page(build: (_) => pw.Text('One')))
        ..addPage(pw.Page(build: (_) => pw.Text('Two')));
      final source = PdfSource('fixture.pdf', await fixture.save());
      addTearDown(source.dispose);
      final before = source.bytes;
      source.adapter.setColor(Colors.blue);
      source.adapter.setStrokeWidth(6);
      expect(source.adapter.color.toARGB32(), Colors.blue.toARGB32());
      expect(source.adapter.strokeWidth, 6);
      expect(source.bytes, before);
      expect(source.revision, 0);
      expect(source.isModified, isFalse);
      source.adapter.selectPlacement(0, const PdfRect(20, 20, 180, 70));
      source.adapter.addFreeText('Saved annotation');
      expect(source.adapter.hasAnnotations, isTrue);
      source.markViewerDirty();
      expect(source.revision, 1);
      final edited = source.bytes;
      source.adapter.activatePage(1);
      expect(source.adapter.placement, isNull);
      expect(source.adapter.selectedAnnotation, isNull);
      expect(source.bytes, edited);
      final reopened = PdfDocument.open(edited);
      expect(reopened.page(0).annotations, hasLength(1));
      source.adapter.undo();
      expect(source.adapter.hasAnnotations, isFalse);
      source.adapter.redo();
      expect(source.adapter.hasAnnotations, isTrue);
    },
  );
  for (final locale in ['en', 'vi']) {
    testWidgets(
      'PDF page movement and search navigation have distinct $locale labels',
      (t) async {
        late AppLocalizations l;
        Future<void> show(EditorMode mode) => t.pumpWidget(
          MaterialApp(
            locale: Locale(locale),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) {
                l = AppLocalizations.of(context);
                return Scaffold(
                  body: EditorRibbon(
                    kind: EditorKind.pdf,
                    mode: mode,
                    isEnabled: (_) => true,
                    onAction: (_) {},
                  ),
                );
              },
            ),
          ),
        );
        await show(EditorMode.compose);
        expect(find.text(l.pdfMovePageEarlier), findsOneWidget);
        expect(find.text(l.pdfPreviousMatch), findsNothing);
        await show(EditorMode.edit);
        expect(find.text(l.pdfPreviousMatch), findsOneWidget);
        expect(find.text(l.pdfMovePageEarlier), findsNothing);
        expect(t.takeException(), isNull);
      },
    );
  }
}

