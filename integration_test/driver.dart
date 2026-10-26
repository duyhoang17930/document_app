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
