import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Lightweight native-geometry preview, not a replacement for PowerPoint layout.
class ShapePreview extends CustomPainter {
  const ShapePreview(
    this.preset,
    this.color, {
    this.fillColor,
    this.strokeWidth = 2,
  });
  final Color? fillColor;
  final double strokeWidth;
  final String preset;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    final path = Path();
    void polygon(List<Offset> points) {
      path.addPolygon(
        points
            .map((p) => Offset(p.dx * size.width, p.dy * size.height))
            .toList(),
        true,
      );
    }

    switch (preset) {
      case 'ellipse':
        path.addOval(box);
      case 'diamond':
        polygon(const [
          Offset(.5, 0),
          Offset(1, .5),
          Offset(.5, 1),
          Offset(0, .5),
        ]);
      case 'triangle':
        polygon(const [Offset(.5, 0), Offset(1, 1), Offset(0, 1)]);
      case 'pentagon':
      case 'star5':
        final count = preset == 'star5' ? 10 : 5;
        polygon(
          List.generate(count, (i) {
            final angle = -math.pi / 2 + i * 2 * math.pi / count;
            final radius = preset == 'star5' && i.isOdd ? .22 : .5;
            return Offset(
              .5 + radius * math.cos(angle),
              .5 + radius * math.sin(angle),
            );
          }),
        );
      case 'rightArrow':
        polygon(const [
          Offset(0, .3),
          Offset(.65, .3),
          Offset(.65, 0),
          Offset(1, .5),
          Offset(.65, 1),
          Offset(.65, .7),
          Offset(0, .7),
        ]);
      case 'leftRightArrow':
        polygon(const [
          Offset(0, .5),
          Offset(.3, 0),
          Offset(.3, .3),
          Offset(.7, .3),
          Offset(.7, 0),
          Offset(1, .5),
          Offset(.7, 1),
          Offset(.7, .7),
          Offset(.3, .7),
          Offset(.3, 1),
        ]);
      case 'line':
        path.moveTo(0, size.height);
        path.lineTo(size.width, 0);
      case 'roundRect':
      case 'wedgeRoundRectCallout':
        path.addRRect(RRect.fromRectAndRadius(box, const Radius.circular(12)));
      default:
        path.addRect(box);
    }
    if (preset != 'line') {
      canvas.drawPath(
        path,
        Paint()..color = (fillColor ?? color.withValues(alpha: .15)),
      );
    }
    if (strokeWidth > 0) {
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = strokeWidth,
      );
    }
  }

  @override
  bool shouldRepaint(covariant ShapePreview oldDelegate) =>
      preset != oldDelegate.preset ||
      color != oldDelegate.color ||
      fillColor != oldDelegate.fillColor ||
      strokeWidth != oldDelegate.strokeWidth;
}
