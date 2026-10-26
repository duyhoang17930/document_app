import 'dart:io';

import 'package:document_app/engines/scan/engine_scan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('converts an empty scan selection into a PDF stream', () async {
    final bytes = await const DefaultImageToPdfService().convert(const []);

    expect(bytes.length, greaterThan(100));
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });

  test('normalizes scan pages with stable ordering', () {
    const page = ScanPage(path: '/tmp/page-1.jpg', index: 0);

    expect(page.index, 0);
    expect(page.path, '/tmp/page-1.jpg');
  });

  test('scan cleanup deletes only an owned direct child of temp', () async {
    final root = await Directory.systemTemp.createTemp('scan-cleanup-test-');
    addTearDown(() async {
      if (await root.exists()) await root.delete(recursive: true);
    });
    final temp = await Directory('${root.path}/temp').create();
    final owned = await Directory(
      '${temp.path}/document-app-scan-owned',
    ).create();
    final external = await Directory(
      '${root.path}/document-app-scan-external',
    ).create();

    await CunningScannerService.disposePages([
      ScanPage(
        path: '${owned.path}/page.jpg',
        index: 0,
        ownerDirectory: owned.path,
      ),
      ScanPage(
        path: '${external.path}/important.jpg',
        index: 1,
        ownerDirectory: external.path,
      ),
    ], temporaryDirectory: temp);

    expect(await owned.exists(), isFalse);
    expect(await external.exists(), isTrue);
  });
}
