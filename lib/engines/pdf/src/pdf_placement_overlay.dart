import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:pdf_document/pdf_document.dart';
import 'pdf_mutation.dart';

enum PdfPointerMode { select, move, erase }

Offset pdfPlacementPoint(
  Offset value,
  Size display,
  PdfRect crop,
  int rotation,
) {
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

PdfRect pdfPlacementRect(
  Offset start,
  Offset end,
  Size display,
  PdfRect crop,
  int rotation,
) {
  final a = pdfPlacementPoint(start, display, crop, rotation);
  final b = pdfPlacementPoint(end, display, crop, rotation);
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
    this.mode = PdfPointerMode.select,
    this.onChanged,
    super.key,
  });
  final PdfEditingMutationAdapter adapter;
  final int pageIndex;
  final VoidCallback onSelected;
  final PdfPointerMode mode;
  final VoidCallback? onChanged;
  @override
  State<PdfPlacementOverlay> createState() => _PdfPlacementOverlayState();
}

class _PdfPlacementOverlayState extends State<PdfPlacementOverlay> {
  Offset? _start, _end;

  void _selectAt(Offset point, Size size) {
    final rect = pdfPlacementRect(
      point - const Offset(3, 3),
      point + const Offset(3, 3),
      size,
      widget.adapter.pageCropBox(widget.pageIndex),
      widget.adapter.pageRotation(widget.pageIndex),
    );
    widget.adapter.selectPlacement(widget.pageIndex, rect);
  }

  void _eraseAt(Offset point, Size size) {
    _selectAt(point, size);
    if (widget.adapter.selectedAnnotation == null) return;
    widget.adapter.deleteSelected();
    widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => GestureDetector(
      dragStartBehavior: DragStartBehavior.down,
      behavior: HitTestBehavior.opaque,
      onTapUp: (details) {
        if (widget.mode == PdfPointerMode.erase) {
          _eraseAt(details.localPosition, constraints.biggest);
        } else {
          _selectAt(details.localPosition, constraints.biggest);
          widget.onSelected();
        }
      },
      onPanStart: (details) => setState(() {
        _start = details.localPosition;
        _end = _start;
        if (widget.mode == PdfPointerMode.move) {
          _selectAt(_start!, constraints.biggest);
        }
      }),
      onPanUpdate: (details) => setState(() => _end = details.localPosition),
      onPanEnd: (_) {
        if (_start == null || _end == null) return;
        if (widget.mode == PdfPointerMode.erase) {
          _eraseAt(_end!, constraints.biggest);
          return;
        }
        if (widget.mode == PdfPointerMode.move) {
          final crop = widget.adapter.pageCropBox(widget.pageIndex);
          final rotation = widget.adapter.pageRotation(widget.pageIndex);
          final a = pdfPlacementPoint(
            _start!,
            constraints.biggest,
            crop,
            rotation,
          );
          final b = pdfPlacementPoint(
            _end!,
            constraints.biggest,
            crop,
            rotation,
          );
          if (widget.adapter.moveSelected(dx: b.dx - a.dx, dy: b.dy - a.dy)) {
            widget.onChanged?.call();
          }
          return;
        }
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
          if (_start != null &&
              _end != null &&
              widget.mode == PdfPointerMode.select)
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
