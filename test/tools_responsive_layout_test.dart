import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/screens/app_pages.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const cases = <({double width, double height, double textScale})>[
    (width: 320, height: 640, textScale: 1),
    (width: 360, height: 800, textScale: 1),
    (width: 800, height: 360, textScale: 1),
    (width: 360, height: 800, textScale: 2),
  ];

  for (final screen in cases) {
    testWidgets(
      'Tools groups fit ${screen.width}x${screen.height} at text ${screen.textScale}',
      (tester) async {
        tester.view.physicalSize = Size(screen.width, screen.height);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = screen.textScale;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: const ToolsPage(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Conversion'), findsOneWidget);
        expect(find.text('Word to PDF'), findsOneWidget);
        expect(find.text('PDF to image'), findsOneWidget);
        expect(tester.takeException(), isNull);

        if (screen.width == 360 && screen.textScale == 1) {
          final conversionCard = find
              .ancestor(
                of: find.text('Conversion'),
                matching: find.byType(AppLowerPerimeterBorder),
              )
              .first;
          expect(tester.getSize(conversionCard).height, lessThan(275));
        }
      },
    );
  }
}
