import 'dart:convert';
import 'dart:io';

import 'package:document_app/core/document_app_core.dart';
import 'package:document_app/engines/pdf/engine_pdf.dart';
import 'package:document_app/src/services/offline_document_tool_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as raster;
import 'package:integration_test/integration_test.dart';
import 'package:pdf/pdf.dart' as pdf_core;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdf_document/pdf_document.dart' as document_pdf;
import 'package:pdfrx/pdfrx.dart';

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('production PDF to image quality, safety and memory gates', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final root = await Directory.systemTemp.createTemp('pdf-image-e2e-');
      final staging = Directory('${root.path}${Platform.pathSeparator}staging');
      await staging.create();
      final service = OfflineDocumentToolService(
        pdfImageTemporaryDirectory: staging,
        fileService: SandboxFileService(root: root),
      );
      try {
        final sourceBytes = await _qualityFixture();
        final source = await _file(root, 'quality.pdf', sourceBytes);
        final dimensions = await _pageDimensions(source);
        final pageMetrics = <PdfImagePageMetrics>[];
        final batch = await service.pdfToImageFiles(
          source,
          onPageMetrics: pageMetrics.add,
        );
        final qualityOutputs = <String, String>{};
        try {
          expect(batch.pages, hasLength(6));
          expect(
            batch.pages.map((page) => page.pageNumber),
            orderedEquals([1, 2, 3, 4, 5, 6]),
          );
          for (var index = 0; index < batch.pages.length; index++) {
            final page = batch.pages[index];
            final expected = pdfImagePixelSize(
              pageWidthPoints: dimensions[index].$1,
              pageHeightPoints: dimensions[index].$2,
              options: const PdfImageExportOptions(),
            );
            final bytes = await page.file.readAsBytes();
            final image = raster.decodePng(bytes);
            expect(image, isNotNull, reason: 'page ${index + 1} PNG');
            expect(image!.width, expected.width);
            expect(image.height, expected.height);
            expect(page.width, expected.width);
            expect(page.height, expected.height);
            expect(
              image.width / image.height,
              closeTo(dimensions[index].$1 / dimensions[index].$2, 0.001),
            );
            qualityOutputs['page-${index + 1}-200dpi.png'] = base64Encode(
              bytes,
            );
          }

          final first = raster.decodePng(
            await batch.pages.first.file.readAsBytes(),
          )!;
          expect(_countRedPixels(first), greaterThan(100));
          final transparent = raster.decodePng(
            await batch.pages.last.file.readAsBytes(),
          )!;
          final corner = transparent.getPixel(4, 4);
          expect(corner.r, greaterThan(245));
          expect(corner.g, greaterThan(245));
          expect(corner.b, greaterThan(245));
          expect(corner.a, 255);

          final stagedDirectory = batch.pages.first.file.parent;
          expect(await stagedDirectory.exists(), isTrue);
          await batch.dispose();
          expect(await stagedDirectory.exists(), isFalse);
        } finally {
          await batch.dispose();
        }
        expect(await File(_path(source)).readAsBytes(), sourceBytes);

        final lockedBytes = await service.lockPdfBytes(
          sourceBytes,
          userPassword: 'valid-password',
        );
        final locked = await _file(root, 'quality-locked.pdf', lockedBytes);
        final lockedBatch = await service.pdfToImageFiles(
          locked,
          password: 'valid-password',
          options: const PdfImageExportOptions(dpi: 150),
        );
        expect(lockedBatch.pages, hasLength(6));
        await lockedBatch.dispose();
        await expectLater(
          service.pdfToImageFiles(locked, password: 'wrong-password'),
          throwsA(anything),
        );

        final beforeFailure = await _stagingEntries(staging);
        final corrupt = await _file(root, 'corrupt.pdf', [1, 2, 3, 4]);
        await expectLater(service.pdfToImageFiles(corrupt), throwsA(anything));
        expect(await _stagingEntries(staging), beforeFailure);

        var cancel = false;
        await expectLater(
          service.pdfToImageFiles(
            source,
            isCancelled: () => cancel,
            onProgress: (completed, total) {
              if (completed == 1) cancel = true;
            },
          ),
          throwsA(isA<PdfToolCancelled>()),
        );
        expect(await _stagingEntries(staging), beforeFailure);

        cancel = false;
        final retry = await service.pdfToImageFiles(source);
        expect(retry.pages, hasLength(6));
        await retry.dispose();

        final huge = await _file(root, 'huge.pdf', await _hugePageFixture());
        await expectLater(
          service.pdfToImageFiles(huge),
          throwsA(isA<PdfToolFailure>()),
        );
        expect(await _stagingEntries(staging), beforeFailure);

        final memoryMetrics = <Map<String, Object>>[];
        for (final dpi in [150, 200, 300]) {
          for (final pageCount in [1, 10, 50]) {
            final fixture = await _memoryFixture(pageCount);
            final item = await _file(
              root,
              'memory-$dpi-$pageCount.pdf',
              fixture,
            );
            final samples = <PdfImagePageMetrics>[];
            final watch = Stopwatch()..start();
            final output = await service.pdfToImageFiles(
              item,
              options: PdfImageExportOptions(
                dpi: dpi,
                maxTotalPixels: 500000000,
              ),
              onPageMetrics: samples.add,
            );
            final elapsed = watch.elapsedMilliseconds;
            final outputBytes = output.pages.fold<int>(
              0,
              (sum, page) => sum + page.sizeBytes,
            );
            final baselineRss = samples.first.rssBefore;
            final observedPeakRss = samples
                .expand(
                  (sample) => [
                    sample.rssBefore,
                    sample.rssAfterRender,
                    sample.rssAfterEncode,
                    sample.rssAfterWrite,
                  ],
                )
                .reduce((left, right) => left > right ? left : right);
            memoryMetrics.add({
              'dpi': dpi,
              'pages': pageCount,
              'elapsedMs': elapsed,
              'renderMs': samples.fold<int>(
                0,
                (sum, sample) => sum + sample.renderMilliseconds,
              ),
              'encodeMs': samples.fold<int>(
                0,
                (sum, sample) => sum + sample.encodeMilliseconds,
              ),
              'writeMs': samples.fold<int>(
                0,
                (sum, sample) => sum + sample.writeMilliseconds,
              ),
              'observedRssDelta': observedPeakRss - baselineRss,
              'outputBytes': outputBytes,
              'firstWidth': output.pages.first.width,
              'firstHeight': output.pages.first.height,
            });
            expect(output.pages, hasLength(pageCount));
            await output.dispose();
          }
        }

        binding.reportData = {
          'fixture.pdf': base64Encode(sourceBytes),
          'qualityOutputs': qualityOutputs,
          'qualityPageMetrics': [
            for (final metric in pageMetrics) _metricMap(metric),
          ],
          'memoryMetrics': memoryMetrics,
          'note':
              'RSS values are point samples after pipeline phases, not profiler peak RSS. Wall times are single profile-mode samples.',
        };
      } finally {
        if (await root.exists()) await root.delete(recursive: true);
      }
    });
  }, timeout: const Timeout(Duration(minutes: 12)));
}

