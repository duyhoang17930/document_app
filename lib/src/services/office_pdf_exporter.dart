import 'dart:math' as math;
import 'package:xml/xml.dart';
import 'package:document_app/engines/pptx/src/chart_preview.dart';
import 'dart:ui' as ui;
import 'package:flutter/material.dart' show Color, Colors;
import 'package:document_app/engines/pptx/src/shape_preview.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:document_app/engines/xlsx/engine_xlsx.dart';
import 'package:document_app/engines/pptx/engine_pptx.dart';
import 'package:document_app/engines/docx/engine_docx.dart';
import 'package:image/image.dart' as img;

/// Offline export of supported spreadsheet cells and native slide objects.
/// Keeps each worksheet/slide separate and never limits the data to a sample.
final class OfficePdfExporter {
  static Future<pw.ThemeData> _theme() async {
    try {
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
    } catch (_) {
      return pw.ThemeData.base();
    }
  }

  static PdfColor? _color(String? hex) {
    if (hex == null || hex.isEmpty || hex == 'auto' || hex == 'none') {
      return null;
    }
    try {
      final clean =
          (const {
                    'white': 'FFFFFF',
                    'blue': 'DBEAFE',
                    'yellow': 'FEF3C7',
                    'green': 'DCFCE7',
                    'red': 'EF4444',
                    'black': '000000',
                  }[hex] ??
                  hex)
              .replaceFirst('#', '');
      final rgb = clean.length == 8 ? clean.substring(2) : clean;
      return PdfColor.fromHex(rgb);
    } catch (_) {
      return null;
    }
  }

