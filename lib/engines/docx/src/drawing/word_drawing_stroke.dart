import 'package:flutter/material.dart';

class WordDrawingStroke {
  WordDrawingStroke({
    required this.points,
    required this.color,
    required this.strokeWidth,
    this.paragraph = 'index:0',
    String? id,
    this.position = 0,
  }) : id = id ?? 'ink-${DateTime.now().microsecondsSinceEpoch}-${_next++}';
  static int _next = 0;
  final String id;
  final List<Offset> points;
  Color color;
  double strokeWidth;
  final String paragraph;

  /// Character offset within the paragraph: identifies a fragment after reflow.
  final int position;
  WordDrawingStroke copy() => WordDrawingStroke(
    id: id,
    points: List.of(points),
    color: color,
    strokeWidth: strokeWidth,
    paragraph: paragraph,
    position: position,
  );
  Map<String, Object> toJson() => {
    'id': id,
    'paragraph': paragraph,
    'position': position,
    'color': color.toARGB32(),
    'width': strokeWidth,
    'points': points.map((p) => [p.dx, p.dy]).toList(),
  };
  factory WordDrawingStroke.fromJson(
    Map<String, dynamic> json, {
    String? legacyId,
  }) {
    double number(Object? value) {
      if (value is! num || !value.isFinite || value.abs() > 100000) {
        throw const FormatException('Invalid drawing coordinate.');
      }
      return value.toDouble();
    }

    final points = json['points'] as List;
    final width = number(json['width']);
    final color = json['color'], paragraph = json['paragraph'];
    final id = json['id'] ?? legacyId;
    final position = json['position'] ?? 0;
    if (color is! int ||
        color < 0 ||
        color > 0xffffffff ||
        paragraph is! String ||
        paragraph.isEmpty ||
        paragraph.length > 128 ||
        id is! String ||
        id.isEmpty ||
        id.length > 128 ||
        position is! int ||
        position < 0 ||
        points.any((p) => p is! List || p.length != 2) ||
        points.isEmpty ||
        points.length > 100000 ||
        width <= 0 ||
        width > 100) {
      throw const FormatException('Invalid drawing stroke.');
    }
    return WordDrawingStroke(
      id: id,
      paragraph: paragraph,
      position: position,
      color: Color(color),
      strokeWidth: width,
      points: points.map((p) => Offset(number(p[0]), number(p[1]))).toList(),
    );
  }
}

class WordDrawingAnchor {
  const WordDrawingAnchor(
    this.id,
    this.bounds,
    this.scale, {
    this.page,
    this.pageBounds,
    this.position = 0,
    this.endPosition,
    this.hitBounds,
  });
  final String id;
  final Rect bounds;
  final double scale;
  final int? page;
  final Rect? pageBounds, hitBounds;
  final int position;
  final int? endPosition;
  bool owns(WordDrawingStroke stroke) =>
      id == stroke.paragraph &&
      stroke.position >= position &&
      (endPosition == null || stroke.position < endPosition!);
  Offset toDocument(Offset point) => (point - bounds.topLeft) / scale;
  Offset toViewport(Offset point) => bounds.topLeft + point * scale;
}
