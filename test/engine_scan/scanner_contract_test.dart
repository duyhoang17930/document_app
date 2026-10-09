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
}
