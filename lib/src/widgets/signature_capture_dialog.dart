import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';

Future<Uint8List?> showSignatureCaptureDialog(BuildContext context) {
  return showDialog<Uint8List>(
    context: context,
    animationStyle: AppMotion.dialog(context),
    builder: (context) => const SignatureCaptureDialog(),
  );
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

  bool get _hasInk => _strokes.any((stroke) => stroke.length > 1);

  Future<void> _confirm() async {
    if (!_hasInk) return;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Offset.zero & _canvasSize);
    final paint = Paint()
      ..color = Colors.black
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 4;
    for (final stroke in _strokes) {
      if (stroke.length < 2) continue;
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (final point in stroke.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      canvas.drawPath(path, paint);
    }
    final picture = recorder.endRecording();
    final image = await picture.toImage(
      _canvasSize.width.toInt(),
      _canvasSize.height.toInt(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (!mounted || data == null) return;
    Navigator.of(context).pop(Uint8List.fromList(data.buffer.asUint8List()));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Draw signature'),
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
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (details) {
                    setState(() {
                      _activeStroke = [details.localPosition];
                      _strokes.add(_activeStroke!);
                    });
                  },
                  onPanUpdate: (details) =>
                      setState(() => _activeStroke?.add(details.localPosition)),
                  onPanEnd: (_) => _activeStroke = null,
                  child: CustomPaint(
                    painter: _SignaturePainter(_strokes),
                    size: _canvasSize,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'This is a reusable handwritten appearance, not a digital certificate.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => setState(_strokes.clear),
          child: const Text('Clear'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _hasInk ? _confirm : null,
          child: const Text('Use signature'),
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
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) =>
      !identical(oldDelegate.strokes, strokes);
}
