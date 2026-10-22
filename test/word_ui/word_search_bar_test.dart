import 'dart:async';
import 'package:document_app/src/screens/word_search_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  String results(WidgetTester tester) => tester
      .widget<Semantics>(find.byKey(const ValueKey('word-search-results')))
      .properties
      .label!;

  testWidgets('inline search navigates, clears and closes using asset icons', (
    tester,
  ) async {
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          appBar: WordSearchSheet(
            onClose: () => closed = true,
            onFind: (query, index) async => query.isEmpty
                ? (count: 0, index: -1)
                : (count: 2, index: index % 2),
          ),
          body: const Text('Document remains visible'),
        ),
      ),
    );
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(Icon), findsNothing);
    await tester.enterText(
      find.byKey(const ValueKey('word-search-input')),
      'H',
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(results(tester), '1 / 2');
    await tester.tap(find.byKey(const ValueKey('word-search-next')));
    await tester.pumpAndSettle();
    expect(results(tester), '2 / 2');
    await tester.tap(find.byKey(const ValueKey('word-search-previous')));
    await tester.pumpAndSettle();
    expect(results(tester), '1 / 2');
    await tester.tap(find.byKey(const ValueKey('word-search-clear')));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(results(tester), '');
    expect(find.text('Document remains visible'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('word-search-done')));
    expect(closed, isTrue);
  });

  testWidgets(
    'stale search responses cannot replace the newest query results',
    (tester) async {
      final old = Completer<({int count, int index})>();
      final latest = Completer<({int count, int index})>();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            appBar: WordSearchSheet(
              onClose: () {},
              onFind: (query, _) => query == 'old' ? old.future : latest.future,
            ),
          ),
        ),
      );
      final input = find.byKey(const ValueKey('word-search-input'));
      await tester.enterText(input, 'old');
      await tester.pump(const Duration(milliseconds: 200));
      await tester.enterText(input, 'latest');
      await tester.pump(const Duration(milliseconds: 200));
      latest.complete((count: 3, index: 1));
      await tester.pumpAndSettle();
      expect(results(tester), '2 / 3');
      old.complete((count: 99, index: 0));
      await tester.pumpAndSettle();
      expect(results(tester), '2 / 3');
    },
  );
}
