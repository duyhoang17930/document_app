import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';

/// Lightweight native-geometry preview, not a replacement for PowerPoint layout.
class ShapePreview extends CustomPainter {
  ShapePreview(
    this.preset,
    this.color, {
    this.fillColor,
    this.strokeWidth = 2,
    this.customPathData,
  }) : _customPath = _parsePath(customPathData);

  final Color? fillColor;
  final double strokeWidth;
  final String preset;
  final Color color;
  final Float64List? customPathData;
  final Path? _customPath;
  static final Expando<Path> _pathCache = Expando<Path>();

  static Path? _parsePath(Float64List? source) {
    if (source == null || source.isEmpty) return null;
    final cached = _pathCache[source];
    if (cached != null) return cached;
    final path = Path();
    var i = 0;
    while (i < source.length) {
      switch (source[i++].toInt()) {
        case 0:
          path.moveTo(source[i++], source[i++]);
        case 1:
          path.lineTo(source[i++], source[i++]);
        case 2:
          path.cubicTo(
            source[i++],
            source[i++],
            source[i++],
            source[i++],
            source[i++],
            source[i++],
          );
        case 3:
          path.quadraticBezierTo(
            source[i++],
            source[i++],
            source[i++],
            source[i++],
          );
        case 4:
          path.close();
        default:
          throw const FormatException('Unknown DrawingML path command');
      }
    }
    _pathCache[source] = path;
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    final path = _customPath ?? Path();
    void polygon(List<Offset> points) {
      path.addPolygon(
        points
            .map((p) => Offset(p.dx * size.width, p.dy * size.height))
            .toList(),
        true,
      );
    }

    if (_customPath != null) {
      canvas.save();
      canvas.scale(size.width, size.height);
      canvas.drawPath(
        path,
        Paint()
          ..color = fillColor ?? color.withValues(alpha: .15)
          ..style = PaintingStyle.fill,
      );
      if (strokeWidth > 0) {
        canvas.drawPath(
          path,
          Paint()
            ..color = color
            ..style = PaintingStyle.stroke
            ..strokeWidth = strokeWidth / ((size.width + size.height) / 2),
        );
      }
      canvas.restore();
      return;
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
      strokeWidth != oldDelegate.strokeWidth ||
      customPathData != oldDelegate.customPathData;
}

/// Clips a photo to its inherited DrawingML geometry before slide transforms.
class PresentationPictureClipper extends CustomClipper<Path> {
  const PresentationPictureClipper({this.customPathData, this.preset = 'rect'});
  final Float64List? customPathData;
  final String preset;

  @override
  Path getClip(Size size) {
    final custom = ShapePreview._parsePath(customPathData);
    if (custom != null) {
      return custom.transform(
        Matrix4.diagonal3Values(size.width, size.height, 1).storage,
      );
    }
    final rect = Offset.zero & size;
    if (preset == 'ellipse') return Path()..addOval(rect);
    if (preset == 'roundRect') {
      return Path()..addRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(size.shortestSide / 6)),
      );
    }
    return Path()..addRect(rect);
  }

  @override
  bool shouldReclip(PresentationPictureClipper oldClipper) =>
      customPathData != oldClipper.customPathData ||
      preset != oldClipper.preset;
}
