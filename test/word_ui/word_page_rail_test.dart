import 'package:document_app/src/screens/word_page_rail.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'rail reveals the current page when opened and after navigation',
    (tester) async {
      int? selected;
      Widget buildRail(int current) => MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.centerRight,
            child: WordPageRail(
              current: current,
              total: 100,
              texts: const [],
              onPage: (page) => selected = page,
              onClose: () {},
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildRail(80));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('word-page-tile-80')).hitTestable(),
        findsOneWidget,
      );
      await tester.pumpWidget(buildRail(2));
      await tester.pumpAndSettle();
      final page2 = find.byKey(const ValueKey('word-page-tile-2'));
      expect(page2.hitTestable(), findsOneWidget);
      await tester.tap(page2);
      expect(selected, 2);
    },
  );
}
