import 'package:document_app/src/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [
    const Size(320, 850),
    const Size(844, 390),
    const Size(600, 960),
    const Size(1024, 768),
  ]) {
    for (final language in ['en', 'vi']) {
      for (final theme in [ThemeMode.light, ThemeMode.dark]) {
        testWidgets('routes $size $language $theme at large text', (
          tester,
        ) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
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
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'initial home');
          container.read(localeProvider.notifier).state = Locale(language);
          container.read(themeModeProvider.notifier).state = theme;
          for (final route in [
            '/home',
            '/files',
            '/tools',
            '/templates',
            '/settings',
          ]) {
            router.go(route);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: route);
          }
        });
      }
    }
  }
}
