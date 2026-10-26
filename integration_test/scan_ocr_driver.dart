import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  responseDataCallback: (data) async {
    if (data == null) return;
    final root = Directory('docs/reports/artifacts/scan_ocr_benchmark');
    await root.create(recursive: true);
    final label = data['label'] is String ? data['label'] as String : 'current';
    await File(
      '${root.path}/$label-metrics.json',
    ).writeAsString(const JsonEncoder.withIndent('  ').convert(data));
    final groundTruth = data['fixtureGroundTruth'];
    if (groundTruth is Map) {
      await File(
        '${root.path}/fixture-ground-truth.json',
      ).writeAsString(const JsonEncoder.withIndent('  ').convert(groundTruth));
    }
  },
);
