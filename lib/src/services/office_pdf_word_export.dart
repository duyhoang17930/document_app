part of 'office_pdf_exporter.dart';

final class _OfficeWordPdfExport {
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

    final output = pw.Document(theme: await OfficePdfExporter._theme());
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
            fontColor = OfficePdfExporter._color(val);
          }
        } else if (local == 'highlight') {
          if (val != null && val.isNotEmpty && val != 'none') {
            bgColor = OfficePdfExporter._color(val);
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
            ? OfficePdfExporter._color(fill)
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
