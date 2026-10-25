part of 'xlsx_engine.dart';

class _SpreadsheetShapePreview extends StatelessWidget {
  const _SpreadsheetShapePreview({required this.drawing});

  final SpreadsheetDrawingObject drawing;

  Color? _color(String? value) {
    if (value == null) return null;
    final normalized = value.replaceFirst('#', '');
    final hex = normalized.length == 6 ? 'FF$normalized' : normalized;
    final parsed = int.tryParse(hex, radix: 16);
    return parsed == null ? null : Color(parsed);
  }

  @override
  Widget build(BuildContext context) {
    final border = _color(drawing.shapeBorder);
    return Container(
      decoration: BoxDecoration(
        color: _color(drawing.shapeFill),
        border: border == null ? null : Border.all(color: border),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(4),
      child: Text(
        drawing.shapeText ?? '',
        textAlign: TextAlign.center,
        overflow: TextOverflow.clip,
        style: const TextStyle(fontSize: 11, color: Color(0xFF333333)),
      ),
    );
  }
}

class _TwoFingerZoomRecognizer extends OneSequenceGestureRecognizer {
  final Map<int, Offset> _points = {};
  double _startDistance = 0;
  bool _pinching = false;
  VoidCallback? onStart;
  ValueChanged<double>? onUpdate;

  @override
  void addAllowedPointer(PointerDownEvent event) {
    startTrackingPointer(event.pointer, event.transform);
    _points[event.pointer] = event.localPosition;
    if (_points.length == 2) {
      final points = _points.values.toList(growable: false);
      _startDistance = (points[1] - points[0]).distance;
      _pinching = _startDistance > 0;
      if (_pinching) {
        onStart?.call();
        resolve(GestureDisposition.accepted);
      }
    }
  }

  @override
  void handleEvent(PointerEvent event) {
    if (event is PointerMoveEvent && _points.containsKey(event.pointer)) {
      _points[event.pointer] = event.localPosition;
      if (_pinching && _points.length >= 2 && _startDistance > 0) {
        final points = _points.values.take(2).toList(growable: false);
        onUpdate?.call((points[1] - points[0]).distance / _startDistance);
      }
    }
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      _points.remove(event.pointer);
      stopTrackingPointer(event.pointer);
      if (_points.length < 2) {
        _pinching = false;
        _startDistance = 0;
      }
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'two-finger spreadsheet zoom';
}

class _SpreadsheetCellBorderPainter extends CustomPainter {
  const _SpreadsheetCellBorderPainter({
    required this.topStyle,
    required this.topColor,
    required this.rightStyle,
    required this.rightColor,
    required this.bottomStyle,
    required this.bottomColor,
    required this.leftStyle,
    required this.leftColor,
  });

  final String? topStyle, rightStyle, bottomStyle, leftStyle;
  final Color topColor, rightColor, bottomColor, leftColor;

  double _width(String style) => switch (style) {
    'hair' => .5,
    'thin' || 'dotted' || 'dashed' || 'dashDot' || 'dashDotDot' => .8,
    'medium' || 'mediumDashed' || 'mediumDashDot' || 'mediumDashDotDot' => 1.5,
    'thick' || 'double' => 2.5,
    _ => 1,
  };

