import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  responseDataCallback: (data) async {
    if (data == null) return;
    final root = Directory('docs/reports/artifacts/images_to_pdf_benchmark');
    await root.create(recursive: true);
    await File(
      '${root.path}/android_profile_metrics.json',
    ).writeAsString(const JsonEncoder.withIndent('  ').convert(data));
  },
);
