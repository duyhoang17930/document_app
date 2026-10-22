import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:document_app/src/services/local_document_library.dart';

/// Helper to configure clean temporary storage and mock path provider for checklist tests.
void setupChecklistTestStorage() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  const channel = MethodChannel('plugins.flutter.io/path_provider');
  setUpAll(() async {
    root = await Directory.systemTemp.createTemp('checklist-test-library-');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async => root.path);
    await LocalDocumentLibrary.instance.initialize();
  });
  tearDownAll(() async {
    await LocalDocumentLibrary.instance.database.close();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });
}
