import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
import '../l10n/app_localizations.dart';

Future<Uint8List?> showSignatureCaptureDialog(BuildContext context) {
  return showDialog<Uint8List>(
    context: context,
    animationStyle: AppMotion.dialog(context),
    builder: (context) => const SignatureCaptureDialog(),
  );
}

/// Renders handwritten strokes into a tightly cropped transparent PNG.
///
/// Pointer coordinates come from the dialog's actual display size, which can
/// be much smaller than the canonical export canvas on a phone. Keeping this
/// conversion here makes the PDF signature appearance independent of device
/// size and leaves no opaque background behind the ink.
Future<Uint8List?> renderHandwrittenSignaturePng({
  required List<List<Offset>> strokes,
  required Size displaySize,
  Size canvasSize = const Size(640, 260),
  double strokeWidth = 4,
  double padding = 8,
}) async {
  if (displaySize.width <= 0 ||
      displaySize.height <= 0 ||
      canvasSize.width <= 0 ||
      canvasSize.height <= 0) {
    return null;
  }

  final scaleX = canvasSize.width / displaySize.width;
  final scaleY = canvasSize.height / displaySize.height;
  final scaled = <List<Offset>>[];
  var bounds = Rect.zero;
  var hasInk = false;

  for (final stroke in strokes) {
    if (stroke.length < 2) continue;
    final points = [
      for (final point in stroke) Offset(point.dx * scaleX, point.dy * scaleY),
    ];
    scaled.add(points);
    for (final point in points) {
      final pointRect = Rect.fromCircle(center: point, radius: strokeWidth / 2);
      bounds = hasInk ? bounds.expandToInclude(pointRect) : pointRect;
      hasInk = true;
    }
  }
  if (!hasInk) return null;

  final canvasBounds = Offset.zero & canvasSize;
  bounds = bounds.inflate(padding).intersect(canvasBounds);
  if (bounds.width <= 0 || bounds.height <= 0) return null;

  final outputWidth = bounds.width.ceil().clamp(1, 4096);
  final outputHeight = bounds.height.ceil().clamp(1, 4096);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Offset.zero & bounds.size);
  canvas.translate(-bounds.left, -bounds.top);
  final paint = Paint()
    ..color = Colors.black
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..strokeWidth = strokeWidth;
  for (final stroke in scaled) {
    final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
    for (final point in stroke.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    canvas.drawPath(path, paint);
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(outputWidth, outputHeight);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data == null ? null : Uint8List.fromList(data.buffer.asUint8List());
}

final class SignatureCaptureDialog extends StatefulWidget {
  const SignatureCaptureDialog({super.key});

  @override
  State<SignatureCaptureDialog> createState() => _SignatureCaptureDialogState();
}

final class _SignatureCaptureDialogState extends State<SignatureCaptureDialog> {
  static const _canvasSize = Size(640, 260);
  final List<List<Offset>> _strokes = [];
  List<Offset>? _activeStroke;
  Size _displaySize = _canvasSize;

  bool get _hasInk => _strokes.any((stroke) => stroke.length > 1);

  Future<void> _confirm() async {
    if (!_hasInk) return;
    final bytes = await renderHandwrittenSignaturePng(
      strokes: _strokes,
      displaySize: _displaySize,
      canvasSize: _canvasSize,
    );
    if (!mounted || bytes == null) return;
    Navigator.of(context).pop(bytes);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppDialog(
      title: Text(l10n.signatureDrawTitle),
      content: SizedBox(
        width: 640,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: Theme.of(context).dividerColor),
                borderRadius: BorderRadius.circular(8),
              ),
              child: AspectRatio(
                aspectRatio: _canvasSize.width / _canvasSize.height,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final displaySize = Size(
                      constraints.maxWidth,
                      constraints.maxHeight,
                    );
                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: (details) {
                        setState(() {
                          _displaySize = displaySize;
                          _activeStroke = [details.localPosition];
                          _strokes.add(_activeStroke!);
                        });
                      },
                      onPanUpdate: (details) => setState(
                        () => _activeStroke?.add(details.localPosition),
                      ),
                      onPanEnd: (_) => _activeStroke = null,
                      child: CustomPaint(
                        painter: _SignaturePainter(_strokes),
                        size: displaySize,
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                l10n.signatureDescription,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(_strokes.clear),
          child: Text(l10n.signatureClear),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        FilledButton(
          onPressed: _hasInk ? _confirm : null,
          child: Text(l10n.signatureUse),
        ),
      ],
    );
  }
}

final class _SignaturePainter extends CustomPainter {
  const _SignaturePainter(this.strokes);

  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 3;
    for (final stroke in strokes) {
      if (stroke.length < 2) continue;
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