  void _drawEdge(
    Canvas canvas,
    Offset start,
    Offset end,
    String? style,
    Color color,
  ) {
    if (style == null || style == 'none') return;
    final width = _width(style);
    final paint = Paint()
      ..color = color
      ..strokeWidth = width
      ..style = PaintingStyle.stroke;
    if (style == 'double') {
      final delta = end - start;
      final normal = Offset(-delta.dy, delta.dx);
      final length = normal.distance;
      if (length == 0) return;
      final offset = normal / length * 1.5;
      canvas.drawLine(start + offset, end + offset, paint..strokeWidth = 1);
      canvas.drawLine(start - offset, end - offset, paint);
      return;
    }
    if (!const {
      'dotted',
      'dashed',
      'dashDot',
      'dashDotDot',
      'slantDashDot',
      'mediumDashed',
      'mediumDashDot',
      'mediumDashDotDot',
    }.contains(style)) {
      canvas.drawLine(start, end, paint);
      return;
    }
    final delta = end - start;
    final length = delta.distance;
    if (length == 0) return;
    final direction = delta / length;
    final dot = style == 'dotted';
    final dash =
        const {
          'dashDot',
          'dashDotDot',
          'slantDashDot',
          'mediumDashDot',
          'mediumDashDotDot',
        }.contains(style)
        ? 6.0
        : 5.0;
    final gap = dot ? 3.0 : 3.0;
    var offset = 0.0;
    while (offset < length) {
      final segment = dot ? .1 : math.min(dash, length - offset);
      if (dot) {
        canvas.drawCircle(
          start + direction * offset,
          width / 2,
          Paint()..color = color,
        );
      } else {
        canvas.drawLine(
          start + direction * offset,
          start + direction * (offset + segment),
          paint,
        );
      }
      offset += segment + gap;
      if (style == 'dashDot' ||
          style == 'slantDashDot' ||
          style == 'mediumDashDot') {
        offset += 2;
      }
      if (style == 'dashDotDot' || style == 'mediumDashDotDot') offset += 4;
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    _drawEdge(canvas, Offset.zero, Offset(size.width, 0), topStyle, topColor);
    _drawEdge(
      canvas,
      Offset(size.width, 0),
      Offset(size.width, size.height),
      rightStyle,
      rightColor,
    );
    _drawEdge(
      canvas,
      Offset(0, size.height),
      Offset(size.width, size.height),
      bottomStyle,
      bottomColor,
    );
    _drawEdge(
      canvas,
      Offset.zero,
      Offset(0, size.height),
      leftStyle,
      leftColor,
    );
  }

  @override
  bool shouldRepaint(covariant _SpreadsheetCellBorderPainter oldDelegate) =>
      topStyle != oldDelegate.topStyle ||
      topColor != oldDelegate.topColor ||
      rightStyle != oldDelegate.rightStyle ||
      rightColor != oldDelegate.rightColor ||
      bottomStyle != oldDelegate.bottomStyle ||
      bottomColor != oldDelegate.bottomColor ||
      leftStyle != oldDelegate.leftStyle ||
      leftColor != oldDelegate.leftColor;
}

class _SpreadsheetChartPainter extends CustomPainter {
  const _SpreadsheetChartPainter(this.chart);

  final SpreadsheetChart chart;

  static const _palette = [
    Color(0xFF4472C4),
    Color(0xFFED7D31),
    Color(0xFFA5A5A5),
    Color(0xFFFFC000),
    Color(0xFF5B9BD5),
    Color(0xFF70AD47),
  ];

  Color _color(String? value, int index) {
    if (value == null) return _palette[index % _palette.length];
    final normalized = value.replaceFirst('#', '');
    final hex = normalized.length == 6 ? 'FF$normalized' : normalized;
    final parsed = int.tryParse(hex, radix: 16);
    return parsed == null ? _palette[index % _palette.length] : Color(parsed);
  }

