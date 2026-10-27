import 'package:document_app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';

import 'support/word_test_helpers.dart';

void main() {
  configureWordTestStorage();
  testWidgets('renders the foundation shell', (tester) async {
    await tester.binding.setSurfaceSize(const Size(374.2, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MainApp());
    await pumpUntilFound(tester, find.byType(FloatingActionButton));

    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.text('DocumentApp'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  });
}
