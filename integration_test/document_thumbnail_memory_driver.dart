import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  responseDataCallback: (data) async {
    if (data == null) return;
    final label = data['label'] is String ? data['label'] as String : 'unknown';
    final directory = Directory('docs/reports/artifacts/thumbnail_memory');
    await directory.create(recursive: true);
    await File(
      '${directory.path}/android_profile_$label.json',
    ).writeAsString(const JsonEncoder.withIndent('  ').convert(data));
  },
);
