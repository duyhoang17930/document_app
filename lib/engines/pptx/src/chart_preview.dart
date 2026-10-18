import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'presentation_document.dart';

/// Shared offline chart renderer for slide preview and PDF export.
class PresentationChartPainter extends CustomPainter {
  const PresentationChartPainter(this.chart);
  final PresentationChart chart;
  static const colors = [
    Color(0xff4472c4),
    Color(0xffed7d31),
    Color(0xff70ad47),
    Color(0xffffc000),
    Color(0xffa5a5a5),
  ];
  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    void label(String text, Offset point, {double width = 80}) {
      final p = TextPainter(
        text: TextSpan(
          text: text,
          style: const TextStyle(color: Colors.black, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 2,
      )..layout(maxWidth: width.clamp(1, size.width));
      p.paint(canvas, point);
    }

    final values = chart.series
        .expand((s) => s)
        .where((v) => v.isFinite)
        .toList();
    if (values.isEmpty) {
      label('Chart has no cached values', Offset.zero, width: size.width);
      return;
    }
    if (chart.kind.contains('pie') || chart.kind.contains('doughnut')) {
      final series = chart.series.first;
      final total = series.fold<double>(
        0,
        (a, b) => a + (b.isFinite ? b.abs() : 0),
      );
      if (total == 0) return;
      final radius = math.min(size.width * .32, size.height * .42);
      final center = Offset(size.width * .35, size.height * .5);
      var start = -math.pi / 2;
      for (var i = 0; i < series.length; i++) {
        if (!series[i].isFinite) continue;
        final sweep = series[i].abs() / total * math.pi * 2;
        canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius),
          start,
          sweep,
          true,
          Paint()..color = colors[i % colors.length],
        );
        label(
          '${i < chart.categories.length ? chart.categories[i] : i + 1}: ${series[i]}',
          Offset(size.width * .7, i * 24.0),
          width: size.width * .3,
        );
        start += sweep;
      }
      if (chart.kind.contains('doughnut')) {
        canvas.drawCircle(center, radius * .5, Paint()..color = Colors.white);
      }
      return;
    }
    final rect = Rect.fromLTRB(
      38,
      20,
      math.max(39, size.width - 10),
      math.max(21, size.height - 44),
    );
    final low = math.min(0.0, values.reduce(math.min)),
        high = math.max(1.0, values.reduce(math.max));
    double y(double value) =>
        rect.bottom - (value - low) / (high - low) * rect.height;
    final count = chart.series.map((s) => s.length).reduce(math.max);
    final step = rect.width / math.max(1, count);
    canvas.drawLine(
      Offset(rect.left, y(0)),
      Offset(rect.right, y(0)),
      Paint()..color = Colors.grey,
    );
    label(high.toStringAsPrecision(3), Offset(0, rect.top), width: 35);
    label(low.toStringAsPrecision(3), Offset(0, rect.bottom - 10), width: 35);
    for (var si = 0; si < chart.series.length; si++) {
      final series = chart.series[si];
      final color = colors[si % colors.length];
      final path = Path();
      var connected = false;
      for (var i = 0; i < series.length; i++) {
        if (!series[i].isFinite) {
          connected = false;
          continue;
        }
        final x = rect.left + step * (i + .5), value = series[i];
        if (chart.kind.contains('bar')) {
          final width = step * .8 / chart.series.length;
          canvas.drawRect(
            Rect.fromLTRB(
              rect.left + step * i + step * .1 + width * si,
              math.min(y(0), y(value)),
              rect.left + step * i + step * .1 + width * (si + 1),
              math.max(y(0), y(value)),
            ),
            Paint()..color = color,
          );
        } else {
          if (!connected) {
            path.moveTo(x, y(value));
          } else {
            path.lineTo(x, y(value));
          }
          connected = true;
          canvas.drawCircle(Offset(x, y(value)), 2, Paint()..color = color);
        }
        if (si == 0 && i < chart.categories.length) {
          label(
            chart.categories[i],
            Offset(rect.left + step * i, rect.bottom + 4),
            width: step,
          );
        }
      }
      if (!chart.kind.contains('bar')) {
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
      if (si < chart.names.length && chart.names[si].isNotEmpty) {
        label(chart.names[si], Offset(rect.left + si * 85, 0));
      }
    }
  }

  @override
  bool shouldRepaint(covariant PresentationChartPainter oldDelegate) =>
      oldDelegate.chart != chart;
}
