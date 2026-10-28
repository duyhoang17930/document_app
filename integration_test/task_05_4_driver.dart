import 'dart:convert';
import 'dart:io';

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  responseDataCallback: (data) async {
    if (data == null) return;
    final root = Directory('docs/reports/artifacts/task_05_4');
    await root.create(recursive: true);
    final metrics = data['signatureAspectRotationMetrics'];
    if (metrics != null) {
      await File(
        '${root.path}/android_rotation_metrics.json',
      ).writeAsString(const JsonEncoder.withIndent('  ').convert(metrics));
    }
    final screenshots = data['signatureAspectRotationPngs'];
    if (screenshots is Map) {
      for (final entry in screenshots.entries) {
        final name = entry.key.toString().replaceAll(
          RegExp(r'[^a-zA-Z0-9_-]'),
          '_',
        );
        await File(
          '${root.path}/$name.png',
        ).writeAsBytes(base64Decode(entry.value as String));
      }
    }
  },
);
