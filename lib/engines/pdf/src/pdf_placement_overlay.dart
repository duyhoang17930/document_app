import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:pdf_document/pdf_document.dart';
import 'pdf_mutation.dart';

PdfRect pdfPlacementRect(
  Offset start,
  Offset end,
  Size display,
  PdfRect crop,
  int rotation,
) {
  Offset point(Offset value) {
    final u = (value.dx / display.width).clamp(0.0, 1.0);
    final v = (value.dy / display.height).clamp(0.0, 1.0);
    final normalized = switch (rotation % 360) {
      90 => Offset(v, u),
      180 => Offset(1 - u, v),
      270 => Offset(1 - v, 1 - u),
      _ => Offset(u, 1 - v),
    };
    return Offset(
      crop.left + normalized.dx * crop.width,
      crop.bottom + normalized.dy * crop.height,
    );
  }

  final a = point(start), b = point(end);
  return PdfRect(
    math.min(a.dx, b.dx),
    math.min(a.dy, b.dy),
    math.max(a.dx, b.dx),
    math.max(a.dy, b.dy),
  );
}

class PdfPlacementOverlay extends StatefulWidget {
  const PdfPlacementOverlay({
    required this.adapter,
    required this.pageIndex,
    required this.onSelected,
    super.key,
  });
  final PdfEditingMutationAdapter adapter;
  final int pageIndex;
  final VoidCallback onSelected;
  @override
  State<PdfPlacementOverlay> createState() => _PdfPlacementOverlayState();
}

class _PdfPlacementOverlayState extends State<PdfPlacementOverlay> {
  Offset? _start, _end;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (details) => setState(() {
        _start = details.localPosition;
        _end = _start;
      }),
      onPanUpdate: (details) => setState(() => _end = details.localPosition),
      onPanEnd: (_) {
        if (_start == null || _end == null || (_start! - _end!).distance < 4) {
          return;
        }
        final rect = pdfPlacementRect(
          _start!,
          _end!,
          constraints.biggest,
          widget.adapter.pageCropBox(widget.pageIndex),
          widget.adapter.pageRotation(widget.pageIndex),
        );
        if (rect.width <= 0 || rect.height <= 0) return;
        widget.adapter.selectPlacement(widget.pageIndex, rect);
        widget.onSelected();
      },
      child: Stack(
        children: [
          if (_start != null && _end != null)
            Positioned.fromRect(
              rect: Rect.fromPoints(_start!, _end!),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.red.withValues(alpha: .15),
                  border: Border.all(color: Colors.red, width: 2),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}
