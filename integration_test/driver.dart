import 'dart:convert';
import 'dart:io';
import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  writeResponseOnFailure: true,
  responseDataCallback: (data) async {
    if (data == null) return;
    final root = Directory('/tmp/document-app-pdf-acceptance/android');
    await root.create(recursive: true);
    for (final name in ['native.pdf', 'source.docx', 'long.pdf']) {
      if (data[name] is String) {
        await File(
          '${root.path}/$name',
        ).writeAsBytes(base64Decode(data[name] as String));
      }
    }
    for (final key in [
      'metrics',
      'printServiceMetrics',
      'printPreviewMetrics',
      'e2ePrintMetrics',
    ]) {
      if (data[key] != null) {
        await File(
          '${root.path}/$key.json',
        ).writeAsString(jsonEncode(data[key]));
      }
    }
    const printImages = {
      'printAnnotationSourcePng': 'signed-source.png',
      'printAnnotationPreparedPng': 'signed-prepared.png',
      'printAnnotationRotatedPng': 'signed-rotated-prepared.png',
    };
    final printImageKeys = printImages.keys.where(
      (name) => data[name] is String,
    );
    if (printImageKeys.isNotEmpty) {
      final printRoot = Directory('docs/reports/artifacts/task_05_2');
      await printRoot.create(recursive: true);
      for (final key in printImageKeys) {
        await File(
          '${printRoot.path}/${printImages[key]}',
        ).writeAsBytes(base64Decode(data[key] as String));
      }
      if (data['printAnnotationPixelMetrics'] != null ||
          data['printAnnotationRotatedPixelMetrics'] != null) {
        final metrics = <String, dynamic>{
          if (data['printAnnotationPixelMetrics'] is Map)
            ...Map<String, dynamic>.from(
              data['printAnnotationPixelMetrics'] as Map,
            ),
          if (data['printAnnotationRotatedPixelMetrics'] != null)
            'rotated90': data['printAnnotationRotatedPixelMetrics'],
        };
        await File(
          '${printRoot.path}/print-pixel-metrics.json',
        ).writeAsString(jsonEncode(metrics));
      }
    }
    if (data['openMetrics'] != null) {
      await File('${root.path}/open-metrics.json').writeAsString(
        jsonEncode({
          'warmupMs': data['warmupMs'],
          'opens': data['openMetrics'],
        }),
      );
    }
  },
);
