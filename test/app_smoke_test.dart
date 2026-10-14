import 'package:document_app/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders the foundation shell', (tester) async {
    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Word Office'), findsOneWidget);
    expect(find.byTooltip('Create or import'), findsOneWidget);
  });
}
