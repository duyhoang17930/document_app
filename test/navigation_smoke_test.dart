import 'package:document_app/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('navigates across the primary shell and settings', (
    tester,
  ) async {
    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Files').last);
    await tester.pumpAndSettle();
    expect(
      find.text('This workspace is ready for the next feature phase.'),
      findsOneWidget,
    );

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(
      find.text('Personalize the workspace and privacy choices.'),
      findsOneWidget,
    );
    expect(find.text('Language'), findsOneWidget);
  });
}
