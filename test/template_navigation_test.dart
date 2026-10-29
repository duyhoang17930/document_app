import 'package:document_app/src/app.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/word_test_helpers.dart';

void main() {
  configureWordTestStorage();
  for (final width in [320.0, 360.0, 600.0]) {
    testWidgets('category search and direct-link back at $width', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final router = container.read(routerProvider);
      addTearDown(router.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const DocumentApp(),
        ),
      );
      await pumpUntilFound(tester, find.text('Home'));
      expect(tester.takeException(), isNull);
      router.go('/templates/category/Career?kind=docx');
      await tester.pumpAndSettle();
      expect(
        find.text('Resume / CV'),
        findsOneWidget,
        reason: tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data)
            .join(' | '),
      );
      expect(tester.takeException(), isNull);
      await tester.enterText(find.byType(TextField), 'zz-no-match');
      await tester.pumpAndSettle();
      expect(find.text('Resume / CV'), findsNothing);
      await tester.tap(find.byType(AppBackButton));
      await tester.pumpAndSettle();
      expect(router.routeInformationProvider.value.uri.path, '/templates');
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
    });
  }
}
