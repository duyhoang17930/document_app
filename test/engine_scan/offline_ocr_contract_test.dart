import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

import 'package:document_app/engines/scan/engine_scan.dart';

void main() {
  test('bundled OCR models and configuration are present', () async {
    final config =
        jsonDecode(await File('assets/tessdata_config.json').readAsString())
            as Map<String, dynamic>;
    expect(
      config['files'],
      containsAll(<String>['eng.traineddata', 'vie.traineddata']),
    );
    for (final name in <String>['eng.traineddata', 'vie.traineddata']) {
      expect(await File('assets/tessdata/$name').length(), greaterThan(1024));
    }
  });

  test('unsupported desktop OCR reports a useful failure', () async {
    const service = OfflineOcrService();
    if (service.isSupported) return;

    expect(
      () => service.recognizeImages([
        OcrImagePage(
          bytes: Uint8List.fromList(<int>[0, 1, 2]),
          name: 'invalid.png',
          pageIndex: 0,
        ),
      ]),
      throwsA(
        isA<OcrFailure>().having(
          (failure) => failure.message,
          'message',
          contains('Android and iOS'),
        ),
      ),
    );
  });
}
