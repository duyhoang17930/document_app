import 'package:document_app/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders the foundation shell', (tester) async {
    await tester.pumpWidget(const MainApp());

    expect(find.text('DocumentApp'), findsOneWidget);
    expect(find.textContaining('Core foundation ready'), findsOneWidget);
  });
}
