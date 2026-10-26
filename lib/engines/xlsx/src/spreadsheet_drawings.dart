part of 'spreadsheet_document.dart';

extension _SpreadsheetDrawings on SpreadsheetDocument {
  List<SpreadsheetDrawingObject> get drawingObjects =>
      _drawingCache.putIfAbsent(_sheetPart, _readDrawingObjects);

  List<SpreadsheetDrawingObject> _readDrawingObjects() {
    final sheetRels = _relsPart(_sheetPart);
    if (!_package.partNames.contains(sheetRels)) return const [];
    final sheetRelationships = _relationships(sheetRels);
    final drawingRelationship = _readXml(sheetRels).rootElement.childElements
        .where(
          (element) => (_attribute(element, 'Type') ?? '').endsWith('/drawing'),
        )
        .firstOrNull;
    final drawingId = _attribute(drawingRelationship, 'Id');
    final drawing = drawingId == null ? null : sheetRelationships[drawingId];
    if (drawing == null || !_package.partNames.contains(drawing)) {
      return const [];
    }

    final drawingRelationships = _relationships(_relsPart(drawing));
    final root = _readXml(drawing).rootElement;
    final result = <SpreadsheetDrawingObject>[];
    for (final anchor in root.descendants.whereType<XmlElement>()) {
      final kind = anchor.name.local;
      if (!{
        'twoCellAnchor',
        'oneCellAnchor',
        'absoluteAnchor',
      }.contains(kind)) {
        continue;
      }
      final from = _anchorMarker(_child(anchor, 'from'));
      final to = _anchorMarker(_child(anchor, 'to'));
      final position = _child(anchor, 'pos');
      final extent = _child(anchor, 'ext');
      final absolute = kind == 'absoluteAnchor';
      final absoluteLeft = absolute ? _drawingNumber(position, 'x') : null;
      final absoluteTop = absolute ? _drawingNumber(position, 'y') : null;
      final absoluteWidth = absolute || kind == 'oneCellAnchor'
          ? _drawingNumber(extent, 'cx')
          : 0.0;
      final absoluteHeight = absolute || kind == 'oneCellAnchor'
          ? _drawingNumber(extent, 'cy')
          : 0.0;
      final effectiveFrom = from ?? (column: 0, row: 0, dx: 0.0, dy: 0.0);
      final effectiveTo =
          to ??
          (
            column: effectiveFrom.column,
            row: effectiveFrom.row,
            dx: effectiveFrom.dx + absoluteWidth / 9525,
            dy: effectiveFrom.dy + absoluteHeight / 9525,
          );

      Uint8List? image;
      SpreadsheetChart? chart;
      final picture = anchor.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'blip')
          .firstOrNull;
      final embed = picture?.attributes
          .where((attribute) => attribute.name.local == 'embed')
          .map((attribute) => attribute.value)
          .firstOrNull;
      final imagePart = embed == null ? null : drawingRelationships[embed];
      if (imagePart != null && _package.partNames.contains(imagePart)) {
        image = _package.partBytesView(imagePart);
      }

      final chartElement = anchor.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'chart')
          .firstOrNull;
      final chartId = chartElement?.attributes
          .where((attribute) => attribute.name.local == 'id')
          .map((attribute) => attribute.value)
          .firstOrNull;
      final chartPart = chartId == null ? null : drawingRelationships[chartId];
      if (chartPart != null && _package.partNames.contains(chartPart)) {
        chart = _readChart(chartPart);
      }
      final shape = anchor.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'sp')
          .firstOrNull;
      final shapeText = shape?.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 't')
          .map((element) => element.innerText)
          .join();
      final shapeProperties = _child(shape, 'spPr');
      final shapeFill = _SpreadsheetStyles(this)._styleColor(
        shapeProperties?.descendants
            .whereType<XmlElement>()
            .where(
              (element) =>
                  element.name.local == 'srgbClr' ||
                  element.name.local == 'schemeClr' ||
                  element.name.local == 'sysClr',
            )
            .firstOrNull,
      );
      final shapeLine = shapeProperties?.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == 'ln')
          .firstOrNull;
      final shapeBorder = _SpreadsheetStyles(this)._styleColor(
        shapeLine?.descendants
            .whereType<XmlElement>()
            .where(
              (element) =>
                  element.name.local == 'srgbClr' ||
                  element.name.local == 'schemeClr' ||
                  element.name.local == 'sysClr',
            )
            .firstOrNull,
      );
      if (image == null && chart == null && shape == null) {
        continue;
      }
      result.add(
        SpreadsheetDrawingObject(
          fromColumn: effectiveFrom.column,
          fromRow: effectiveFrom.row,
          fromColumnOffset: effectiveFrom.dx,
          fromRowOffset: effectiveFrom.dy,
          toColumn: effectiveTo.column,
          toRow: effectiveTo.row,
          toColumnOffset: effectiveTo.dx,
          toRowOffset: effectiveTo.dy,
          absoluteLeft: absoluteLeft == null ? null : absoluteLeft / 9525,
          absoluteTop: absoluteTop == null ? null : absoluteTop / 9525,
          absoluteWidth: absolute ? absoluteWidth / 9525 : null,
          absoluteHeight: absolute ? absoluteHeight / 9525 : null,
          image: image,
          chart: chart,
          shapeText: shapeText,
          shapeFill: shapeFill,
          shapeBorder: shapeBorder,
        ),
      );
    }
    return List.unmodifiable(result);
  }

  Map<String, String> _relationships(String relsPart) {
    if (!_package.partNames.contains(relsPart)) return const {};
    final basePart = relsPart
        .replaceFirst('/_rels/', '/')
        .replaceFirst(RegExp(r'\.rels$'), '');
    return {
      for (final relation in _readXml(relsPart).rootElement.childElements)
        if (relation.name.local == 'Relationship' &&
            _attribute(relation, 'Id') != null &&
            _attribute(relation, 'Target') != null &&
            _attribute(relation, 'TargetMode') != 'External')
          _attribute(relation, 'Id')!: _resolvePartTarget(
            basePart,
            _attribute(relation, 'Target')!,
          ),
    };
  }

  String _relsPart(String part) {
    final slash = part.lastIndexOf('/');
    final directory = slash < 0 ? '' : part.substring(0, slash + 1);
    final name = slash < 0 ? part : part.substring(slash + 1);
    return '${directory}_rels/$name.rels';
  }

  String _resolvePartTarget(String sourcePart, String target) {
    final path = target.replaceAll('\\', '/');
    final parts = <String>[];
    if (!path.startsWith('/')) {
      parts.addAll(sourcePart.split('/')..removeLast());
    }
    for (final part in path.split('/')) {
      if (part.isEmpty || part == '.') continue;
      if (part == '..') {
        if (parts.isNotEmpty) parts.removeLast();
      } else {
        parts.add(part);
      }
    }
    return parts.join('/');
  }

  ({int column, int row, double dx, double dy})? _anchorMarker(
    XmlElement? marker,
  ) {
    if (marker == null) return null;
    final column = int.tryParse(_child(marker, 'col')?.innerText ?? '');
    final row = int.tryParse(_child(marker, 'row')?.innerText ?? '');
    if (column == null || row == null) return null;
    return (
      column: column,
      row: row,
      dx: _drawingNumber(marker, 'colOff') / 9525,
      dy: _drawingNumber(marker, 'rowOff') / 9525,
    );
  }

  double _drawingNumber(XmlElement? parent, String name) =>
      double.tryParse(_child(parent, name)?.innerText ?? '') ?? 0;

  SpreadsheetChart? _readChart(String part) {
    final root = _readXml(part).rootElement;
    final plot = root.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'plotArea')
        .firstOrNull;
    if (plot == null) return null;
    final chartTypes = plot.childElements
        .where(
          (element) => const {
            'barChart',
            'lineChart',
            'areaChart',
            'pieChart',
            'doughnutChart',
            'scatterChart',
          }.contains(element.name.local),
        )
        .toList();
    if (chartTypes.isEmpty) return null;
    final title =
        root.descendants
            .whereType<XmlElement>()
            .where((element) => element.name.local == 'title')
            .firstOrNull
            ?.descendants
            .whereType<XmlElement>()
            .where((element) => element.name.local == 't')
            .map((element) => element.innerText)
            .join() ??
        '';
    List<String> cachedValues(XmlElement? node, String cacheName) {
      final cache = node?.descendants
          .whereType<XmlElement>()
          .where((element) => element.name.local == cacheName)
          .firstOrNull;
      final points =
          cache?.childElements
              .where((element) => element.name.local == 'pt')
              .toList(growable: true) ??
          <XmlElement>[];
      points.sort(
        (a, b) => (int.tryParse(_attribute(a, 'idx') ?? '') ?? 0).compareTo(
          int.tryParse(_attribute(b, 'idx') ?? '') ?? 0,
        ),
      );
      final pointCount =
          int.tryParse(_attribute(cache, 'ptCount') ?? '') ??
          ((int.tryParse(_attribute(points.lastOrNull, 'idx') ?? '') ?? -1) +
              1);
      if (pointCount <= 0 || pointCount > 100000) return [];
      final values = List.filled(pointCount, '');
      for (final point in points) {
        final index = int.tryParse(_attribute(point, 'idx') ?? '');
        if (index == null || index < 0 || index >= pointCount) continue;
        values[index] =
            point.descendants
                .whereType<XmlElement>()
                .where((element) => element.name.local == 'v')
                .firstOrNull
                ?.innerText ??
            '';
      }
      return values;
    }

    String? cachedFormatCode(XmlElement? node, String cacheName) => node
        ?.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == cacheName)
        .firstOrNull
        ?.childElements
        .where((element) => element.name.local == 'formatCode')
        .map((element) => element.innerText)
        .firstOrNull;

    final categories = <String>[];
    final series = <SpreadsheetChartSeries>[];
    String kindFor(XmlElement chartType) => chartType.name.local == 'barChart'
        ? (_child(chartType, 'barDir')?.getAttribute('val') == 'bar'
              ? 'bar'
              : 'column')
        : chartType.name.local.replaceFirst('Chart', '').toLowerCase();
    for (final (chartGroup, chartType) in chartTypes.indexed) {
      final grouping =
          _attribute(_child(chartType, 'grouping'), 'val') ?? 'standard';
      final seriesNodes = chartType.childElements.where(
        (element) => element.name.local == 'ser',
      );
      for (final (index, node) in seriesNodes.indexed) {
        final tx = _child(node, 'tx');
        final categoryNode = _child(node, 'cat') ?? _child(node, 'xVal');
        final valueNode = _child(node, 'val') ?? _child(node, 'yVal');
        var categoryCache = cachedValues(categoryNode, 'strCache').isNotEmpty
            ? cachedValues(categoryNode, 'strCache')
            : cachedValues(categoryNode, 'numCache');
        final categoryFormat = cachedFormatCode(categoryNode, 'numCache');
        if (categoryFormat != null &&
            (categoryFormat.contains('d') || categoryFormat.contains('y'))) {
          categoryCache = [
            for (final value in categoryCache)
              if (double.tryParse(value) case final serial?)
                DateTime(1899, 12, 30)
                    .add(Duration(days: serial.floor()))
                    .toIso8601String()
                    .substring(5, 10)
              else
                value,
          ];
        }
        if (categories.isEmpty) categories.addAll(categoryCache);
        final values = cachedValues(
          valueNode,
          'numCache',
        ).map((value) => double.tryParse(value) ?? double.nan).toList();
        if (values.isEmpty) continue;
        final name =
            cachedValues(tx, 'strCache').firstOrNull ?? 'Series ${index + 1}';
        final colorNode = node.descendants
            .whereType<XmlElement>()
            .where(
              (element) =>
                  element.name.local == 'srgbClr' ||
                  element.name.local == 'schemeClr' ||
                  element.name.local == 'sysClr',
            )
            .firstOrNull;
        series.add(
          SpreadsheetChartSeries(
            name: name,
            values: values,
            color: _SpreadsheetStyles(this)._styleColor(colorNode),
            kind: kindFor(chartType),
            grouping: grouping,
            chartGroup: chartGroup,
          ),
        );
      }
    }
    if (series.isEmpty) return null;
    final valueAxis = plot.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'valAx')
        .firstOrNull;
    final categoryAxis = plot.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'catAx')
        .firstOrNull;
    String axisTitle(XmlElement? axis) =>
        axis?.descendants
            .whereType<XmlElement>()
            .where((element) => element.name.local == 'title')
            .firstOrNull
            ?.descendants
            .whereType<XmlElement>()
            .where((element) => element.name.local == 't')
            .map((element) => element.innerText)
            .join() ??
        '';
    final numberFormat = valueAxis?.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'numFmt')
        .firstOrNull
        ?.getAttribute('formatCode');
    final legend = root.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'legend')
        .firstOrNull;
    final fontThemeToken = root.descendants
        .whereType<XmlElement>()
        .where((element) => element.name.local == 'latin')
        .map((element) => _attribute(element, 'typeface'))
        .whereType<String>()
        .firstOrNull;
    final fontFamily = fontThemeToken?.startsWith('+mn-') == true
        ? _SpreadsheetStyles(this)._themeFont(false)
        : fontThemeToken?.startsWith('+mj-') == true
        ? _SpreadsheetStyles(this)._themeFont(true)
        : fontThemeToken;
    return SpreadsheetChart(
      kind: series.first.kind ?? kindFor(chartTypes.first),
      title: title,
      categories: categories,
      series: series,
      showLegend: legend != null,
      legendPosition: _attribute(_child(legend, 'legendPos'), 'val') ?? 'b',
      valueFormatCode: numberFormat,
      categoryAxisTitle: axisTitle(categoryAxis),
      valueAxisTitle: axisTitle(valueAxis),
      showMajorGridlines:
          valueAxis?.childElements.any(
            (element) => element.name.local == 'majorGridlines',
          ) ??
          true,
      fontFamily: fontFamily,
    );
  }
}
