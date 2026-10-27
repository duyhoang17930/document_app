import 'package:document_app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';

import 'support/word_test_helpers.dart';

void main() {
  configureWordTestStorage();
  testWidgets('navigates across the primary shell and settings', (
    tester,
  ) async {
    await tester.pumpWidget(const MainApp());
    await pumpUntilFound(tester, find.text('Home'));

    await tester.tap(find.text('Files').last);
    await tester.pumpAndSettle();
    expect(find.text('Files'), findsWidgets);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(
      find.text('Personalize the workspace and privacy choices.'),
      findsOneWidget,
    );
    expect(find.text('Language'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  });
}
