import 'package:document_app/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('latest announcement replaces the previous one', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (builderContext) {
              context = builderContext;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    AppAnnouncementBar.show(context, message: 'First result');
    await tester.pump();
    AppAnnouncementBar.show(context, message: 'Second result');
    await tester.pumpAndSettle();

    expect(find.text('First result'), findsNothing);
    expect(find.text('Second result'), findsOneWidget);
  });

  testWidgets('announcement keeps long feedback readable', (tester) async {
    late BuildContext context;
    const message =
        'The action could not be completed. Check the document and try again.';
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark(),
        home: Scaffold(
          body: Builder(
            builder: (builderContext) {
              context = builderContext;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    AppAnnouncementBar.show(context, message: message);
    await tester.pumpAndSettle();

    expect(find.text(message), findsOneWidget);
  });
}
