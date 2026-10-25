import 'package:document_app/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('editor motion durations stay within the intended range', () {
    expect(AppMotion.editorEnter, const Duration(milliseconds: 280));
    expect(AppMotion.editorExit, const Duration(milliseconds: 220));
    expect(AppMotion.editorReveal, const Duration(milliseconds: 140));
  });

  testWidgets('editor motion honors Reduce Motion', (tester) async {
    var duration = AppMotion.editorEnter;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: Builder(
            builder: (context) {
              duration = AppMotion.resolve(context, AppMotion.editorEnter);
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    expect(duration, Duration.zero);
  });

  testWidgets('editor loading veil reveals ready content and releases taps', (
    tester,
  ) async {
    var loading = true;
    late StateSetter update;
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: StatefulBuilder(
          builder: (context, setState) {
            update = setState;
            return DocumentLoadingOverlay(
              loading: loading,
              backgroundColor: Colors.white,
              child: loading
                  ? const SizedBox.expand()
                  : Center(
                      child: FilledButton(
                        onPressed: () => taps++,
                        child: const Text('Ready'),
                      ),
                    ),
            );
          },
        ),
      ),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    update(() => loading = false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(find.text('Ready'), findsOneWidget);
    await tester.tap(find.text('Ready'));
    expect(taps, 1);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
