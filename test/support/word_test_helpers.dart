import 'dart:io';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:document_app/src/screens/document_editor_page.dart';
import 'package:document_app/src/screens/word_editor_ui.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Exercise the real merged Drift metadata store in a disposable directory.
/// Platform plugins are absent in widget tests; initialize outside fake async
/// so its native SQLite connection cannot stall the Word save completion.
void configureWordTestStorage() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('word-widget-library-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => root.path);
    await LocalDocumentLibrary.instance.initialize();
  });
  tearDownAll(() async {
    await LocalDocumentLibrary.instance.maintenance;
    await LocalDocumentLibrary.instance.database.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    try {
      await root.delete(recursive: true);
    } on PathAccessException {
      // The Windows SQLite worker can retain the closed test database handle
      // until the test process exits. Keep that OS cleanup detail from
      // turning otherwise passing widget tests into failures.
    }
  });
}

/// Loading and validating DOCX now uses real worker isolates. Wait for the
/// observable result instead of assuming all I/O finishes within 100 ms.
Future<void> waitForWordEditor(WidgetTester tester, {bool edit = true}) async {
  await tester.runAsync(() async {
    final deadline = DateTime.now().add(const Duration(seconds: 30));
    while (DateTime.now().isBefore(deadline)) {
      await tester.pump();
      if (find.byType(WordEditorSurface).evaluate().isNotEmpty) return;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });
  expect(find.byType(WordEditorSurface), findsOneWidget);
  await tester.pumpAndSettle();
  // Legacy editing tests explicitly enter editing; opening a file now reads.
  if (edit) {
    final bar = tester.widget<WordAppBar>(find.byType(WordAppBar));
    if (bar.readOnly) {
      await tester.tap(find.byKey(const ValueKey('word-action-1')));
      await tester.pumpAndSettle();
    }
  }
}

Future<void> waitForWordSave(WidgetTester tester) async {
  bool saving() {
    final headerSaving = find
        .byType(WordAppBar)
        .evaluate()
        .any((element) => (element.widget as WordAppBar).isSaving);
    final page = find.byType(DocumentEditorPage);
    if (page.evaluate().isEmpty) return headerSaving;
    final dynamic state = tester.state(page);
    return headerSaving || state.wordSaveCoordinator?.busy == true;
  }

  await tester.runAsync(() async {
    // Source saves validate and stamp packages in worker isolates, and may
    // queue behind a draft write. Leave room for these real I/O stages on a
    // loaded test host; completion and reopened file contents are still checked.
    final deadline = DateTime.now().add(const Duration(seconds: 45));
    while (DateTime.now().isBefore(deadline)) {
      await tester.pump();
      if (!saving()) return;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });
  expect(saving(), isFalse, reason: 'Word save did not finish');
  await tester.pump(const Duration(milliseconds: 300));
}

Future<void> pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var frame = 0; frame < 100; frame++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.pump(const Duration(milliseconds: 100));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
  }
}
