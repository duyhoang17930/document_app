import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'docx_drawing_codec.dart';
import 'word_drawing_model.dart';

Future<List<DrawingPreview>> renderDrawingPreviews(String snapshot) async {
  final model = WordDrawingModel()..restore(snapshot);
  final result = <DrawingPreview>[];
  for (final stroke in model.strokes) {
    final entry = MapEntry(stroke.paragraph, [stroke]);
    Rect? bounds;
    for (final s in entry.value) {
      for (final p in s.points) {
        final r = Rect.fromCircle(center: p, radius: s.strokeWidth / 2 + 1);
        bounds = bounds?.expandToInclude(r) ?? r;
      }
    }
    if (bounds == null) continue;
    final b = bounds;
    final scale = math.min(2.0, 2048 / math.max(b.width, b.height));
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..scale(scale)
      ..translate(-b.left, -b.top);
    for (final s in entry.value) {
      final paint = Paint()
        ..color = s.color
        ..strokeWidth = s.strokeWidth
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (s.points.length == 1) {
        canvas.drawCircle(
          s.points.first,
          s.strokeWidth / 2,
          paint..style = PaintingStyle.fill,
        );
      } else {
        final path = Path()..moveTo(s.points.first.dx, s.points.first.dy);
        for (final p in s.points.skip(1)) {
          path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(path, paint);
      }
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      math.max(1, (b.width * scale).ceil()),
      math.max(1, (b.height * scale).ceil()),
    );
    try {
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('Could not encode drawing preview.');
      result.add(
        DrawingPreview(
          entry.key,
          data.buffer.asUint8List(),
          b.left,
          b.top,
          b.width,
          b.height,
          position: stroke.position,
        ),
      );
    } finally {
      image.dispose();
      picture.dispose();
    }
  }
  return result;
}
