import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Android snaps the visible keyboard to its hidden state', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: SafeArea(child: TextField())),
      ),
    );
    await tester.tap(find.byType(TextField));
    final showDeadline = DateTime.now().add(const Duration(seconds: 5));
    while (tester.view.viewInsets.bottom == 0 &&
        DateTime.now().isBefore(showDeadline)) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(tester.view.viewInsets.bottom, greaterThan(0));
    await tester.pump(const Duration(milliseconds: 500));

    final watch = Stopwatch()..start();
    final hidden = await const MethodChannel(
      'document_app/word_keyboard',
    ).invokeMethod<bool>('hideImmediately');
    expect(hidden, isTrue, reason: 'Native IME control must succeed on device');
    FocusManager.instance.primaryFocus?.unfocus();
    await SystemChannels.textInput.invokeMethod<void>('TextInput.hide');
    final hideDeadline = DateTime.now().add(const Duration(seconds: 2));
    while (tester.view.viewInsets.bottom > 0 &&
        DateTime.now().isBefore(hideDeadline)) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(tester.view.viewInsets.bottom, 0);
    debugPrint(
      'Native keyboard snap and inset update: ${watch.elapsedMilliseconds}ms',
    );
  });
}
