import 'package:document_app/main.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';

void main() {
  testWidgets('renders the foundation shell', (tester) async {
    await tester.binding.setSurfaceSize(const Size(374.2, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MainApp());
    await tester.pumpAndSettle();

    expect(find.text('Home'), findsOneWidget);
    expect(find.text('DocumentApp'), findsOneWidget);
    expect(find.byTooltip('Create or import'), findsOneWidget);
  });
}
