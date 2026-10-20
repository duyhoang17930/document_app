import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/src/screens/pdf_word_progress_dialog.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_task.dart';
import 'package:document_app/src/services/pdf_word/pdf_word_model.dart';

void main() {
  testWidgets('real counts, cancellation waits, no fake overall percentage', (
    tester,
  ) async {
    final gate = Completer<void>();
    final task = PdfWordTask<String>(
      work: (cancel, report) async {
        report(
          const PdfWordProgress(
            PdfWordStage.recognizing,
            completedPages: 2,
            totalPages: 10,
          ),
        );
        await gate.future;
        cancel.check();
        return 'done';
      },
    );
    addTearDown(task.dispose);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('vi'),
        supportedLocales: const [Locale('vi')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  showPdfWordConversion(context, 'sample.pdf', task),
              child: const Text('Start'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Start'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Đang chuyển sang Word'), findsOneWidget);
    expect(find.text('Đã xử lý 2/10 trang'), findsOneWidget);
    expect(find.text('sample.pdf'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    await tester.tap(find.text('Hủy'));
    await tester.pump();
    expect(task.value.stage, PdfWordStage.cancelling);
    expect(find.textContaining('chờ tác vụ'), findsWidgets);
    gate.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(task.result, isNull);
    expect(find.text('Đang chuyển sang Word'), findsNothing);
    expect(find.text('Start'), findsOneWidget);
  });
  testWidgets(
    'failure shows actual phase/code and retry publishes only after completion',
    (tester) async {
      var fail = true;
      final task = PdfWordTask<String>(
        work: (cancel, report) async {
          report(const PdfWordProgress(PdfWordStage.building));
          if (fail) throw const PdfWordFailure('no-editable-text');
          return 'saved';
        },
      );
      addTearDown(task.dispose);
      String? output;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () async {
                  output = await showPdfWordConversion(
                    context,
                    'scan.pdf',
                    task,
                  );
                },
                child: const Text('Start'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Start'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Conversion failed'), findsOneWidget);
      expect(find.text('Building Word document'), findsOneWidget);
      expect(find.textContaining('[no-editable-text]'), findsOneWidget);
      expect(output, isNull);
      fail = false;
      await tester.tap(find.text('Retry'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(output, 'saved');
      expect(find.text('Start'), findsOneWidget);
    },
  );
}
