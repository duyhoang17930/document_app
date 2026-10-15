import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/navigation/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'office_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final font = FontLoader('OfficeGolden')
      ..addFont(rootBundle.load('assets/fonts/NotoSans-Regular.ttf'));
    await font.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  });

  for (final viewport in {
    'phone': const Size(414, 896),
    'tablet': const Size(834, 1194),
  }.entries) {
    for (final brightness in Brightness.values) {
      for (final language in ['en', 'vi']) {
        final name = '${viewport.key}_${brightness.name}_$language';
        testWidgets('shell $name', (tester) async {
          debugDisableShadows = false;
          addTearDown(() => debugDisableShadows = true);
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = viewport.value;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final theme = brightness == Brightness.light
              ? AppTheme.light()
              : AppTheme.dark();
          await tester.pumpWidget(
            MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: theme.copyWith(
                textTheme: theme.textTheme.apply(fontFamily: 'OfficeGolden'),
              ),
              locale: Locale(language),
              supportedLocales: AppLocalizations.supportedLocales,
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              home: const RepaintBoundary(
                key: ValueKey('golden'),
                child: AppShell(location: '/home', child: OfficeFixture()),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // Image generation/comparison is paused at the user's request. Keep
          // exercising the same locale/theme/viewport matrix without PNG output.
          expect(find.byType(AppShell), findsOneWidget);
          expect(find.byType(OfficeFixture), findsOneWidget);
          debugDisableShadows = true;
        });
      }
    }
  }
}