  static Future<Uint8List> spreadsheet(
    SpreadsheetDocument model, {
    bool preserveLayout = false,
  }) async {
    if (preserveLayout) return _spreadsheetLayout(model);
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

  static Future<Uint8List> _spreadsheetLayout(SpreadsheetDocument model) async {
    final output = pw.Document(theme: await _theme());
    final original = model.sheetPart;
    XmlElement? child(XmlElement? node, String tag) =>
        node?.childElements.where((e) => e.name.local == tag).firstOrNull;
    XmlElement? desc(XmlElement? node, String tag) => node?.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == tag)
        .firstOrNull;
    String resolve(String source, String target) =>
        Uri(path: source).resolve(target).path.replaceFirst(RegExp(r'^/'), '');
    Map<String, String> relations(String source) {
      final slash = source.lastIndexOf('/');
      final rel =
          '${source.substring(0, slash)}/_rels/${source.substring(slash + 1)}.rels';
      return {
        if (model.package.partNames.contains(rel))
          for (final r in model.package.readXml(rel).rootElement.childElements)
            if (r.getAttribute('TargetMode') != 'External')
              r.getAttribute('Id')!: resolve(source, r.getAttribute('Target')!),
      };
    }

    var pages = 0;
    try {
      for (final sheet in model.sheets) {
        model.selectSheet(sheet.part);
        final root = model.package.readXml(sheet.part).rootElement;
        final cells = model.populatedAddresses;
        final merges = model.mergedRanges;
        var maxRow = cells.fold<int>(1, (m, a) => math.max(m, _row(a)));
        var maxCol = cells.fold<int>(0, (m, a) => math.max(m, _column(a)));
        for (final merge in merges) {
          maxRow = math.max(maxRow, _row(merge.split(':').last));
          maxCol = math.max(maxCol, _column(merge.split(':').last));
        }
        final anchors = <(XmlElement, String)>[];
        final sheetRels = relations(sheet.part);
        for (final drawing in root.childElements.where(
          (e) => e.name.local == 'drawing',
        )) {
          final id = drawing.attributes
              .where((a) => a.name.local == 'id')
              .firstOrNull
              ?.value;
          final part = sheetRels[id];
          if (part == null || !model.package.partNames.contains(part)) continue;
          for (final anchor
              in model.package.readXml(part).rootElement.childElements) {
            anchors.add((anchor, part));
            final end = child(anchor, 'to') ?? child(anchor, 'from');
            maxCol = math.max(
              maxCol,
              int.tryParse(child(end, 'col')?.innerText ?? '') ?? 0,
            );
            maxRow = math.max(
              maxRow,
              (int.tryParse(child(end, 'row')?.innerText ?? '') ?? 0) + 1,
            );
          }
        }
        final cols =
            child(root, 'cols')?.childElements.toList() ?? <XmlElement>[];
        final rows = {
          for (final r
              in child(root, 'sheetData')?.childElements ?? <XmlElement>[])
            int.tryParse(r.getAttribute('r') ?? '') ?? 0: r,
        };
        final defaults = child(root, 'sheetFormatPr');
        final defaultWidth =
            double.tryParse(defaults?.getAttribute('defaultColWidth') ?? '') ??
            8.43;
        final defaultHeight =
            double.tryParse(defaults?.getAttribute('defaultRowHeight') ?? '') ??
            15;
        final xs = <double>[0], ys = <double>[0];
        for (var c = 0; c <= maxCol; c++) {
          final col = cols
              .where(
                (e) =>
                    (int.tryParse(e.getAttribute('min') ?? '') ?? 0) <= c + 1 &&
                    (int.tryParse(e.getAttribute('max') ?? '') ?? 0) >= c + 1,
              )
              .lastOrNull;
          final width =
              double.tryParse(col?.getAttribute('width') ?? '') ?? defaultWidth;
          xs.add(
            xs.last +
                (col?.getAttribute('hidden') == '1'
                    ? 0
                    : (width * 7 + 5) * .75),
          );
        }
        for (var r = 1; r <= maxRow; r++) {
          final hidden =
              rows[r]?.getAttribute('hidden') == '1' ||
              !model.rowMatchesFilters(r);
          ys.add(
            ys.last +
                (hidden
                    ? 0
                    : double.tryParse(rows[r]?.getAttribute('ht') ?? '') ??
                          defaultHeight),
          );
        }
        final pictures = <(double, double, double, double, Uint8List)>[];
        for (final entry in anchors) {
          final anchor = entry.$1, rels = relations(entry.$2);
          final from = child(anchor, 'from'), to = child(anchor, 'to');
          double point(XmlElement? mark, String axis) {
            final index = int.tryParse(child(mark, axis)?.innerText ?? '') ?? 0;
            final offsets = axis == 'col' ? xs : ys;
            return offsets[index.clamp(0, offsets.length - 1)] +
                (double.tryParse(child(mark, '${axis}Off')?.innerText ?? '') ??
                        0) /
                    12700;
          }

          final x = point(from, 'col'), y = point(from, 'row');
          final ext = child(anchor, 'ext');
          final w = to != null
              ? point(to, 'col') - x
              : (double.tryParse(ext?.getAttribute('cx') ?? '') ?? 1270000) /
                    12700;
          final h = to != null
              ? point(to, 'row') - y
              : (double.tryParse(ext?.getAttribute('cy') ?? '') ?? 1270000) /
                    12700;
          final blip = desc(anchor, 'blip');
          final embed = blip?.attributes
              .where((a) => a.name.local == 'embed')
              .firstOrNull
              ?.value;
          final media = rels[embed];
          if (media != null && model.package.partNames.contains(media)) {
            pictures.add((x, y, w, h, model.package.partBytes(media)));
          }
          final chartRef = desc(anchor, 'chart');
          final chartId = chartRef?.attributes
              .where((a) => a.name.local == 'id')
              .firstOrNull
              ?.value;
          final chartPart = rels[chartId];
          if (chartPart != null) {
            final chart = PresentationDocument(
              model.package,
            ).readChart(chartPart);
            if (chart == null || chart.series.every((s) => s.isEmpty)) {
              throw const FormatException(
                'A workbook chart has no cached values; share the original workbook.',
              );
            }
            final recorder = ui.PictureRecorder();
            PresentationChartPainter(
              chart,
            ).paint(ui.Canvas(recorder), ui.Size(w, h));
            final picture = recorder.endRecording();
            final image = await picture.toImage(
              w.ceil().clamp(1, 4096),
              h.ceil().clamp(1, 4096),
            );
            final bytes = (await image.toByteData(
              format: ui.ImageByteFormat.png,
            ))!.buffer.asUint8List();
            pictures.add((x, y, w, h, bytes));
            image.dispose();
            picture.dispose();
          }
        }
        final setup = child(root, 'pageSetup');
        final page = setup?.getAttribute('orientation') == 'landscape'
            ? PdfPageFormat.a4.landscape
            : PdfPageFormat.a4;
        const margin = 28.0;
        final pageW = page.width - margin * 2, pageH = page.height - margin * 2;
        final contentW = pictures.fold<double>(
          xs.last,
          (m, p) => math.max(m, p.$1 + p.$3),
        );
        final contentH = pictures.fold<double>(
          ys.last,
          (m, p) => math.max(m, p.$2 + p.$4),
        );
        final columns = math.max(1, (contentW / pageW).ceil()),
            rowPages = math.max(1, (contentH / pageH).ceil());
        if (pages + columns * rowPages > 1000) {
          throw const FormatException(
            'Layout needs over 1000 pages. Use the cell-data PDF option or set a smaller used area.',
          );
        }
        for (var py = 0; py < rowPages; py++) {
          for (var px = 0; px < columns; px++) {
            pages++;
            final left = px * pageW, top = py * pageH;
            final widgets = <pw.Widget>[];
            for (final address in {
              ...cells,
              ...merges.map((r) => r.split(':').first),
            }) {
              final r = _row(address), c = _column(address);
              String? merged;
              for (final m in merges) {
                final a = m.split(':').first, b = m.split(':').last;
                if (r >= _row(a) &&
                    r <= _row(b) &&
                    c >= _column(a) &&
                    c <= _column(b)) {
                  merged = m;
                  break;
                }
              }
              if (merged != null && address != merged.split(':').first) {
                continue;
              }
              final end = merged?.split(':').last ?? address;
              final x = xs[c],
                  y = ys[r - 1],
                  w = xs[_column(end) + 1] - xs[c],
                  h = ys[_row(end)] - ys[r - 1];
              if (w <= 0 ||
                  h <= 0 ||
                  x + w <= left ||
                  x >= left + pageW ||
                  y + h <= top ||
                  y >= top + pageH) {
                continue;
              }
              widgets.add(
                pw.Positioned(
                  left: x - left,
                  top: y - top,
                  child: pw.SizedBox(
                    width: w,
                    height: h,
                    child: pw.ClipRect(
                      child: _cell(model, address, fixedLayout: true),
                    ),
                  ),
                ),
              );
            }
            for (final p in pictures) {
              if (p.$1 + p.$3 <= left ||
                  p.$1 >= left + pageW ||
                  p.$2 + p.$4 <= top ||
                  p.$2 >= top + pageH) {
                continue;
              }
              widgets.add(
                pw.Positioned(
                  left: p.$1 - left,
                  top: p.$2 - top,
                  child: pw.SizedBox(
                    width: p.$3,
                    height: p.$4,
                    child: pw.Image(pw.MemoryImage(p.$5), fit: pw.BoxFit.fill),
                  ),
                ),
              );
            }
            output.addPage(
              pw.Page(
                pageFormat: page,
                margin: const pw.EdgeInsets.all(margin),
                build: (_) => pw.SizedBox(
                  width: pageW,
                  height: pageH,
                  child: pw.ClipRect(child: pw.Stack(children: widgets)),
                ),
              ),
            );
          }
        }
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
    bool fixedLayout = false,
  }) {
    final style = model.styleFor(address);
    return pw.Container(
      padding: fixedLayout
          ? const pw.EdgeInsets.symmetric(horizontal: 2)
          : const pw.EdgeInsets.all(4),
      decoration: pw.BoxDecoration(
        color: _color(style.fillColor),
        border: style.borderStyle == null
            ? null
            : pw.Border.all(
                color: _color(style.borderColor) ?? PdfColors.black,
              ),
      ),
      alignment: pw.Alignment(
        switch (style.horizontalAlignment) {
          'right' => 1,
          'center' => 0,
          _ => -1,
        },
        switch (style.verticalAlignment) {
          'top' => 1,
          'center' => 0,
          _ => -1,
        },
      ),
      child: pw.Text(
        text ?? model.displayValue(address),
        softWrap: !fixedLayout || style.wrapText,
        maxLines: fixedLayout && !style.wrapText ? 1 : null,
        textAlign: switch (style.horizontalAlignment) {
          'right' => pw.TextAlign.right,
          'center' => pw.TextAlign.center,
          _ => pw.TextAlign.left,
        },
        style: pw.TextStyle(
          fontSize: style.fontSize ?? 10,
          fontStyle: style.italic ? pw.FontStyle.italic : pw.FontStyle.normal,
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
      if (objects.any((o) => o.unsupported)) {
        throw const FormatException(
          'A chart or diagram has no supported drawing/cache. Share the original presentation; PDF export would omit content.',
        );
      }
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
        if (object.chart != null) {
          PresentationChartPainter(
            object.chart!,
          ).paint(canvas, ui.Size(width.toDouble(), height.toDouble()));
        } else {
          ShapePreview(
            object.preset,
            color(object.border ?? '000000'),
            fillColor: object.fill == null
                ? Colors.transparent
                : color(object.fill!),
            strokeWidth: object.borderWidth,
          ).paint(canvas, ui.Size(width.toDouble(), height.toDouble()));
        }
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
                            if (object.image == null && object.chart == null)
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

  static Future<Uint8List> word(DocxDocument model) async {
    final body = model.xml.descendants.whereType<XmlElement>().firstWhere(
      (e) => DocxDocument.isWordElement(e, 'body'),
      orElse: () => model.xml.rootElement,
    );

    final sectPr = body.children.whereType<XmlElement>().firstWhere(
      (e) => DocxDocument.isWordElement(e, 'sectPr'),
      orElse: () => body.descendants.whereType<XmlElement>().firstWhere(
        (e) => DocxDocument.isWordElement(e, 'sectPr'),
        orElse: () => XmlElement(XmlName('sectPr')),
      ),
    );

    final pgSz = sectPr.children
        .whereType<XmlElement>()
        .where((e) => DocxDocument.isWordElement(e, 'pgSz'))
        .firstOrNull;
    final pgMar = sectPr.children
        .whereType<XmlElement>()
        .where((e) => DocxDocument.isWordElement(e, 'pgMar'))
        .firstOrNull;

    final widthDxa = double.tryParse(pgSz?.getAttribute('w') ?? '') ?? 11906.0;
    final heightDxa = double.tryParse(pgSz?.getAttribute('h') ?? '') ?? 16838.0;
    final topMarDxa =
        double.tryParse(pgMar?.getAttribute('top') ?? '') ?? 1440.0;
    final rightMarDxa =
        double.tryParse(pgMar?.getAttribute('right') ?? '') ?? 1440.0;
    final bottomMarDxa =
        double.tryParse(pgMar?.getAttribute('bottom') ?? '') ?? 1440.0;
    final leftMarDxa =
        double.tryParse(pgMar?.getAttribute('left') ?? '') ?? 1440.0;

    final pageFormat = PdfPageFormat(
      widthDxa / 20.0,
      heightDxa / 20.0,
      marginTop: topMarDxa / 20.0,
      marginRight: rightMarDxa / 20.0,
      marginBottom: bottomMarDxa / 20.0,
      marginLeft: leftMarDxa / 20.0,
    );

    var headerText = '';
    for (final part in model.package.partNames) {
      if (part.startsWith('word/header') && part.endsWith('.xml')) {
        final doc = model.package.readXml(part);
        final text = doc.descendants
            .whereType<XmlElement>()
            .where((e) => DocxDocument.isWordElement(e, 't'))
            .map((e) => e.innerText)
            .join(' ')
            .trim();
        if (text.isNotEmpty) {
          headerText = text;
          break;
        }
      }
    }

    var footerText = '';
    for (final part in model.package.partNames) {
      if (part.startsWith('word/footer') && part.endsWith('.xml')) {
        final doc = model.package.readXml(part);
        final text = doc.descendants
            .whereType<XmlElement>()
            .where((e) => DocxDocument.isWordElement(e, 't'))
            .map((e) => e.innerText)
            .join(' ')
            .trim();
        if (text.isNotEmpty) {
          footerText = text;
          break;
        }
      }
    }

    final widgets = <pw.Widget>[];
    var paragraphIndex = 0;

    void processElements(Iterable<XmlElement> elements) {
      for (final element in elements) {
        if (DocxDocument.isWordParagraph(element)) {
          widgets.addAll(
            _buildWordParagraph(
              model,
              element,
              paragraphIndex: paragraphIndex++,
            ),
          );
        } else if (DocxDocument.isWordElement(element, 'tbl')) {
          widgets.add(_buildWordTable(model, element));
        } else if (DocxDocument.isWordElement(element, 'sdt')) {
          final content = element.children
              .whereType<XmlElement>()
              .where((e) => DocxDocument.isWordElement(e, 'sdtContent'))
              .firstOrNull;
          if (content != null) {
            processElements(content.children.whereType<XmlElement>());
          }
        }
      }
    }

    processElements(body.children.whereType<XmlElement>());

    final output = pw.Document(theme: await _theme());
    output.addPage(
      pw.MultiPage(
        pageFormat: pageFormat,
        header: headerText.isNotEmpty
            ? (context) => pw.Container(
                alignment: pw.Alignment.centerRight,
                margin: const pw.EdgeInsets.only(bottom: 8),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
                  ),
                ),
                padding: const pw.EdgeInsets.only(bottom: 4),
                child: pw.Text(
                  headerText,
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey600,
                  ),
                ),
              )
            : null,
        footer: (context) => pw.Container(
          alignment: pw.Alignment.centerRight,
          margin: const pw.EdgeInsets.only(top: 8),
          decoration: const pw.BoxDecoration(
            border: pw.Border(
              top: pw.BorderSide(color: PdfColors.grey300, width: 0.5),
            ),
          ),
          padding: const pw.EdgeInsets.only(top: 4),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              if (footerText.isNotEmpty)
                pw.Text(
                  footerText,
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey600,
                  ),
                )
              else
                pw.SizedBox(),
              pw.Text(
                '${context.pageNumber} / ${context.pagesCount}',
                style: const pw.TextStyle(
                  fontSize: 9,
                  color: PdfColors.grey600,
                ),
              ),
            ],
          ),
        ),
        build: (context) =>
            widgets.isEmpty ? [pw.Text('Empty document')] : widgets,
      ),
    );
    return output.save();
  }

  static (double, pw.FontWeight, pw.FontStyle, double, double)
  _resolveWordParagraphStyle(String? styleId) {
    final id = (styleId ?? '').toLowerCase();
    if (id.contains('title')) {
      return (24.0, pw.FontWeight.bold, pw.FontStyle.normal, 12.0, 6.0);
    }
    if (id.contains('subtitle')) {
      return (15.0, pw.FontWeight.normal, pw.FontStyle.italic, 4.0, 8.0);
    }
    if (id.contains('heading1') || id == 'heading 1') {
      return (18.0, pw.FontWeight.bold, pw.FontStyle.normal, 12.0, 4.0);
    }
    if (id.contains('heading2') || id == 'heading 2') {
      return (14.0, pw.FontWeight.bold, pw.FontStyle.normal, 10.0, 3.0);
    }
    if (id.contains('heading3') || id == 'heading 3') {
      return (12.0, pw.FontWeight.bold, pw.FontStyle.normal, 8.0, 2.0);
    }
    return (11.0, pw.FontWeight.normal, pw.FontStyle.normal, 0.0, 3.0);
  }

  static String? _attr(XmlElement? element, String localName) {
    if (element == null) return null;
    for (final a in element.attributes) {
      if (a.name.local == localName) return a.value;
    }
    return null;
  }

  static pw.ImageProvider? _safeImage(Uint8List bytes) {
    if (bytes.isEmpty) return null;
    try {
      final decoded = img.decodeImage(bytes);
      if (decoded != null) {
        return pw.MemoryImage(Uint8List.fromList(img.encodePng(decoded)));
      }
    } catch (_) {}
    return null;
  }

  static List<pw.Widget> _buildWordParagraph(
    DocxDocument model,
    XmlElement paragraph, {
    int? paragraphIndex,
    bool isTableCell = false,
  }) {
    final widgets = <pw.Widget>[];

    final hasPageBreak = paragraph.descendants.whereType<XmlElement>().any(
      (e) =>
          (DocxDocument.isWordElement(e, 'br') &&
              (e.getAttribute('type', namespace: e.name.namespaceUri) ==
                      'page' ||
                  e.getAttribute('w:type') == 'page')) ||
          DocxDocument.isWordElement(e, 'lastRenderedPageBreak'),
    );

    final allImages = model.imagesIn(paragraph);
    final inlineImages = <DocxImage>[];
    final overlayDrawings = <DocxImage>[];

    for (final imgObj in allImages) {
      if (imgObj.isDrawingObject) {
        overlayDrawings.add(imgObj);
      } else {
        inlineImages.add(imgObj);
      }
    }

    for (final imageObj in inlineImages) {
      final provider = _safeImage(imageObj.bytes);
      if (provider != null) {
        final w = imageObj.width > 0 ? math.min(imageObj.width, 480.0) : 300.0;
        final h = imageObj.height > 0
            ? (imageObj.height *
                  (w / (imageObj.width > 0 ? imageObj.width : 300.0)))
            : null;
        widgets.add(
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 6),
            child: pw.Center(
              child: pw.Image(
                provider,
                width: w,
                height: h,
                fit: pw.BoxFit.contain,
              ),
            ),
          ),
        );
      }
    }

    final pPr = paragraph.children
        .whereType<XmlElement>()
        .where((e) => DocxDocument.isWordElement(e, 'pPr'))
        .firstOrNull;

    final pStyleElem = pPr?.children
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'pStyle')
        .firstOrNull;
    final pStyle = _attr(pStyleElem, 'val');

    final (
      defaultFontSize,
      defaultWeight,
      defaultStyle,
      defaultBefore,
      defaultAfter,
    ) = _resolveWordParagraphStyle(
      pStyle,
    );

    final jcElem = pPr?.children
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'jc')
        .firstOrNull;
    final jcVal =
        _attr(jcElem, 'val') ??
        (pStyle?.toLowerCase().contains('title') == true ? 'center' : null);

    final textAlign = switch (jcVal?.toLowerCase()) {
      'center' => pw.TextAlign.center,
      'right' => pw.TextAlign.right,
      'both' || 'justify' => pw.TextAlign.justify,
      _ => pw.TextAlign.left,
    };
    final alignment = switch (textAlign) {
      pw.TextAlign.center => pw.Alignment.center,
      pw.TextAlign.right => pw.Alignment.centerRight,
      _ => pw.Alignment.centerLeft,
    };

    final indElem = pPr?.children
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'ind')
        .firstOrNull;
    final leftDxa = double.tryParse(_attr(indElem, 'left') ?? '') ?? 0.0;
    final leftIndent = math.max(0.0, leftDxa / 20.0);

    final spacingElem = pPr?.children
        .whereType<XmlElement>()
        .where((e) => e.name.local == 'spacing')
        .firstOrNull;
    final spaceBefore =
        (double.tryParse(_attr(spacingElem, 'before') ?? '') ?? 0.0) / 20.0;
    final spaceAfter =
        (double.tryParse(_attr(spacingElem, 'after') ?? '') ??
            (defaultAfter * 20.0)) /
        20.0;

    String? listPrefix;
    if (paragraphIndex != null &&
        paragraphIndex >= 0 &&
        paragraphIndex < model.paragraphs.length) {
      listPrefix = model.listLabel(paragraphIndex);
    }

    final spans = <pw.InlineSpan>[];
    if (listPrefix != null && listPrefix.isNotEmpty) {
      spans.add(
        pw.TextSpan(
          text: listPrefix,
          style: pw.TextStyle(
            fontSize: defaultFontSize,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      );
    }

    for (final node in paragraph.children.whereType<XmlElement>()) {
      if (DocxDocument.isWordElement(node, 'r')) {
        _appendWordRunSpans(
          spans,
          node,
          defaultFontSize,
          defaultWeight,
          defaultStyle,
        );
      } else if (DocxDocument.isWordElement(node, 'hyperlink')) {
        for (final child in node.children.whereType<XmlElement>()) {
          if (DocxDocument.isWordElement(child, 'r')) {
            _appendWordRunSpans(
              spans,
              child,
              defaultFontSize,
              defaultWeight,
              defaultStyle,
              isLink: true,
            );
          }
        }
      }
    }

    pw.Widget? textWidget;
    if (spans.isNotEmpty) {
      textWidget = pw.Container(
        width: isTableCell ? null : double.infinity,
        alignment: alignment,
        padding: pw.EdgeInsets.only(
          left: textAlign == pw.TextAlign.left ? leftIndent : 0.0,
          top: spaceBefore > 0 ? spaceBefore : defaultBefore,
          bottom: spaceAfter > 0 ? spaceAfter : defaultAfter,
        ),
        child: pw.RichText(
          text: pw.TextSpan(children: spans),
          textAlign: textAlign,
        ),
      );
    }

    if (overlayDrawings.isNotEmpty) {
      final drawingWidgets = <pw.Widget>[];
      for (final drawing in overlayDrawings) {
        final provider = _safeImage(drawing.bytes);
        if (provider != null) {
          final leftPt = drawing.left * (72.0 / 96.0);
          final topPt = drawing.top * (72.0 / 96.0);
          final widthPt = drawing.width * (72.0 / 96.0);
          final heightPt = drawing.height * (72.0 / 96.0);

          drawingWidgets.add(
            pw.Positioned(
              left: leftPt,
              top: topPt,
              child: pw.Image(
                provider,
                width: widthPt > 0 ? widthPt : null,
                height: heightPt > 0 ? heightPt : null,
                fit: pw.BoxFit.fill,
              ),
            ),
          );
        }
      }

      if (textWidget != null) {
        widgets.add(pw.Stack(children: [textWidget, ...drawingWidgets]));
      } else {
        double maxW = 0;
        double maxH = 0;
        for (final d in overlayDrawings) {
          maxW = math.max(maxW, (d.left + d.width) * (72.0 / 96.0));
          maxH = math.max(maxH, (d.top + d.height) * (72.0 / 96.0));
        }
        widgets.add(
          pw.SizedBox(
            width: isTableCell
                ? (maxW > 0 ? maxW : null)
                : (maxW > 0 ? maxW : double.infinity),
            height: maxH > 0 ? maxH : 20,
            child: pw.Stack(children: drawingWidgets),
          ),
        );
      }
    } else if (textWidget != null) {
      widgets.add(textWidget);
    } else if (inlineImages.isEmpty && !hasPageBreak) {
      widgets.add(pw.SizedBox(height: 6));
    }

    if (hasPageBreak) {
      widgets.add(pw.NewPage());
    }

    return widgets;
  }

  static void _appendWordRunSpans(
    List<pw.InlineSpan> spans,
    XmlElement run,
    double defaultFontSize,
    pw.FontWeight defaultWeight,
    pw.FontStyle defaultStyle, {
    bool isLink = false,
  }) {
    final buffer = StringBuffer();
    for (final child in run.children.whereType<XmlElement>()) {
      if (DocxDocument.isWordElement(child, 't')) {
        buffer.write(child.innerText);
      } else if (DocxDocument.isWordElement(child, 'tab')) {
        buffer.write('    ');
      } else if (DocxDocument.isWordElement(child, 'br') ||
          DocxDocument.isWordElement(child, 'cr')) {
        if (child.getAttribute('w:type') != 'page' &&
            child.getAttribute('type') != 'page') {
          buffer.write('\n');
        }
      }
    }
    final text = buffer.toString();
    if (text.isEmpty) return;

    final rPr = run.children
        .whereType<XmlElement>()
        .where((e) => DocxDocument.isWordElement(e, 'rPr'))
        .firstOrNull;

    var isBold = defaultWeight == pw.FontWeight.bold;
    var isItalic = defaultStyle == pw.FontStyle.italic;
    var isUnderline = isLink;
    var isStrike = false;
    var fontSize = defaultFontSize;
    PdfColor? fontColor = isLink ? PdfColors.blue : null;
    PdfColor? bgColor;

    if (rPr != null) {
      for (final prop in rPr.children.whereType<XmlElement>()) {
        final local = prop.name.local;
        final val = _attr(prop, 'val');
        if (local == 'b') {
          isBold = val != '0' && val != 'false';
        } else if (local == 'i') {
          isItalic = val != '0' && val != 'false';
        } else if (local == 'u') {
          isUnderline = val != 'none' && val != '0';
        } else if (local == 'strike') {
          isStrike = val != '0' && val != 'false';
        } else if (local == 'sz') {
          final halfPt = double.tryParse(val ?? '');
          if (halfPt != null && halfPt > 0) {
            fontSize = halfPt / 2.0;
          }
        } else if (local == 'color') {
          if (val != null && val.isNotEmpty && val != 'auto') {
            fontColor = _color(val);
          }
        } else if (local == 'highlight') {
          if (val != null && val.isNotEmpty && val != 'none') {
            bgColor = _color(val);
          }
        }
      }
    }

    pw.TextDecoration? decoration;
    if (isUnderline && isStrike) {
      decoration = pw.TextDecoration.combine([
        pw.TextDecoration.underline,
        pw.TextDecoration.lineThrough,
      ]);
    } else if (isUnderline) {
      decoration = pw.TextDecoration.underline;
    } else if (isStrike) {
      decoration = pw.TextDecoration.lineThrough;
    }

    spans.add(
      pw.TextSpan(
        text: text,
        style: pw.TextStyle(
          fontSize: fontSize,
          fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
          fontStyle: isItalic ? pw.FontStyle.italic : pw.FontStyle.normal,
          decoration: decoration,
          color: fontColor,
          background: bgColor != null ? pw.BoxDecoration(color: bgColor) : null,
        ),
      ),
    );
  }

  static pw.Widget _buildWordTable(DocxDocument model, XmlElement table) {
    final rows = <pw.TableRow>[];
    final trElements = table.children
        .whereType<XmlElement>()
        .where((e) => DocxDocument.isWordElement(e, 'tr'))
        .toList();

    for (final tr in trElements) {
      final cells = <pw.Widget>[];
      final tcElements = tr.children
          .whereType<XmlElement>()
          .where((e) => DocxDocument.isWordElement(e, 'tc'))
          .toList();

      for (final tc in tcElements) {
        final cellWidgets = <pw.Widget>[];
        final paragraphs = tc.children
            .whereType<XmlElement>()
            .where(DocxDocument.isWordParagraph)
            .toList();

        for (final p in paragraphs) {
          cellWidgets.addAll(_buildWordParagraph(model, p, isTableCell: true));
        }

        final tcPr = tc.children
            .whereType<XmlElement>()
            .where((e) => DocxDocument.isWordElement(e, 'tcPr'))
            .firstOrNull;
        final shd = tcPr?.children
            .whereType<XmlElement>()
            .where((e) => DocxDocument.isWordElement(e, 'shd'))
            .firstOrNull;
        final fill = _attr(shd, 'fill');
        final cellBg = (fill != null && fill != 'auto' && fill != 'none')
            ? _color(fill)
            : null;

        cells.add(
          pw.Container(
            color: cellBg,
            padding: const pw.EdgeInsets.all(5),
            child: cellWidgets.isEmpty
                ? pw.SizedBox(height: 12)
                : pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: cellWidgets,
                  ),
          ),
        );
      }

      if (cells.isNotEmpty) {
        rows.add(pw.TableRow(children: cells));
      }
    }

    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 8),
      child: pw.Table(
        border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
        children: rows,
      ),
    );
  }
}
