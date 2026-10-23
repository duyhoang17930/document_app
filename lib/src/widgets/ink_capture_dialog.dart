import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
import '../l10n/app_localizations.dart';

Future<List<List<Offset>>?> showInkCaptureDialog(
  BuildContext context, {
  Color color = Colors.red,
  double strokeWidth = 2,
}) {
  return showDialog<List<List<Offset>>>(
    context: context,
    animationStyle: AppMotion.dialog(context),
    builder: (context) =>
        InkCaptureDialog(color: color, strokeWidth: strokeWidth),
  );
}

final class InkCaptureDialog extends StatefulWidget {
  const InkCaptureDialog({
    this.color = Colors.red,
    this.strokeWidth = 2,
    super.key,
  });
  final Color color;
  final double strokeWidth;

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
    final l = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l.pdfDrawTitle),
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
                    painter: _InkPainter(
                      [for (final stroke in _strokes) List.of(stroke)],
                      widget.color,
                      widget.strokeWidth,
                    ),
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
          child: Text(l.clearDrawing),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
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
          child: Text(l.editorApply),
        ),
      ],
    );
  }
}

final class _InkPainter extends CustomPainter {
  const _InkPainter(this.strokes, this.color, this.strokeWidth);

  final List<List<Offset>> strokes;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = strokeWidth;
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
      !identical(oldDelegate.strokes, strokes) ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}
