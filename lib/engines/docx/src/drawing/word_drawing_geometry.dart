import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'word_drawing_model.dart';

WordDrawingAnchor? drawingAnchor(
  WordDrawingStroke stroke,
  List<WordDrawingAnchor> anchors,
) => anchors.where((a) => a.owns(stroke)).firstOrNull;

Rect? strokeViewportBounds(
  WordDrawingStroke stroke,
  List<WordDrawingAnchor> anchors,
) {
  final a = drawingAnchor(stroke, anchors);
  if (a == null || stroke.points.isEmpty) return null;
  Rect? result;
  for (final p in stroke.points) {
    final r = Rect.fromCircle(
      center: a.toViewport(p),
      radius: stroke.strokeWidth * a.scale / 2,
    );
    result = result?.expandToInclude(r) ?? r;
  }
  return result;
}

List<Offset> drawingHandles(Rect b) => [
  b.topLeft,
  b.topRight,
  b.bottomLeft,
  b.bottomRight,
];
int? drawingHandleAt(
  WordDrawingModel model,
  List<WordDrawingAnchor> anchors,
  Offset p,
) {
  final s = model.selected;
  final b = s == null ? null : strokeViewportBounds(s, anchors)?.inflate(12);
  if (b == null) return null;
  return drawingHandles(
    b,
  ).indexed.where((e) => (e.$2 - p).distance <= 12).firstOrNull?.$1;
}

String? drawingHitTest(
  WordDrawingModel model,
  List<WordDrawingAnchor> anchors,
  Offset p,
) {
  for (final s in model.strokes.reversed) {
    final a = drawingAnchor(s, anchors);
    if (a == null || (a.pageBounds != null && !a.pageBounds!.contains(p))) {
      continue;
    }
    final pts = s.points.map(a.toViewport).toList();
    final tolerance = 8 + s.strokeWidth * a.scale / 2;
    for (var i = 0; i < pts.length; i++) {
      final start = pts[i], end = pts[math.min(i + 1, pts.length - 1)];
      final v = end - start;
      final t = v.distanceSquared == 0
          ? 0.0
          : (((p - start).dx * v.dx + (p - start).dy * v.dy) /
                    v.distanceSquared)
                .clamp(0.0, 1.0);
      if ((p - (start + v * t)).distance <= tolerance) return s.id;
    }
  }
  return null;
}

/// Uniform scaling around the opposite corner. Width scales with geometry.
void resizeDrawing(
  WordDrawingStroke target,
  WordDrawingStroke original,
  WordDrawingAnchor a,
  Rect originalBounds,
  int handle,
  Offset pointer,
) {
  final handles = drawingHandles(originalBounds);
  final pivot = handles[3 - handle], start = handles[handle] - pivot;
  // Selection padding stays in viewport pixels, outside the geometry transform.
  // Removing it from the pointer keeps the opposite ink/handle corner fixed.
  final padding =
      drawingHandles(originalBounds.inflate(12))[handle] - handles[handle];
  final delta = pointer - padding - pivot;
  final factor =
      ((delta.dx * start.dx + delta.dy * start.dy) / start.distanceSquared)
          .clamp(0.05, math.min(20.0, 100 / original.strokeWidth));
  final fixed = a.toDocument(pivot);
  for (var i = 0; i < target.points.length; i++) {
    target.points[i] = fixed + (original.points[i] - fixed) * factor.toDouble();
  }
  target.strokeWidth = original.strokeWidth * factor.toDouble();
}
