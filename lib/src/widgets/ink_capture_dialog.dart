import 'package:flutter/material.dart';

Future<List<List<Offset>>?> showInkCaptureDialog(BuildContext context) {
  return showDialog<List<List<Offset>>>(
    context: context,
    builder: (context) => const InkCaptureDialog(),
  );
}

final class InkCaptureDialog extends StatefulWidget {
  const InkCaptureDialog({super.key});

  @override
  State<InkCaptureDialog> createState() => _InkCaptureDialogState();
}

final class _InkCaptureDialogState extends State<InkCaptureDialog> {
  final List<List<Offset>> _strokes = [];
  List<Offset>? _activeStroke;
  Size _canvasSize = const Size(640, 260);

  bool get _hasInk => _strokes.any((stroke) => stroke.length > 1);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Draw on PDF'),
      content: SizedBox(
        width: 640,
        child: AspectRatio(
          aspectRatio: 640 / 260,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.transparent,
              border: Border.all(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(8),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                _canvasSize = constraints.biggest;
                return GestureDetector(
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
                    painter: _InkPainter([
                      for (final stroke in _strokes) List.of(stroke),
                    ]),
                  ),
                );
              },
            ),
          ),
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
          onPressed: _hasInk
              ? () => Navigator.pop(context, [
                  for (final stroke in _strokes)
                    [
                      for (final point in stroke)
                        Offset(
                          point.dx / _canvasSize.width,
                          point.dy / _canvasSize.height,
                        ),
                    ],
                ])
              : null,
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

final class _InkPainter extends CustomPainter {
  const _InkPainter(this.strokes);

  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.red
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
  bool shouldRepaint(covariant _InkPainter oldDelegate) =>
      !identical(oldDelegate.strokes, strokes);
}
