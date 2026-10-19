import 'dart:convert';
import 'dart:io';
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  responseDataCallback: (data) async {
    if (data == null) return;
    final root = Directory('/tmp/docx-preservation-android');
    await root.create(recursive: true);
    await File('${root.path}/results.json').writeAsString(jsonEncode(data));
  },
);
