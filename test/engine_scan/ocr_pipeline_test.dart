import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:pdf/widgets.dart' as pdf;

import 'package:document_app/engines/scan/engine_scan.dart';

void main() {
  late Directory temporaryDirectory;
  late Uint8List pageBytes;

  setUp(() async {
    temporaryDirectory = await Directory.systemTemp.createTemp(
      'ocr-pipeline-test-',
    );
    final page = image.Image(width: 40, height: 20)
      ..clear(image.ColorRgb8(255, 255, 255));
    pageBytes = Uint8List.fromList(image.encodePng(page));
  });

  tearDown(() async {
    if (await temporaryDirectory.exists()) {
      await temporaryDirectory.delete(recursive: true);
    }
  });

  test(
    'English is the default OCR language and temp input is removed',
    () async {
      final backend = _FakeBackend(text: 'English result');
      final result =
          await OfflineOcrService(
            backend: backend,
            temporaryDirectory: temporaryDirectory,
          ).recognizeImages([
            OcrImagePage(bytes: pageBytes, name: 'page.png', pageIndex: 7),
          ]);

      expect(backend.languages, ['eng']);
      expect(result.single.pageIndex, 7);
      expect(result.single.imageWidth, 40);
      expect(result.single.imageHeight, 20);
      expect(result.single.hasTextGeometry, isFalse);
      expect(await temporaryDirectory.list().toList(), isEmpty);
    },
  );

  test('cancellation never publishes a partial result', () async {
    var cancelled = false;
    final service = OfflineOcrService(
      backend: _FakeBackend(text: 'Page'),
      temporaryDirectory: temporaryDirectory,
    );

    await expectLater(
      service.recognizeImages(
        [
          OcrImagePage(bytes: pageBytes, name: 'one.png', pageIndex: 0),
          OcrImagePage(bytes: pageBytes, name: 'two.png', pageIndex: 1),
        ],
        onProgress: (_, _) => cancelled = true,
        isCancelled: () => cancelled,
      ),
      throwsA(isA<OcrCancelled>()),
    );
    expect(await temporaryDirectory.list().toList(), isEmpty);
  });

  test('hOCR retains confidence and only accepts in-image geometry', () async {
    const hocr = '''
<html><body><span class="ocr_line" title="bbox 2 3 20 12">
<span class="ocrx_word" title="bbox 2 3 9 12; x_wconf 91">Hello</span>
</span></body></html>
''';
    final result =
        await OfflineOcrService(
          backend: _HocrBackend(hocr),
          temporaryDirectory: temporaryDirectory,
        ).recognizeImages([
          OcrImagePage(bytes: pageBytes, name: 'hocr.png', pageIndex: 0),
        ]);

    expect(result.single.text, 'Hello');
    expect(result.single.lines.single.confidence, 91);
    expect(result.single.hasUsableTextGeometry, isTrue);
    expect(result.single.canCreateSearchablePdf, isTrue);
  });

  test(
    'born-digital PDF text is extracted without rasterizing pages',
    () async {
      final source = pdf.Document()
        ..addPage(
          pdf.Page(build: (_) => pdf.Text('Born digital invoice 2048')),
        );
      final bytes = Uint8List.fromList(await source.save());

      final extracted = await OfflineOcrService(
        backend: _FakeBackend(text: 'unused'),
        temporaryDirectory: temporaryDirectory,
      ).extractEmbeddedPdfText(bytes);

      expect(extracted, isNotNull);
      expect(extracted!.pages, hasLength(1));
      expect(
        extracted.pages.single.text.replaceAll(RegExp(r'\s+'), ' '),
        contains('Born digital'),
      );
    },
  );

  test('native timeout returns while deferring temp cleanup safely', () async {
    final pending = Completer<String>();
    final service = OfflineOcrService(
      backend: _PendingBackend(pending.future),
      temporaryDirectory: temporaryDirectory,
      recognitionTimeout: const Duration(milliseconds: 10),
    );

    await expectLater(
      service.recognizeImages([
        OcrImagePage(bytes: pageBytes, name: 'timeout.png', pageIndex: 0),
      ]),
      throwsA(
        isA<OcrFailure>().having(
          (failure) => failure.message,
          'message',
          contains('timed out'),
        ),
      ),
    );
    expect(await temporaryDirectory.list().toList(), isNotEmpty);

    pending.complete('Finished after timeout');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(await temporaryDirectory.list().toList(), isEmpty);
  });
}

final class _FakeBackend implements OcrBackend {
  _FakeBackend({required this.text});

  final String text;
  final List<String> languages = [];

  @override
  bool get supportsHocr => false;

  @override
  Future<String> recognize(
    String path,
    String language, {
    required bool hocr,
    bool Function()? isCancelled,
  }) async {
    languages.add(language);
    return text;
  }
}

final class _PendingBackend implements OcrBackend {
  const _PendingBackend(this.result);

  final Future<String> result;

  @override
  bool get supportsHocr => false;

  @override
  Future<String> recognize(
    String path,
    String language, {
    required bool hocr,
    bool Function()? isCancelled,
  }) => result;
}

final class _HocrBackend implements OcrBackend {
  const _HocrBackend(this.hocr);

  final String hocr;

  @override
  bool get supportsHocr => true;

  @override
  Future<String> recognize(
    String path,
    String language, {
    required bool hocr,
    bool Function()? isCancelled,
  }) async => hocr ? this.hocr : 'Hello';
}
