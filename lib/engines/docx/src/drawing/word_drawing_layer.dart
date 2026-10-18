import 'package:flutter/material.dart';
import 'word_drawing_model.dart';
import 'word_drawing_geometry.dart';

/// Put this layer inside the document's scrolling/zooming content tree.
class WordDrawingLayer extends StatelessWidget {
  const WordDrawingLayer({
    super.key,
    required this.model,
    required this.anchors,
    this.current,
    this.showSelection = false,
    this.paintStoredInk = true,
  });
  final WordDrawingModel model;
  final List<WordDrawingAnchor> anchors;
  final WordDrawingStroke? current;
  final bool showSelection, paintStoredInk;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _DrawingPainter(
      model,
      anchors,
      current,
      showSelection,
      paintStoredInk,
    ),
  );
}

Rect? drawingViewportBounds(
  WordDrawingModel model,
  List<WordDrawingAnchor> anchors,
) {
  final selected = model.selected;
  return selected == null
      ? null
      : strokeViewportBounds(selected, anchors)?.inflate(12);
}

class _DrawingPainter extends CustomPainter {
  _DrawingPainter(
    this.model,
    this.anchors,
    this.current,
    this.selected,
    this.paintStoredInk,
  ) : super(repaint: Listenable.merge([model, model.visualChanges]));
  final WordDrawingModel model;
  final List<WordDrawingAnchor> anchors;
  final WordDrawingStroke? current;
  final bool selected;
  final bool paintStoredInk;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    for (final s in [if (paintStoredInk) ...model.strokes, ?current]) {
      final anchor = drawingAnchor(s, anchors);
      if (anchor == null || s.points.isEmpty) continue;
      canvas.save();
      if (anchor.pageBounds != null) canvas.clipRect(anchor.pageBounds!);
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = s.strokeWidth * anchor.scale
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      final points = s.points.map(anchor.toViewport).toList();
      if (points.length == 1) {
        canvas.drawCircle(
          points.first,
          paint.strokeWidth / 2,
          paint..style = PaintingStyle.fill,
        );
      } else {
        final path = Path()..moveTo(points.first.dx, points.first.dy);
        for (final p in points.skip(1)) {
          path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(path, paint);
      }
      canvas.restore();
    }
    final b = drawingViewportBounds(model, anchors);
    if (selected && model.isSelected && b != null) {
      canvas.drawRect(
        b,
        Paint()
          ..color = Colors.blue
          ..style = PaintingStyle.stroke,
      );
      for (final p in [b.topLeft, b.topRight, b.bottomLeft, b.bottomRight]) {
        canvas.drawCircle(p, 5, Paint()..color = Colors.blue);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DrawingPainter oldDelegate) => true;
}
