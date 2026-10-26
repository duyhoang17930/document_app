import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:document_app/engines/ooxml/engine_ooxml.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/src/services/office_pdf_exporter.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:pdf/pdf.dart' as base_pdf;
import 'package:pdf/widgets.dart' as pw;
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import 'package:xml/xml.dart';

const _xlsxFixtures = [
  'assets/templates/raw/xlsx/business-budget.xlsx',
  'assets/templates/raw/xlsx/expense-tracker.xlsx',
  'assets/templates/raw/xlsx/invoice.xlsx',
  'assets/templates/raw/xlsx/inventory-tracker.xlsx',
  'assets/templates/raw/xlsx/personal-budget.xlsx',
  'assets/templates/raw/xlsx/project-tracker.xlsx',
  'assets/templates/raw/xlsx/sales-dashboard.xlsx',
  'assets/templates/raw/xlsx/sales-tracker.xlsx',
  'assets/templates/raw/xlsx/weekly-planner.xlsx',
];

const _pptxFixtures = [
  'assets/templates/raw/pptx/business-productivity.pptx',
  'assets/templates/raw/pptx/education-lecture.pptx',
  'assets/templates/raw/pptx/education-research.pptx',
  'assets/templates/raw/pptx/education-school.pptx',
  'assets/templates/raw/pptx/event-celebration.pptx',
  'assets/templates/raw/pptx/event-holy.pptx',
  'assets/templates/raw/pptx/event-wedding.pptx',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'captures independent XLSX/PPTX PDF fidelity after targeted fixes',
    () async {
      final metrics = <String, Object>{
        'generatedAtUtc': DateTime.now().toUtc().toIso8601String(),
        'renderer': 'OfficePdfExporter with preserveSpreadsheetLayout=true',
        'reference': 'OOXML package parts and PDF text/page structure',
        'xlsx': [for (final path in _xlsxFixtures) await _measureXlsx(path)],
        'pptx': [for (final path in _pptxFixtures) await _measurePptx(path)],
        'visualComparison': {
          'status': 'not-run',
          'reason':
              'No Excel/PowerPoint or LibreOffice renderer is installed in this environment; structural and text checks are recorded instead of claiming pixel fidelity.',
        },
      };
      final directory = Directory(
        'docs/reports/artifacts/office_pdf_benchmark',
      );
      await directory.create(recursive: true);
      await File(
        '${directory.path}/after_metrics.json',
      ).writeAsString(const JsonEncoder.withIndent('  ').convert(metrics));

      final xlsx = metrics['xlsx']! as List<Object?>;
      final pptx = metrics['pptx']! as List<Object?>;
      expect(xlsx, hasLength(_xlsxFixtures.length));
      expect(pptx, hasLength(_pptxFixtures.length));
      for (final value in [...xlsx, ...pptx]) {
        final result = value! as Map<String, Object?>;
        expect(result['error'], isNull, reason: '${result['file']} failed');
        expect(
          result['sourceUnchanged'],
          isTrue,
          reason: result['file'] as String?,
        );
      }
      for (final value in pptx) {
        final result = value! as Map<String, Object?>;
        expect(result['pdfPages'], result['sourceSlides']);
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}

Future<Map<String, Object?>> _measureXlsx(String path) async {
  final source = await File(path).readAsBytes();
  final archive = ZipDecoder().decodeBytes(source);
  final sheetParts = archive.files
      .where(
        (file) =>
            file.name.startsWith('xl/worksheets/sheet') &&
            file.name.endsWith('.xml'),
      )
      .toList();
  final sourceTexts = <String>{};
  for (final file in [
    ...sheetParts,
    ...archive.files.where((file) => file.name == 'xl/sharedStrings.xml'),
  ]) {
    final xml = XmlDocument.parse(utf8.decode(file.content as List<int>));
    sourceTexts.addAll(
      xml.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText.trim())
          .where((text) => text.length >= 3),
    );
  }
  final expectedDrawings = archive.files
      .where(
        (file) =>
            file.name.startsWith('xl/drawings/drawing') &&
            file.name.endsWith('.xml'),
      )
      .fold<int>(0, (count, file) {
        final xml = XmlDocument.parse(utf8.decode(file.content as List<int>));
        return count +
            xml.descendants
                .whereType<XmlElement>()
                .where(
                  (element) =>
                      element.name.local.endsWith('Anchor') ||
                      element.name.local == 'absoluteAnchor',
                )
                .length;
      });
  final model = SpreadsheetDocument(OoxmlPackage.open(source));
  final chartDiagnostics = <String>[];
  final exporterChartDiagnostics = <String>[];
  final chartDocument = PresentationDocument(model.package);
  for (final part in model.package.partNames.where(
    (part) => part.startsWith('xl/charts/chart') && part.endsWith('.xml'),
  )) {
    final chart = chartDocument.readChart(part);
    exporterChartDiagnostics.add(
      '$part:${chart == null ? 'null' : chart.series.map((series) => series.isEmpty ? 0 : series.length).join(',')}',
    );
  }
  for (final sheet in model.sheets) {
    model.selectSheet(sheet.part);
    for (final drawing in model.drawingObjects) {
      if (drawing.chart != null) {
        chartDiagnostics.add(
          '${sheet.name}:series=${drawing.chart!.series.map((series) => series.values.length).join(',')}:kind=${drawing.chart!.kind}',
        );
      }
    }
  }
  final stopwatch = Stopwatch()..start();
  Uint8List? output;
  String? error;
  try {
    output = await OfficePdfExporter.spreadsheet(model, preserveLayout: true);
  } catch (exception) {
    error = '$exception';
  }
  stopwatch.stop();
  final result = <String, Object?>{
    'file': path,
    'sourceBytes': source.length,
    'sourceUnchanged': null,
    'sourceSheets': sheetParts.length,
    'sourceTextTokenCount': sourceTexts.length,
    'sourceDrawingAnchorCount': expectedDrawings,
    'chartDiagnostics': chartDiagnostics,
    'exporterChartDiagnostics': exporterChartDiagnostics,
    'elapsedMs': stopwatch.elapsedMilliseconds,
    'error': error,
  };
  final sourceAfter = await File(path).readAsBytes();
  result['sourceUnchanged'] = _sameBytes(source, sourceAfter);
  if (output == null) return result;
  final pdf = sf.PdfDocument(inputBytes: output);
  try {
    final text = _normalize(sf.PdfTextExtractor(pdf).extractText());
    final missing = sourceTexts
        .map(_normalize)
        .where((token) => token.length >= 3 && !text.contains(token))
        .toList();
    result.addAll({
      'pdfBytes': output.length,
      'pdfPages': pdf.pages.count,
      'missingTextTokens': missing,
      'textCoverage': sourceTexts.isEmpty
          ? 1.0
          : (sourceTexts.length - missing.length) / sourceTexts.length,
      'pageSizes': [
        for (var index = 0; index < pdf.pages.count; index++)
          {
            'width': pdf.pages[index].size.width,
            'height': pdf.pages[index].size.height,
          },
      ],
    });
  } finally {
    pdf.dispose();
  }
  return result;
}

Future<Map<String, Object?>> _measurePptx(String path) async {
  final source = await File(path).readAsBytes();
  final archive = ZipDecoder().decodeBytes(source);
  final slideFiles =
      archive.files
          .where(
            (file) =>
                file.name.startsWith('ppt/slides/slide') &&
                file.name.endsWith('.xml'),
          )
          .toList()
        ..sort((a, b) => a.name.compareTo(b.name));
  final sourceTexts = <String>{};
  var imageCount = 0;
  var chartCount = 0;
  for (final file in slideFiles) {
    final xml = XmlDocument.parse(utf8.decode(file.content as List<int>));
    sourceTexts.addAll(
      xml.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText.trim())
          .where((text) => text.length >= 3),
    );
    imageCount += xml.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'pic')
        .length;
    chartCount += xml.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'chart')
        .length;
  }
  final model = PresentationDocument(OoxmlPackage.open(source));
  final invalidVisuals = <String>[];
  final undecodableImages = <String>[];
  final imageDiagnostics = <String>[];
  final isolatedImageFailures = <String>[];
  var zeroOrNegativeVisualDimensions = 0;
  var invalidCustomPathValues = 0;
  final zeroDimensionVisuals = <String>[];
  final visualText = <String>{};
  for (final part in model.slidePartNames) {
    for (final object in model.visualObjects(part)) {
      if (object.text.trim().length >= 3) {
        visualText.add(_normalize(object.text));
      }
      visualText.addAll(
        object.text
            .split(RegExp(r'\n+'))
            .map(_normalize)
            .where((text) => text.length >= 3),
      );
      final values = <String, double>{
        'left': object.left,
        'top': object.top,
        'width': object.width,
        'height': object.height,
        'borderWidth': object.borderWidth,
        'fontSize': object.fontSize,
        'rotationDegrees': object.rotationDegrees,
      };
      for (final entry in values.entries) {
        if (!entry.value.isFinite) {
          invalidVisuals.add('$part:${object.id}:${entry.key}');
        }
      }
      if (object.width <= 0 || object.height <= 0) {
        zeroOrNegativeVisualDimensions++;
        zeroDimensionVisuals.add(
          '$part:${object.id}:text=${object.text.trim().length}:image=${object.image != null}:chart=${object.chart != null}:unsupported=${object.unsupported}:size=${object.width}x${object.height}',
        );
      }
      if (object.customPathData?.any((value) => !value.isFinite) ?? false) {
        invalidCustomPathValues++;
      }
      if (object.image != null &&
          !object.imageIsSvg &&
          img.decodeImage(object.image!) == null) {
        undecodableImages.add('$part:${object.id}');
      }
      if (object.image != null) {
        final decoded = object.imageIsSvg
            ? null
            : img.decodeImage(object.image!);
        String jpegInfo = '';
        if (!object.imageIsSvg &&
            object.image!.take(2).toList().join() == '255216') {
          try {
            final info = base_pdf.PdfJpegInfo(object.image!);
            jpegInfo = ':pdfJpeg=${info.width}x${info.height}';
          } catch (exception) {
            jpegInfo = ':pdfJpegError=$exception';
          }
        }
        imageDiagnostics.add(
          '$part:${object.id}:svg=${object.imageIsSvg}:bytes=${object.image!.length}:size=${decoded?.width}x${decoded?.height}:magic=${object.image!.take(8).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}$jpegInfo',
        );
        try {
          final document = pw.Document();
          document.addPage(
            pw.Page(
              build: (_) => pw.Image(
                pw.MemoryImage(object.image!),
                width: 100,
                height: 100,
                fit: pw.BoxFit.fill,
              ),
            ),
          );
          await document.save();
        } catch (exception) {
          isolatedImageFailures.add('$part:${object.id}:$exception');
        }
      }
    }
  }
  final stopwatch = Stopwatch()..start();
  Uint8List? output;
  String? error;
  try {
    output = await OfficePdfExporter.presentation(model);
  } catch (exception) {
    error = '$exception';
  }
  stopwatch.stop();
  final result = <String, Object?>{
    'file': path,
    'sourceBytes': source.length,
    'sourceUnchanged': null,
    'sourceSlides': slideFiles.length,
    'sourceTextTokenCount': sourceTexts.length,
    'sourceImageCount': imageCount,
    'sourceChartCount': chartCount,
    'parsedVisualTextTokenCount': visualText.length,
    'sourceTokensMissingFromParsedVisuals': sourceTexts
        .map(_normalize)
        .where((token) => token.length >= 3 && !visualText.contains(token))
        .toList(),
    'parsedInvalidVisuals': invalidVisuals,
    'undecodableRasterVisuals': undecodableImages,
    'imageDiagnostics': imageDiagnostics,
    'isolatedImageFailures': isolatedImageFailures,
    'zeroOrNegativeVisualDimensions': zeroOrNegativeVisualDimensions,
    'invalidCustomPathValues': invalidCustomPathValues,
    'zeroDimensionVisuals': zeroDimensionVisuals,
    'elapsedMs': stopwatch.elapsedMilliseconds,
    'error': error,
  };
  final sourceAfter = await File(path).readAsBytes();
  result['sourceUnchanged'] = _sameBytes(source, sourceAfter);
  if (output == null) return result;
  final pdf = sf.PdfDocument(inputBytes: output);
  try {
    final text = _normalize(sf.PdfTextExtractor(pdf).extractText());
    final missing = sourceTexts
        .map(_normalize)
        .where((token) => token.length >= 3 && !text.contains(token))
        .toList();
    result.addAll({
      'pdfBytes': output.length,
      'pdfPages': pdf.pages.count,
      'missingTextTokens': missing,
      'textCoverage': sourceTexts.isEmpty
          ? 1.0
          : (sourceTexts.length - missing.length) / sourceTexts.length,
      'pageSizes': [
        for (var index = 0; index < pdf.pages.count; index++)
          {
            'width': pdf.pages[index].size.width,
            'height': pdf.pages[index].size.height,
          },
      ],
    });
  } finally {
    pdf.dispose();
  }
  return result;
}

String _normalize(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

bool _sameBytes(List<int> left, List<int> right) {
  if (left.length != right.length) return false;
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) return false;
  }
  return true;
}
