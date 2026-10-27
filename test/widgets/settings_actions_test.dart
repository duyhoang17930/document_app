import 'package:document_app/main.dart';
import 'package:document_app/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/word_test_helpers.dart';

void main() {
  configureWordTestStorage();
  testWidgets('all four Settings actions work through the app router', (
    tester,
  ) async {
    final launches = <String>[];
    var launchSucceeds = true;
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      if (call.method == 'launch') {
        launches.add((call.arguments as Map)['url'] as String);
        return launchSucceeds;
      }
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(const MainApp());
    await pumpUntilFound(tester, find.byType(FloatingActionButton));
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    Future<void> open(String label) async {
      await tester.scrollUntilVisible(
        find.text(label),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text(label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }

    await open('Help & Support');
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('maixuantruongcvdev@gmail.com'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await open('Privacy policy');
    await open('Terms of use');
    expect(launches, [
      'https://mxtapp.website/privacy-policy.html',
      'https://mxtapp.website/terms-of-use.html',
    ]);
    await open('Open-source licenses');
    expect(find.byType(LicensePage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    // A missing browser must produce a recoverable dialog, not an exception.
    launchSucceeds = false;
    await open('Privacy policy');
    expect(find.byType(AppDialog), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 100)),
    );
  });
}
