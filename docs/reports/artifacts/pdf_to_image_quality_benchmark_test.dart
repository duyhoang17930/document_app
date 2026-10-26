import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:document_app/engines/pdf/engine_pdf.dart';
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

  testWidgets('benchmark PDF to image quality at independent DPIs', (
    tester,
  ) async {
    final fixture = await _buildFixture();
    final edited = PdfEditingMutationAdapter(fixture)
      ..addStamp(
        'ANNOTATION',
        pageIndex: 0,
        rect: const document_pdf.PdfRect(320, 760, 545, 800),
      );
    final source = edited.bytes;
    final document = await PdfDocument.openData(source);
    final outputs = <String, String>{};
    final metrics = <Map<String, Object>>[];
    try {
      final portrait = document.pages[0];
      for (final dpi in const [72, 150, 200, 300]) {
        final result = await _renderAtDpi(portrait, dpi);
        final name = 'portrait-${dpi}dpi.png';
        outputs[name] = base64Encode(result.bytes);
        metrics.add(result.metric(name: name, page: 'portrait'));
      }

      final production = await _renderProduction(portrait);
      const productionName = 'portrait-current-fullwidth-3000.png';
      outputs[productionName] = base64Encode(production.bytes);
      metrics.add(
        production.metric(name: productionName, page: 'portrait-current'),
      );

      final landscape = await _renderAtDpi(document.pages[1], 300);
      const landscapeName = 'landscape-300dpi.png';
      outputs[landscapeName] = base64Encode(landscape.bytes);
      metrics.add(landscape.metric(name: landscapeName, page: 'landscape'));
    } finally {
      await document.dispose();
    }

    binding.reportData = {
      'fixture.pdf': base64Encode(source),
      'outputs': outputs,
      'metrics': metrics,
      'note': 'RSS values are point samples, not a true peak-memory trace.',
    };
  }, timeout: const Timeout(Duration(minutes: 4)));
}

Future<Uint8List> _buildFixture() async {
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
  );
  final embedded = raster.Image(width: 240, height: 120);
  for (var y = 0; y < embedded.height; y++) {
    for (var x = 0; x < embedded.width; x++) {
      embedded.setPixelRgba(
        x,
        y,
        x * 255 ~/ embedded.width,
        y * 255 ~/ embedded.height,
        (x + y).isEven ? 220 : 80,
        255,
      );
    }
  }
  final image = pw.MemoryImage(Uint8List.fromList(raster.encodePng(embedded)));
  final document = pw.Document(
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );

  pw.Widget pageBody(String title) => pw.Padding(
    padding: const pw.EdgeInsets.all(28),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(title, style: pw.TextStyle(font: bold, fontSize: 19)),
        pw.SizedBox(height: 8),
        pw.Text(
          'Tiếng Việt: Đặng Thị Ánh — chữ nhỏ kiểm tra độ sắc nét 6 pt.',
          style: pw.TextStyle(font: regular, fontSize: 6),
        ),
        pw.Text(
          'The quick brown fox 0123456789 — vector text and fine lines.',
          style: pw.TextStyle(font: regular, fontSize: 8),
        ),
        pw.SizedBox(height: 10),
        pw.Table(
          border: pw.TableBorder.all(
            width: 0.35,
            color: pdf_core.PdfColors.black,
          ),
          children: [
            for (var row = 0; row < 7; row++)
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
        pw.Container(
          width: 260,
          height: 70,
          color: pdf_core.PdfColor(0.1, 0.5, 0.9, 0.35),
          child: pw.Center(
            child: pw.Text(
              'TRANSPARENCY 35%',
              style: pw.TextStyle(font: bold, fontSize: 11),
            ),
          ),
        ),
        pw.SizedBox(height: 12),
        pw.Image(image, width: 240, height: 120),
        pw.SizedBox(height: 12),
        pw.CustomPaint(
          size: const pdf_core.PdfPoint(300, 55),
          painter: (canvas, size) {
            for (var i = 0; i < 12; i++) {
              canvas
                ..setStrokeColor(
                  i.isEven ? pdf_core.PdfColors.red : pdf_core.PdfColors.blue,
                )
                ..setLineWidth(0.2 + i * 0.08)
                ..moveTo(0, i * 4.5)
                ..lineTo(size.x, size.y - i * 4.0)
                ..strokePath();
            }
          },
        ),
      ],
    ),
  );

  document.addPage(
    pw.Page(
      pageFormat: pdf_core.PdfPageFormat.a4,
      margin: pw.EdgeInsets.zero,
      build: (_) => pageBody('A4 PORTRAIT — PDF TO IMAGE QUALITY'),
    ),
  );
  document.addPage(
    pw.Page(
      pageFormat: pdf_core.PdfPageFormat.a4.landscape,
      margin: pw.EdgeInsets.zero,
      build: (_) => pageBody('A4 LANDSCAPE — PDF TO IMAGE QUALITY'),
    ),
  );
  return document.save();
}

