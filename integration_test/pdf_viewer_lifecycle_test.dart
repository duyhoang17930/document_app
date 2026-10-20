import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('PDF status survives initial loading and document reload', (
    tester,
  ) async {
    final document = pw.Document()
      ..addPage(pw.Page(build: (_) => pw.Text('Viewer lifecycle')));
    final source = PdfSource('viewer-lifecycle.pdf', await document.save());
    addTearDown(source.dispose);

    Widget viewer() => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: PdfEditorViewer(source: source)),
    );

    Future<void> waitForViewer() async {
      final deadline = DateTime.now().add(const Duration(seconds: 30));
      while (!source.viewer.isReady && DateTime.now().isBefore(deadline)) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(source.viewer.isReady, isTrue);
      await tester.pump(const Duration(milliseconds: 200));
      expect(tester.takeException(), isNull);
      final context = tester.element(find.byType(PdfEditorViewer));
      expect(
        find.text(
          AppLocalizations.of(
            context,
          ).pdfPageStatus(1, 1, (source.viewer.currentZoom * 100).round()),
        ),
        findsOneWidget,
      );
    }

    expect(source.viewer.isReady, isFalse);
    await tester.pumpWidget(viewer());
    await waitForViewer();
    source.markViewerDirty();
    await tester.pumpWidget(viewer());
    await waitForViewer();
    await tester.pumpWidget(const SizedBox.shrink());
    expect(tester.takeException(), isNull);
  });
}
