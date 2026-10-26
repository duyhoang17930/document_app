import 'package:document_app/design_system/design_system.dart';
import 'package:document_app/src/l10n/app_localizations.dart';
import 'package:document_app/src/screens/app_pages.dart';
import 'package:document_app/src/services/local_document_library.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Home refreshes after a successful local save', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: HomePage()),
        ),
      ),
    );
    for (var index = 0; index < 20; index++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    final library = LocalDocumentLibrary.instance;
    final service = await library.initialize();
    expect(service, isNotNull);
    final name =
        'Runtime refresh ${DateTime.now().microsecondsSinceEpoch}.docx';
    final item = await service!.importBytes(bytes: const [1, 2, 3], name: name);
    try {
      await library.repository.save(item);
      for (var index = 0; index < 30; index++) {
        await tester.pump(const Duration(milliseconds: 100));
        if (find.text(name).evaluate().isNotEmpty) break;
      }
      expect(find.text(name), findsOneWidget);
    } finally {
      await service.delete(item);
      await library.repository.delete(item.id);
    }
  });
}
