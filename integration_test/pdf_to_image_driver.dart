import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  responseDataCallback: (data) async {
    if (data == null) return;
    final root = Directory('docs/reports/artifacts/pdf_to_image_fix_benchmark');
    await root.create(recursive: true);
    final fixture = data['fixture.pdf'];
    if (fixture is String) {
      await File(
        '${root.path}/quality-fixture.pdf',
      ).writeAsBytes(base64Decode(fixture));
    }
    final outputs = data['qualityOutputs'];
    if (outputs is Map) {
      for (final entry in outputs.entries) {
        if (entry.key is String && entry.value is String) {
          await File(
            '${root.path}/${entry.key}',
          ).writeAsBytes(base64Decode(entry.value as String));
        }
      }
    }
    await File('${root.path}/metrics.json').writeAsString(
      const JsonEncoder.withIndent('  ').convert({
        'qualityPageMetrics': data['qualityPageMetrics'],
        'memoryMetrics': data['memoryMetrics'],
        'note': data['note'],
      }),
    );
  },
);