  void _drawText(
    Canvas canvas,
    String text,
    Offset offset,
    double maxWidth, {
    double size = 9,
    Color color = const Color(0xFF555555),
    FontWeight weight = FontWeight.normal,
    String? fontFamily,
  }) {
    if (text.isEmpty || maxWidth <= 0) return;
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size,
          color: color,
          fontWeight: weight,
          fontFamily: fontFamily,
        ),
      ),
      maxLines: 1,
      ellipsis: '…',
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: maxWidth);
    painter.paint(canvas, offset);
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 2 || size.height <= 2 || chart.series.isEmpty) return;
    final bounds = Offset.zero & size;
    canvas.drawRect(bounds, Paint()..color = Colors.white);
    canvas.drawRect(
      bounds,
      Paint()
        ..color = const Color(0xFFD9DEE7)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final titleHeight = chart.title.isEmpty ? 5.0 : 24.0;
    if (chart.title.isNotEmpty) {
      _drawText(
        canvas,
        chart.title,
        const Offset(10, 5),
        size.width - 20,
        size: 12,
        color: const Color(0xFF30343B),
        weight: FontWeight.w600,
        fontFamily: chart.fontFamily,
      );
    }
    final topLegend = chart.showLegend && chart.legendPosition == 't';
    final rightLegend = chart.showLegend && chart.legendPosition == 'r';
    final bottomLegend = chart.showLegend && !topLegend && !rightLegend;
    final plot = Rect.fromLTRB(
      42,
      titleHeight + (topLegend ? 16 : 0),
      size.width - (rightLegend ? 78 : 8),
      size.height - 25 - (bottomLegend ? 17 : 0),
    );
    if (plot.width <= 8 || plot.height <= 8) return;
    final axis = Paint()
      ..color = const Color(0xFFB8BEC8)
      ..strokeWidth = .7;
    final values = chart.series.expand((series) => series.values);
    final minValue = math.min(0, values.reduce(math.min));
    final maxValue = values.reduce(math.max);
    final safeMax = maxValue == minValue ? minValue + 1 : maxValue;
    final valueRange = safeMax - minValue;
    String formatTick(double value) {
      final code = chart.valueFormatCode?.toLowerCase() ?? '';
      if (code.contains('%')) return '${(value * 100).round()}%';
      if (code.contains(r'$') || code.contains('€') || code.contains('£')) {
        final symbol = code.contains('€')
            ? '€'
            : code.contains('£')
            ? '£'
            : r'$';
        return '$symbol${value.round()}';
      }
      return value.round().toString();
    }

    if (chart.showMajorGridlines) {
      for (var step = 0; step <= 4; step++) {
        final y = plot.bottom - plot.height * step / 4;
        canvas.drawLine(
          Offset(plot.left, y),
          Offset(plot.right, y),
          Paint()
            ..color = step == 0
                ? const Color(0xFFB8BEC8)
                : const Color(0xFFE6E9EF)
            ..strokeWidth = .7,
        );
        _drawText(
          canvas,
          formatTick(minValue + valueRange * step / 4),
          Offset(1, y - 5),
          plot.left - 5,
          size: 7,
          fontFamily: chart.fontFamily,
        );
      }
    }
    canvas.drawLine(
      Offset(plot.left, plot.top),
      Offset(plot.left, plot.bottom),
      axis,
    );
    canvas.drawLine(
      Offset(plot.left, plot.bottom),
      Offset(plot.right, plot.bottom),
      axis,
    );

    String kindOf(SpreadsheetChartSeries series) => series.kind ?? chart.kind;
    final pieSeries = chart.series.where(
      (series) => kindOf(series) == 'pie' || kindOf(series) == 'doughnut',
    );
    if (pieSeries.isNotEmpty && chart.series.length == 1) {
      final pie = pieSeries.first;
      final values = chart.series.first.values
          .map((value) => value.abs())
          .toList();
      final sum = values.fold<double>(0, (total, value) => total + value);
      if (sum <= 0) return;
      final diameter = math.min(plot.width, plot.height) * .9;
      final rect = Rect.fromCenter(
        center: plot.center,
        width: diameter,
        height: diameter,
      );
      var start = -math.pi / 2;
      for (final (index, value) in values.indexed) {
        final sweep = value / sum * math.pi * 2;
        canvas.drawArc(
          rect,
          start,
          sweep,
          true,
          Paint()..color = _color(pie.color, index),
        );
        start += sweep;
      }
      if (chart.kind == 'doughnut') {
        canvas.drawCircle(
          rect.center,
          diameter * .22,
          Paint()..color = Colors.white,
        );
      }
    } else {
      final categoryCount = chart.series
          .map((series) => series.values.length)
          .reduce(math.max);
      final slotWidth = plot.width / categoryCount;
      final barSeries = chart.series
          .where((series) => kindOf(series) == 'bar')
          .toList();
      final columnSeries = chart.series
          .where((series) => kindOf(series) == 'column')
          .toList();
      final lineSeries = chart.series
          .where(
            (series) =>
                const {'line', 'scatter', 'area'}.contains(kindOf(series)),
          )
          .toList();
      if (barSeries.isNotEmpty) {
        final rowHeight = plot.height / categoryCount;
        for (var category = 0; category < categoryCount; category++) {
          final groupHeight = rowHeight * .72;
          final barHeight = groupHeight / barSeries.length;
          for (var index = 0; index < barSeries.length; index++) {
            final values = barSeries[index].values;
            if (category >= values.length) continue;
            final zeroX = plot.left + plot.width * (0 - minValue) / valueRange;
            final valueX =
                plot.left +
                plot.width * (values[category] - minValue) / valueRange;
            canvas.drawRect(
              Rect.fromLTWH(
                math.min(zeroX, valueX),
                plot.top + category * rowHeight + index * barHeight,
                (valueX - zeroX).abs(),
                math.max(1, barHeight - 1),
              ),
              Paint()..color = _color(barSeries[index].color, index),
            );
          }
        }
      }
      if (columnSeries.isNotEmpty) {
        final slotWidth = plot.width / categoryCount;
        final groupWidth = slotWidth * .76;
        final columnWidth = groupWidth / columnSeries.length;
        for (var category = 0; category < categoryCount; category++) {
          for (final (index, series) in columnSeries.indexed) {
            if (category >= series.values.length) continue;
            final zeroY =
                plot.bottom - plot.height * (0 - minValue) / valueRange;
            final valueY =
                plot.bottom -
                plot.height * (series.values[category] - minValue) / valueRange;
            canvas.drawRect(
              Rect.fromLTRB(
                plot.left +
                    category * slotWidth +
                    (slotWidth - groupWidth) / 2 +
                    index * columnWidth,
                math.min(zeroY, valueY),
                plot.left +
                    category * slotWidth +
                    (slotWidth - groupWidth) / 2 +
                    (index + 1) * columnWidth -
                    1,
                math.max(zeroY, valueY),
              ),
              Paint()..color = _color(series.color, index),
            );
          }
        }
      }
      for (final (seriesIndex, series) in lineSeries.indexed) {
        if (series.values.isEmpty) continue;
        final path = Path();
        final points = <Offset>[];
        for (final (index, value) in series.values.indexed) {
          final x =
              plot.left +
              (series.values.length <= 1
                  ? plot.width / 2
                  : plot.width * index / (series.values.length - 1));
          final y = plot.bottom - plot.height * (value - minValue) / valueRange;
          final point = Offset(x, y);
          points.add(point);
          if (index == 0) {
            path.moveTo(x, y);
          } else {
            path.lineTo(x, y);
          }
        }
        final color = _color(series.color, seriesIndex);
        if (kindOf(series) == 'area' && points.isNotEmpty) {
          final area = Path.from(path)
            ..lineTo(points.last.dx, plot.bottom)
            ..lineTo(points.first.dx, plot.bottom)
            ..close();
          canvas.drawPath(area, Paint()..color = color.withValues(alpha: .18));
        }
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..strokeWidth = 2
            ..style = PaintingStyle.stroke,
        );
        for (final point in points) {
          canvas.drawCircle(point, 2.2, Paint()..color = color);
        }
      }
      for (var category = 0; category < categoryCount; category++) {
        if (category < chart.categories.length) {
          _drawText(
            canvas,
            chart.categories[category],
            Offset(plot.left + category * slotWidth, plot.bottom + 3),
            slotWidth,
            size: 7,
            fontFamily: chart.fontFamily,
          );
        }
      }
      if (chart.categoryAxisTitle.isNotEmpty) {
        _drawText(
          canvas,
          chart.categoryAxisTitle,
          Offset(plot.left, size.height - (bottomLegend ? 28 : 10)),
          plot.width,
          size: 8,
          fontFamily: chart.fontFamily,
        );
      }
      if (chart.valueAxisTitle.isNotEmpty) {
        canvas.save();
        canvas.translate(9, plot.center.dy);
        canvas.rotate(-math.pi / 2);
        _drawText(
          canvas,
          chart.valueAxisTitle,
          Offset(-plot.height / 2, -4),
          plot.height,
          size: 8,
          fontFamily: chart.fontFamily,
        );
        canvas.restore();
      }
    }
    if (chart.showLegend) {
      final legendY = topLegend ? titleHeight : size.height - 13;
      var x = rightLegend ? size.width - 72 : 8.0;
      for (final (index, series) in chart.series.indexed) {
        final labelWidth = rightLegend
            ? 70.0
            : size.width / chart.series.length;
        final itemY = rightLegend ? legendY + index * 13 : legendY;
        canvas.drawRect(
          Rect.fromLTWH(x, itemY + 2, 8, 8),
          Paint()..color = _color(series.color, index),
        );
        _drawText(
          canvas,
          series.name,
          Offset(x + 11, itemY),
          labelWidth - 12,
          size: 7,
          fontFamily: chart.fontFamily,
        );
        if (rightLegend) {
          x = size.width - 72;
        } else {
          x += labelWidth;
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SpreadsheetChartPainter oldDelegate) =>
      !identical(oldDelegate.chart, chart);
}