Future<Uint8List> _qualityFixture() async {
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
  );
  final embedded = raster.Image(width: 160, height: 80);
  for (var y = 0; y < embedded.height; y++) {
    for (var x = 0; x < embedded.width; x++) {
      embedded.setPixelRgba(x, y, x, y * 3, (x + y) % 256, 255);
    }
  }
  final image = pw.MemoryImage(Uint8List.fromList(raster.encodePng(embedded)));
  final document = pw.Document(
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );
  final formats = [
    pdf_core.PdfPageFormat.a4,
    pdf_core.PdfPageFormat.a4.landscape,
    pdf_core.PdfPageFormat.a4,
    pdf_core.PdfPageFormat.a4,
    pdf_core.PdfPageFormat.a4,
  ];
  final colors = [
    pdf_core.PdfColor.fromHex('#FFF1F1'),
    pdf_core.PdfColor.fromHex('#F1FFF1'),
    pdf_core.PdfColor.fromHex('#F1F1FF'),
    pdf_core.PdfColor.fromHex('#FFFBE6'),
    pdf_core.PdfColor.fromHex('#F8EFFF'),
  ];
  for (var index = 0; index < formats.length; index++) {
    final format = formats[index];
    document.addPage(
      pw.Page(
        pageFormat: format,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Container(
          width: format.width,
          height: format.height,
          color: colors[index],
          padding: const pw.EdgeInsets.all(30),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'PAGE ${index + 1} — PDF TO IMAGE',
                style: pw.TextStyle(font: bold, fontSize: 20),
              ),
              pw.Text(
                'Tiếng Việt: Đặng Thị Ánh — chữ nhỏ kiểm tra độ sắc nét 6 pt.',
                style: pw.TextStyle(font: regular, fontSize: 6),
              ),
              pw.SizedBox(height: 12),
              pw.Table(
                border: pw.TableBorder.all(width: 0.35),
                children: [
                  for (var row = 0; row < 6; row++)
                    pw.TableRow(
                      children: [
                        for (var column = 0; column < 4; column++)
                          pw.Padding(
                            padding: const pw.EdgeInsets.all(3),
                            child: pw.Text(
                              'R${row + 1}C${column + 1}',
                              style: pw.TextStyle(font: regular, fontSize: 7),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
              pw.SizedBox(height: 12),
              pw.Image(image, width: 160, height: 80),
              pw.SizedBox(height: 12),
              pw.CustomPaint(
                size: const pdf_core.PdfPoint(300, 50),
                painter: (canvas, size) {
                  for (var line = 0; line < 12; line++) {
                    canvas
                      ..setStrokeColor(
                        line.isEven
                            ? pdf_core.PdfColors.red
                            : pdf_core.PdfColors.blue,
                      )
                      ..setLineWidth(0.2 + line * 0.05)
                      ..moveTo(0, line * 4)
                      ..lineTo(size.x, size.y - line * 3.5)
                      ..strokePath();
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
  document.addPage(
    pw.Page(
      pageFormat: pdf_core.PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Center(
        child: pw.Text(
          'TRANSPARENT PAGE',
          style: pw.TextStyle(font: bold, fontSize: 18),
        ),
      ),
    ),
  );
  final original = await document.save();
  final annotation = PdfEditingMutationAdapter(original)
    ..addStamp(
      'ANNOTATION',
      pageIndex: 0,
      rect: const document_pdf.PdfRect(300, 740, 550, 800),
    );
  final parsed = document_pdf.PdfDocument.open(annotation.bytes);
  final editor = document_pdf.PdfEditor(parsed)
    ..rotatePages([2], 90)
    ..rotatePages([3], 180)
    ..rotatePages([4], 270);
  return editor.save();
}

Future<Uint8List> _memoryFixture(int pages) async {
  final document = pw.Document();
  for (var index = 0; index < pages; index++) {
    document.addPage(
      pw.Page(
        pageFormat: pdf_core.PdfPageFormat.a4,
        build: (_) => pw.Center(child: pw.Text('MEMORY PAGE ${index + 1}')),
      ),
    );
  }
  return document.save();
}

Future<Uint8List> _hugePageFixture() async {
  final document = pw.Document();
  document.addPage(
    pw.Page(
      pageFormat: const pdf_core.PdfPageFormat(4000, 4000),
      build: (_) => pw.Text('LARGE PAGE'),
    ),
  );
  return document.save();
}

Future<FileItem> _file(Directory root, String name, List<int> bytes) async {
  final file = File('${root.path}${Platform.pathSeparator}$name');
  await file.writeAsBytes(bytes, flush: true);
  return FileItem(
    id: file.path,
    name: name,
    type: DocumentFileType.fromFileName(name),
    location: SandboxLocation(file.path),
    sizeBytes: bytes.length,
    modifiedAt: DateTime.now(),
  );
}

String _path(FileItem item) => (item.location as SandboxLocation).path;

Future<List<String>> _stagingEntries(Directory staging) async =>
    (await staging.list().map((entry) => entry.path).toList())..sort();

Future<List<(double, double)>> _pageDimensions(FileItem item) async {
  final document = await PdfDocument.openFile(_path(item));
  try {
    return [for (final page in document.pages) (page.width, page.height)];
  } finally {
    await document.dispose();
  }
}

int _countRedPixels(raster.Image image) {
  var count = 0;
  for (var y = 0; y < image.height; y += 4) {
    for (var x = 0; x < image.width; x += 4) {
      final pixel = image.getPixel(x, y);
      if (pixel.r > 180 && pixel.g < 100 && pixel.b < 100) count++;
    }
  }
  return count;
}

Map<String, Object> _metricMap(PdfImagePageMetrics metric) => {
  'page': metric.pageNumber,
  'width': metric.width,
  'height': metric.height,
  'renderMs': metric.renderMilliseconds,
  'encodeMs': metric.encodeMilliseconds,
  'writeMs': metric.writeMilliseconds,
  'rssBefore': metric.rssBefore,
  'rssAfterRender': metric.rssAfterRender,
  'rssAfterEncode': metric.rssAfterEncode,
  'rssAfterWrite': metric.rssAfterWrite,
};
