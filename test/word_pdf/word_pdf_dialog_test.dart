import 'dart:async';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/screens/word_pdf_dialog_session.dart';
import 'package:document_app/src/services/word_pdf/word_pdf_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const longName =
    'Báo cáo tiếng Việt có tên rất dài và nhiều thông tin về tài liệu cần chuyển đổi.docx';

Future<void> open(
  WidgetTester t,
  WordPdfDialogSession<String> session, {
  Locale locale = const Locale('en'),
  Brightness brightness = Brightness.light,
  double textScale = 1,
  void Function(String?)? onDone,
}) async {
  await t.pumpWidget(
    MaterialApp(
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.blue,
          brightness: brightness,
        ),
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              final result = await session.show(context, longName);
              onDone?.call(result);
            },
            child: const Text('Start'),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('Start'));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets(
    'progress has accessible page counts; only stage changes are live',
    (t) async {
      final semantics = t.ensureSemantics();
      try {
        final gate = Completer<String>();
        late WordPdfProgressCallback report;
        final session = WordPdfDialogSession<String>(
          work: (_, update) {
            report = update;
            return gate.future;
          },
        );
        addTearDown(session.dispose);
        await open(t, session);
        report(
          const WordPdfProgress(
            WordPdfStage.rendering,
            completedPages: 8,
            totalPages: 12,
          ),
        );
        await t.pump();
        final data = t
            .getSemantics(find.bySemanticsLabel('PDF conversion progress'))
            .getSemanticsData();
        expect(data.value, '67');
        expect(find.text('Processed 8 / 12 pages'), findsOneWidget);
        expect(data.flagsCollection.isLiveRegion, isFalse);
        expect(
          t
              .getSemantics(find.bySemanticsLabel('Rendering pages'))
              .getSemanticsData()
              .flagsCollection
              .isLiveRegion,
          isTrue,
        );
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
        await t.pump();
        expect(find.text('67%'), findsOneWidget);
        session.task.cancel();
        gate.complete('ignored');
        await t.pump();
        await t.pump();
      } finally {
        semantics.dispose();
      }
    },
  );
  for (final spec in [
    (const Size(320, 568), 'vi', Brightness.light, 1.0),
    (const Size(568, 320), 'en', Brightness.dark, 1.0),
    (const Size(280, 400), 'vi', Brightness.dark, 2.0),
    (const Size(640, 240), 'en', Brightness.light, 2.0),
  ]) {
    testWidgets('responsive dialog $spec', (t) async {
      t.view.physicalSize = spec.$1;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      final gate = Completer<String>();
      late WordPdfProgressCallback report;
      final session = WordPdfDialogSession<String>(
        work: (_, update) {
          report = update;
          return gate.future;
        },
      );
      addTearDown(session.dispose);
      await open(
        t,
        session,
        locale: Locale(spec.$2),
        brightness: spec.$3,
        textScale: spec.$4,
      );
      expect(
        t
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        isNull,
      );
      report(
        const WordPdfProgress(
          WordPdfStage.rendering,
          completedPages: 8,
          totalPages: 12,
        ),
      );
      await t.pump();
      expect(find.text('67%'), findsOneWidget);
      expect(t.widget<Text>(find.text(longName)).maxLines, 2);
      expect(t.takeException(), isNull);
      final rect = t.getRect(find.byType(Dialog));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(spec.$1.width));
      expect(rect.top, greaterThanOrEqualTo(0));
      expect(rect.bottom, lessThanOrEqualTo(spec.$1.height));
      // Resize while rendering: retain the same job and counts.
      final id = session.task.jobId;
      t.view.physicalSize = Size(spec.$1.height, spec.$1.width);
      await t.pump();
      expect(find.text('67%'), findsOneWidget);
      expect(session.task.jobId, id);
      expect(t.takeException(), isNull);
      session.task.cancel();
      gate.complete('discarded');
      await t.pump();
      await t.pump();
    });
  }

  testWidgets(
    'barrier cannot dismiss; Back waits for real cancel then ignores late result',
    (t) async {
      final gate = Completer<String>();
      var cancellations = 0, completions = 0;
      final session = WordPdfDialogSession<String>(
        work: (cancel, _) {
          cancel.listen(() => cancellations++);
          return gate.future;
        },
      );
      addTearDown(session.dispose);
      await open(
        t,
        session,
        onDone: (result) {
          expect(result, isNull);
          completions++;
        },
      );
      await t.tapAt(const Offset(1, 1));
      await t.pump();
      expect(find.byType(Dialog), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pump();
      expect(find.text('Cancelling conversion'), findsWidgets);
      expect(find.byType(Dialog), findsOneWidget);
      expect(
        t.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull,
      );
      session.task.cancel();
      expect(cancellations, 1);
      expect(completions, 0);
      gate.complete('late.pdf');
      await t.pump();
      await t.pump();
      expect(find.byType(Dialog), findsNothing);
      expect(completions, 1);
    },
  );

  testWidgets(
    'failure remains in dialog, retry has new identity, close does not publish',
    (t) async {
      var calls = 0;
      final gate = Completer<String>();
      final callbacks = <WordPdfProgressCallback>[];
      final session = WordPdfDialogSession<String>(
        work: (_, report) async {
          calls++;
          callbacks.add(report);
          if (calls == 1) throw StateError('export');
          return gate.future;
        },
      );
      addTearDown(session.dispose);
      await open(t, session);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('Close'), findsOneWidget);
      final old = session.task.jobId;
      await t.tap(find.text('Try again'));
      await t.pump();
      expect(session.task.jobId, greaterThan(old));
      callbacks.first(const WordPdfProgress(WordPdfStage.saving));
      expect(session.task.value.stage, WordPdfStage.preparing);
      gate.completeError(StateError('write'));
      await t.pump();
      expect(find.text('Could not convert to PDF'), findsOneWidget);
      await t.tap(find.text('Close'));
      await t.pump();
      await t.pump();
      expect(find.byType(Dialog), findsNothing);
    },
  );

  testWidgets(
    'fast completion closes once; disposing a route consumes late callbacks/errors',
    (t) async {
      var count = 0;
      final fast = WordPdfDialogSession<String>(
        work: (_, _) async => 'new.pdf',
      );
      await open(
        t,
        fast,
        onDone: (value) {
          expect(value, 'new.pdf');
          count++;
        },
      );
      await t.pump();
      expect(count, 1);
      expect(find.byType(Dialog), findsNothing);
      final gate = Completer<String>();
      late WordPdfProgressCallback report;
      final slow = WordPdfDialogSession<String>(
        work: (_, update) {
          report = update;
          return gate.future;
        },
      );
      await open(t, slow);
      slow.dispose();
      await t.pumpWidget(const SizedBox.shrink());
      report(const WordPdfProgress(WordPdfStage.saving));
      gate.completeError(StateError('late'));
      await t.pump();
      expect(t.takeException(), isNull);
    },
  );
}
