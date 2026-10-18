import 'package:document_app/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TextInputDialog', () {
    testWidgets('submits trimmed text and closes cleanly without disposal errors', (tester) async {
      String? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await TextInputDialog.show(
                    context,
                    title: 'Rename file',
                    initialText: 'Old name',
                    confirmLabel: 'Save',
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      expect(find.text('Rename file'), findsOneWidget);
      expect(find.text('Old name'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '  New name  ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(result, 'New name');
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('cancels and returns null without error', (tester) async {
      String? result = 'initial';

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await TextInputDialog.show(
                    context,
                    title: 'Rename file',
                    cancelLabel: 'Cancel',
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();

      expect(result, isNull);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('supports password mode without trimming spaces', (tester) async {
      String? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () async {
                  result = await TextInputDialog.show(
                    context,
                    title: 'Enter PDF password',
                    obscureText: true,
                    confirmLabel: 'Unlock',
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), ' secret ');
      await tester.tap(find.text('Unlock'));
      await tester.pumpAndSettle();

      expect(result, ' secret ');
      expect(find.byType(AlertDialog), findsNothing);
    });
  });
}

