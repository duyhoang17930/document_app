import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/navigation/app_router.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'tab offsets survive switching and child routes; root reselects scroll up',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final router = buildAppRouter();
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          theme: AppTheme.light(),
          routerConfig: router,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tools').last);
      await tester.pumpAndSettle();
      final toolsList = find.byKey(
        const PageStorageKey<String>('tools-root-scroll'),
      );
      await tester.drag(toolsList, const Offset(0, -460));
      await tester.pumpAndSettle();
      final toolsPosition = _position(tester, toolsList);
      final toolsOffset = toolsPosition.pixels;
      expect(toolsOffset, greaterThan(0));

      await tester.tap(find.text('Files').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tools').last);
      await tester.pumpAndSettle();
      expect(_position(tester, toolsList).pixels, closeTo(toolsOffset, 1));

      router.push('/tool-input');
      await tester.pumpAndSettle();
      router.pop();
      await tester.pumpAndSettle();
      expect(_position(tester, toolsList).pixels, closeTo(toolsOffset, 1));

      await tester.tap(find.text('Tools').last);
      await tester.pumpAndSettle();
      expect(_position(tester, toolsList).pixels, 0);

      await tester.tap(find.text('Templates').last);
      await tester.pumpAndSettle();
      final templatesList = find.byKey(
        const PageStorageKey<String>('templates-root-scroll'),
      );
      await tester.drag(templatesList, const Offset(0, -520));
      await tester.pumpAndSettle();
      final templatesOffset = _position(tester, templatesList).pixels;
      expect(templatesOffset, greaterThan(0));

      router.push('/templates/category/Career?kind=docx');
      await tester.pumpAndSettle();
      router.pop();
      await tester.pumpAndSettle();
      expect(
        _position(tester, templatesList).pixels,
        closeTo(templatesOffset, 1),
      );
      expect(tester.takeException(), isNull);
    },
  );
}

ScrollPosition _position(WidgetTester tester, Finder list) {
  final scrollable = find
      .descendant(of: list, matching: find.byType(Scrollable))
      .first;
  return tester.state<ScrollableState>(scrollable).position;
}
