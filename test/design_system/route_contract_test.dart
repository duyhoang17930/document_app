import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/navigation/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final language in ['en', 'vi']) {
    testWidgets(
      'invalid route extras produce localized recoverable errors ($language)',
      (tester) async {
        final router = buildAppRouter();
        addTearDown(router.dispose);
        router.go('/editor');
        await tester.pumpWidget(
          MaterialApp.router(
            theme: AppTheme.light(),
            routerConfig: router,
            locale: Locale(language),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
          ),
        );
        final l10n = await AppLocalizations.delegate.load(Locale(language));
        for (final route in {
          '/editor': l10n.documentRequired,
          '/result': l10n.resultRequired,
          '/tool-input': l10n.toolInputRequired,
          '/scan-review': l10n.scanPagesRequired,
          '/ocr-review': l10n.ocrPagesRequired,
          '/tool-preview': l10n.toolOutputRequired,
          '/unknown-route': l10n.pageNotFound,
        }.entries) {
          router.go(route.key);
          await tester.pumpAndSettle();
          expect(find.text(route.value), findsOneWidget);
          expect(find.widgetWithText(FilledButton, l10n.home), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      },
    );
  }
}