Future<_RenderResult> _renderAtDpi(PdfPage page, int dpi) async {
  final width = page.width * dpi / 72;
  final height = page.height * dpi / 72;
  return _render(
    page,
    requestedDpi: dpi.toDouble(),
    requestedWidth: width,
    requestedHeight: height,
    productionCall: false,
  );
}

Future<_RenderResult> _renderProduction(PdfPage page) => _render(
  page,
  requestedDpi: 3000 / page.width * 72,
  requestedWidth: 3000,
  requestedHeight: null,
  productionCall: true,
);

Future<_RenderResult> _render(
  PdfPage page, {
  required double requestedDpi,
  required double requestedWidth,
  required double? requestedHeight,
  required bool productionCall,
}) async {
  final rssBefore = ProcessInfo.currentRss;
  final renderWatch = Stopwatch()..start();
  final rendered = productionCall
      ? await page.render(fullWidth: requestedWidth)
      : await page.render(
          fullWidth: requestedWidth,
          fullHeight: requestedHeight,
        );
  if (rendered == null) throw StateError('PDFium returned no image.');
  final renderMs = renderWatch.elapsedMilliseconds;
  final rssAfterRender = ProcessInfo.currentRss;
  try {
    final image = await rendered.createImage();
    try {
      final encodeWatch = Stopwatch()..start();
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('PNG encoding failed.');
      final bytes = data.buffer.asUint8List();
      return _RenderResult(
        bytes: Uint8List.fromList(bytes),
        pageWidth: page.width,
        pageHeight: page.height,
        requestedDpi: requestedDpi,
        requestedWidth: requestedWidth,
        requestedHeight: requestedHeight,
        width: rendered.width,
        height: rendered.height,
        renderMs: renderMs,
        encodeMs: encodeWatch.elapsedMilliseconds,
        rssBefore: rssBefore,
        rssAfterRender: rssAfterRender,
        rssAfterEncode: ProcessInfo.currentRss,
      );
    } finally {
      image.dispose();
    }
  } finally {
    rendered.dispose();
  }
}

final class _RenderResult {
  const _RenderResult({
    required this.bytes,
    required this.pageWidth,
    required this.pageHeight,
    required this.requestedDpi,
    required this.requestedWidth,
    required this.requestedHeight,
    required this.width,
    required this.height,
    required this.renderMs,
    required this.encodeMs,
    required this.rssBefore,
    required this.rssAfterRender,
    required this.rssAfterEncode,
  });

  final Uint8List bytes;
  final double pageWidth;
  final double pageHeight;
  final double requestedDpi;
  final double requestedWidth;
  final double? requestedHeight;
  final int width;
  final int height;
  final int renderMs;
  final int encodeMs;
  final int rssBefore;
  final int rssAfterRender;
  final int rssAfterEncode;

  Map<String, Object> metric({required String name, required String page}) => {
    'name': name,
    'page': page,
    'pageWidthPt': pageWidth,
    'pageHeightPt': pageHeight,
    'requestedDpi': requestedDpi,
    'requestedWidth': requestedWidth,
    'requestedHeight': requestedHeight ?? -1,
    'outputWidth': width,
    'outputHeight': height,
    'actualXDpi': width / pageWidth * 72,
    'actualYDpi': height / pageHeight * 72,
    'pngBytes': bytes.lengthInBytes,
    'renderMs': renderMs,
    'encodeMs': encodeMs,
    'rssBefore': rssBefore,
    'rssAfterRender': rssAfterRender,
    'rssAfterEncode': rssAfterEncode,
    'observedRssDelta':
        [rssAfterRender, rssAfterEncode].reduce((a, b) => a > b ? a : b) -
        rssBefore,
  };
}
