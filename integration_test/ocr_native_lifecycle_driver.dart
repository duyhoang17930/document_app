import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  responseDataCallback: (data) async {
    if (data == null) return;
    final directory = Directory('docs/reports/artifacts/task_05_13b');
    await directory.create(recursive: true);
    final label = data['label'] is String
        ? data['label'] as String
        : 'task_05_13b_unknown';
    await File('${directory.path}/$label.json').writeAsString(
      const JsonEncoder.withIndent('  ').convert(data),
      flush: true,
    );
  },
);
