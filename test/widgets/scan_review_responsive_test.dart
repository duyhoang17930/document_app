import 'dart:io';

import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/engines/scan/engine_scan.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/screens/scan_review_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'scan review toolbar and export actions fit small viewports and large text',
    (tester) async {
      final page = ScanPage(
        path:
            '${Directory.systemTemp.path}${Platform.pathSeparator}'
            'scan-review-layout-${DateTime.now().microsecondsSinceEpoch}.png',
        index: 0,
      );

      const cases =
          <({Size size, double scale, Locale locale, ThemeMode themeMode})>[
            (
              size: Size(320, 568),
              scale: 1,
              locale: Locale('en'),
              themeMode: ThemeMode.light,
            ),
            (
              size: Size(320, 568),
              scale: 1.5,
              locale: Locale('vi'),
              themeMode: ThemeMode.dark,
            ),
            (
              size: Size(360, 800),
              scale: 1.3,
              locale: Locale('en'),
              themeMode: ThemeMode.light,
            ),
            (
              size: Size(393, 852),
              scale: 2,
              locale: Locale('vi'),
              themeMode: ThemeMode.dark,
            ),
            (
              // 1080x2400 physical at the configured 420dpi emulator scale is
              // about 411x914 logical pixels. The physical emulator run verifies
              // that exact profile separately.
              size: Size(411, 914),
              scale: 1,
              locale: Locale('en'),
              themeMode: ThemeMode.system,
            ),
          ];

      for (final testCase in cases) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = testCase.size;
        final router = GoRouter(
          initialLocation: '/',
          routes: [
            GoRoute(
              path: '/',
              builder: (_, _) =>
                  const Scaffold(body: Center(child: Text('Responsive home'))),
            ),
            GoRoute(
              path: '/scan',
              builder: (_, _) => ScanReviewPage(pages: [page]),
            ),
          ],
        );
        await tester.pumpWidget(
          MaterialApp.router(
            routerConfig: router,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: testCase.themeMode,
            locale: testCase.locale,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) {
              final media = MediaQuery.of(context);
              return MediaQuery(
                data: media.copyWith(
                  textScaler: TextScaler.linear(testCase.scale),
                ),
                child: child ?? const SizedBox.shrink(),
              );
            },
          ),
        );
        router.push('/scan');
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pump();

        final review = find.byType(ScanReviewPage);
        expect(review, findsOneWidget);
        final l10n = AppLocalizations.of(tester.element(review));
        final cancelText = tester.widget<Text>(find.text(l10n.cancel));
        expect(cancelText.maxLines, 1);
        expect(cancelText.softWrap, isFalse);
        expect(find.text(l10n.scanPageCount(1)), findsOneWidget);
        expect(find.text(l10n.uiRunOCR).hitTestable(), findsOneWidget);
        expect(find.text(l10n.uiExportPDF), findsOneWidget);
        final exportButton = find.ancestor(
          of: find.text(l10n.uiExportPDF),
          matching: find.byType(FilledButton),
        );
        expect(find.text(l10n.uiExportPDF).hitTestable(), findsOneWidget);

        final button = tester.widget<FilledButton>(exportButton);
        final expectedForeground = Theme.of(
          tester.element(exportButton),
        ).colorScheme.onPrimary;
        expect(
          button.style?.foregroundColor?.resolve(const <WidgetState>{}),
          expectedForeground,
        );
        expect(
          tester.getRect(find.text(l10n.cancel)).left,
          greaterThanOrEqualTo(0),
        );
        expect(tester.takeException(), isNull);

        await tester.tap(find.text(l10n.cancel));
        await tester.pumpAndSettle();
        expect(find.text('Responsive home'), findsOneWidget);
        expect(find.byType(ScanReviewPage), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
      }

      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    },
  );
}
