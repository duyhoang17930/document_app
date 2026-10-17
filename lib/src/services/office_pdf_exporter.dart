import 'dart:ui' as ui;
import 'package:flutter/material.dart' show Color, Colors;
import 'package:document_app/engines/pptx/src/shape_preview.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';

/// Offline export of supported spreadsheet cells and native slide objects.
/// Keeps each worksheet/slide separate and never limits the data to a sample.
final class OfficePdfExporter {
  static Future<pw.ThemeData> _theme() async {
    final font = pw.Font.ttf(
      await rootBundle.load('assets/fonts/NotoSans-Regular.ttf'),
    );
    return pw.ThemeData.withFont(
      base: font,
      bold: pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSans-Bold.ttf'),
      ),
      italic: pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSans-Italic.ttf'),
      ),
      boldItalic: pw.Font.ttf(
        await rootBundle.load('assets/fonts/NotoSans-BoldItalic.ttf'),
      ),
    );
  }

  static PdfColor? _color(String? hex) {
    if (hex == null) return null;
    final clean =
        (const {
                  'white': 'FFFFFF',
                  'blue': 'DBEAFE',
                  'yellow': 'FEF3C7',
                  'green': 'DCFCE7',
                }[hex] ??
                hex)
            .replaceFirst('#', '');
    final rgb = clean.length == 8 ? clean.substring(2) : clean;
    return PdfColor.fromHex(rgb);
  }

  static Future<Uint8List> spreadsheet(SpreadsheetDocument model) async {
    final output = pw.Document(theme: await _theme());
    final original = model.sheetPart;
    try {
      for (final sheet in model.sheets) {
        model.selectSheet(sheet.part);
        final addresses = model.populatedAddresses;
        final rows = addresses.map(_row).toSet().toList()..sort();
        final columns = addresses.map(_column).toSet().toList()..sort();
        if (rows.isEmpty || columns.isEmpty) {
          output.addPage(pw.Page(build: (_) => pw.Text(sheet.name)));
          continue;
        }
        // Horizontal bands keep wide sheets readable while including every cell.
        for (var start = 0; start < columns.length; start += 8) {
          final band = columns.skip(start).take(8).toList();
          output.addPage(
            pw.MultiPage(
              pageFormat: PdfPageFormat.a4.landscape,
              maxPages: 1000,
              header: (_) => pw.Text(
                '${sheet.name} (${_name(band.first)}–${_name(band.last)})',
              ),
              build: (_) => [
                pw.Table(
                  border: pw.TableBorder.all(
                    color: PdfColors.grey300,
                    width: .5,
                  ),
                  children: [
                    pw.TableRow(
                      children: [
                        pw.Text('Row'),
                        for (final column in band) pw.Text(_name(column)),
                      ],
                    ),
                    for (final row in rows) ..._rowParts(model, row, band),
                  ],
                ),
              ],
            ),
          );
        }
      }
      // Preserve embedded workbook pictures even where drawing anchors or charts
      // cannot be represented by the paginated cell table.
      final media = model.package.partNames.where(
        (p) =>
            p.startsWith('xl/media/') &&
            RegExp(r'\.(png|jpe?g)$', caseSensitive: false).hasMatch(p),
      );
      for (final part in media) {
        output.addPage(
          pw.Page(
            build: (_) => pw.Center(
              child: pw.Image(
                pw.MemoryImage(model.package.partBytes(part)),
                fit: pw.BoxFit.contain,
              ),
            ),
          ),
        );
      }
    } finally {
      model.selectSheet(original);
    }
    return output.save();
  }

  static List<String> _chunks(String text) {
    if (text.isEmpty) return [''];
    final result = <String>[];
    var start = 0;
    while (start < text.length) {
      var end = start;
      var lines = 0;
      while (end < text.length && end - start < 80 && lines < 6) {
        if (text[end] == '\n') lines++;
        end++;
      }
      // Keep UTF-16 surrogate pairs together at continuation boundaries.
      if (end < text.length &&
          text.codeUnitAt(end - 1) >= 0xD800 &&
          text.codeUnitAt(end - 1) <= 0xDBFF) {
        end++;
      }
      result.add(text.substring(start, end));
      start = end;
    }
    return result;
  }

  static List<pw.TableRow> _rowParts(
    SpreadsheetDocument model,
    int row,
    List<int> columns,
  ) {
    final chunks = [
      for (final column in columns)
        _chunks(model.displayValue('${_name(column)}$row')),
    ];
    final count = chunks.fold<int>(
      1,
      (max, parts) => parts.length > max ? parts.length : max,
    );
    return [
      for (var index = 0; index < count; index++)
        pw.TableRow(
          children: [
            pw.Padding(
              padding: const pw.EdgeInsets.all(4),
              child: pw.Text(index == 0 ? '$row' : '$row (cont.)'),
            ),
            for (var column = 0; column < columns.length; column++)
              _cell(
                model,
                '${_name(columns[column])}$row',
                text: index < chunks[column].length
                    ? chunks[column][index]
                    : '',
              ),
          ],
        ),
    ];
  }

  static pw.Widget _cell(
    SpreadsheetDocument model,
    String address, {
    String? text,
  }) {
    final style = model.styleFor(address);
    return pw.Container(
      padding: const pw.EdgeInsets.all(4),
      color: _color(style.fillColor),
      child: pw.Text(
        text ?? model.displayValue(address),
        textAlign: switch (style.horizontalAlignment) {
          'right' => pw.TextAlign.right,
          'center' => pw.TextAlign.center,
          _ => pw.TextAlign.left,
        },
        style: pw.TextStyle(
          fontSize: (style.fontSize ?? 10).clamp(6, 24),
          color: _color(style.fontColor),
          fontWeight: style.bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          decoration: style.underline
              ? pw.TextDecoration.underline
              : style.strikeThrough
              ? pw.TextDecoration.lineThrough
              : pw.TextDecoration.none,
        ),
      ),
    );
  }

  static Future<Uint8List> presentation(PresentationDocument model) async {
    final output = pw.Document(theme: await _theme());
    final size = model.slideSize;
    for (final part in model.slidePartNames) {
      final objects = model.visualObjects(part);
      final backgrounds = <String, pw.MemoryImage>{};
      for (final object in objects) {
        if (object.image != null) {
          backgrounds[object.id] = pw.MemoryImage(object.image!);
          continue;
        }
        final width = (object.width * size.width).ceil().clamp(1, 4096);
        final height = (object.height * size.height).ceil().clamp(1, 4096);
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder);
        Color color(String hex) =>
            Color(0xFF000000 | int.parse(hex.replaceFirst('#', ''), radix: 16));
        ShapePreview(
          object.preset,
          color(object.border ?? '000000'),
          fillColor: object.fill == null
              ? Colors.transparent
              : color(object.fill!),
          strokeWidth: object.borderWidth,
        ).paint(canvas, ui.Size(width.toDouble(), height.toDouble()));
        final picture = recorder.endRecording();
        final image = await picture.toImage(width, height);
        try {
          backgrounds[object.id] = pw.MemoryImage(
            (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!.buffer.asUint8List(),
          );
        } finally {
          image.dispose();
          picture.dispose();
        }
      }
      output.addPage(
        pw.Page(
          pageFormat: PdfPageFormat(size.width, size.height),
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.SizedBox(
            width: size.width,
            height: size.height,
            child: pw.Container(
              color:
                  _color(model.slideFormatFor(part).background) ??
                  PdfColors.white,
              child: pw.Stack(
                children: [
                  for (final object in objects)
                    pw.Positioned(
                      left: object.left * size.width,
                      top: object.top * size.height,
                      child: pw.SizedBox(
                        width: object.width * size.width,
                        height: object.height * size.height,
                        child: pw.Stack(
                          children: [
                            pw.Positioned.fill(
                              child: pw.Image(
                                backgrounds[object.id]!,
                                fit: pw.BoxFit.fill,
                              ),
                            ),
                            if (object.image == null)
                              pw.Center(
                                child: pw.Text(
                                  object.text,
                                  textAlign: pw.TextAlign.center,
                                  style: pw.TextStyle(
                                    fontSize: object.fontSize,
                                    color: _color(object.fontColor),
                                    fontWeight: object.bold
                                        ? pw.FontWeight.bold
                                        : pw.FontWeight.normal,
                                    fontStyle: object.italic
                                        ? pw.FontStyle.italic
                                        : pw.FontStyle.normal,
                                    decoration: object.underline
                                        ? pw.TextDecoration.underline
                                        : object.strikeThrough
                                        ? pw.TextDecoration.lineThrough
                                        : pw.TextDecoration.none,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    return output.save();
  }

  static int _row(String address) =>
      int.parse(RegExp(r'[0-9]+$').firstMatch(address)!.group(0)!);
  static int _column(String address) {
    var result = 0;
    for (final code in RegExp(
      r'^[A-Z]+',
    ).firstMatch(address)!.group(0)!.codeUnits) {
      result = result * 26 + code - 64;
    }
    return result - 1;
  }

  static String _name(int column) {
    var value = column + 1;
    var result = '';
    while (value > 0) {
      result = String.fromCharCode(65 + (value - 1) % 26) + result;
      value = (value - 1) ~/ 26;
    }
    return result;
  }
}
