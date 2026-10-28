import 'dart:math' as math;
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:pdf_document/pdf_document.dart';
import 'pdf_mutation.dart';

enum PdfPointerMode { select, move, erase }

enum PdfCanvasTool { select, draw, note, area, markText }

/// Maps PDF coordinates back into the rotated page overlay.
Rect pdfDisplayRect(PdfRect rect, Size display, PdfRect crop, int rotation) {
  Offset point(double x, double y) {
    final u = (x - crop.left) / crop.width;
    final v = (y - crop.bottom) / crop.height;
    final normalized = switch (rotation % 360) {
      90 => Offset(v, u),
      180 => Offset(1 - u, v),
      270 => Offset(1 - v, 1 - u),
      _ => Offset(u, 1 - v),
    };
    return Offset(
      normalized.dx * display.width,
      normalized.dy * display.height,
    );
  }

  return Rect.fromPoints(
    point(rect.left, rect.bottom),
    point(rect.right, rect.top),
  );
}

/// Item gestures win only over annotations; the viewer retains pan/zoom on
/// empty page space. Long-press and drag on empty space selects a markup area.
class PdfAnnotationOverlay extends StatefulWidget {
  const PdfAnnotationOverlay({
    super.key,
    required this.adapter,
    required this.pageIndex,
    required this.onSelected,
    required this.onChanged,
    this.tool = PdfCanvasTool.select,
    this.onNoteRequested,
    this.onAreaSelected,
  });
  final PdfEditingMutationAdapter adapter;
  final int pageIndex;
  final VoidCallback onSelected;
  final VoidCallback onChanged;
  final PdfCanvasTool tool;
  final void Function(int pageIndex, Offset point)? onNoteRequested;
  final void Function(int pageIndex, PdfRect rect)? onAreaSelected;

  @override
  State<PdfAnnotationOverlay> createState() => _PdfAnnotationOverlayState();
}

class _PdfAnnotationOverlayState extends State<PdfAnnotationOverlay> {
  Rect? _preview;
  Offset? _areaStart, _areaEnd;
  double _lastScale = 1;
  int? _gestureIndex;
  final Set<int> _pointers = {};
  final List<Offset> _stroke = [];
  bool _strokeCanceled = false;

  @override
  void didUpdateWidget(covariant PdfAnnotationOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tool != widget.tool) {
      _stroke.clear();
      _pointers.clear();
      _strokeCanceled = false;
      _preview = null;
      _areaStart = _areaEnd = null;
    }
  }

  void _saveStroke(Size size) {
    if (!mounted ||
        !_active ||
        widget.tool != PdfCanvasTool.draw ||
        _strokeCanceled ||
        _stroke.isEmpty) {
      return;
    }
    final adapter = widget.adapter;
    final crop = adapter.pageCropBox(widget.pageIndex);
    final points = [
      for (final point in _stroke)
        pdfPlacementPoint(
          point,
          size,
          crop,
          adapter.pageRotation(widget.pageIndex),
        ),
    ];
    if (points.length == 1) points.add(points.first + const Offset(.01, 0));
    adapter.activatePage(widget.pageIndex);
    adapter.addInk(
      pageIndex: widget.pageIndex,
      strokes: [
        [for (final point in points) (point.dx, point.dy)],
      ],
    );
    _update(_stroke.clear);
    _scheduleUpdate(changed: true);
  }

  void _finishArea(Size size) {
    if (!mounted || !_active || _areaStart == null || _areaEnd == null) return;
    final start = _areaStart!;
    final end = _areaEnd!;
    _update(() {
      _areaStart = _areaEnd = null;
    });
    if ((end - start).distance < 4) return;
    final rect = pdfPlacementRect(
      start,
      end,
      size,
      widget.adapter.pageCropBox(widget.pageIndex),
      widget.adapter.pageRotation(widget.pageIndex),
    );
    if (rect.width <= 0 || rect.height <= 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _active && widget.tool == PdfCanvasTool.area) {
        widget.onAreaSelected?.call(widget.pageIndex, rect);
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  bool _active = true;
  bool _scheduled = false;
  bool _notifySelected = false;
  bool _notifyChanged = false;

  @override
  void deactivate() {
    _active = false;
    _notifySelected = _notifyChanged = false;
    super.deactivate();
  }

  @override
  void activate() {
    super.activate();
    _active = true;
  }

  void _update(VoidCallback update) {
    if (!mounted || !_active) return;
    update();
    _scheduleUpdate();
  }

  // Gesture arenas may resolve while old page overlays are being removed.
  // Never rebuild this widget or its ancestors from that locked-tree phase.
  void _scheduleUpdate({bool selected = false, bool changed = false}) {
    if (!mounted || !_active) return;
    _notifySelected |= selected;
    _notifyChanged |= changed;
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted || !_active) return;
      final notifySelected = _notifySelected;
      final notifyChanged = _notifyChanged;
      _notifySelected = _notifyChanged = false;
      setState(() {});
      if (notifyChanged) {
        widget.onChanged();
      } else if (notifySelected) {
        widget.onSelected();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _finish(Size size) {
    if (!mounted || !_active || _pointers.isNotEmpty || _preview == null) {
      return;
    }
    final target = _preview!;
    _update(() {
      _preview = null;
      _gestureIndex = null;
    });
    final adapter = widget.adapter;
    if (adapter.transformSelected(
      pdfPlacementRect(
        target.topLeft,
        target.bottomRight,
        size,
        adapter.pageCropBox(widget.pageIndex),
        adapter.pageRotation(widget.pageIndex),
      ),
    )) {
      _scheduleUpdate(changed: true);
    }
  }

  void _select(int index) {
    if (!mounted || !_active) return;
    widget.adapter.selectAnnotation(widget.pageIndex, index);
    _update(() {});
    _scheduleUpdate(selected: true);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      final adapter = widget.adapter;
      final crop = adapter.pageCropBox(widget.pageIndex);
      final rotation = adapter.pageRotation(widget.pageIndex);
      if (widget.tool == PdfCanvasTool.draw) {
        final scale =
            size.width / (rotation % 180 == 0 ? crop.width : crop.height);
        return Listener(
          onPointerDown: (event) {
            _pointers.add(event.pointer);
            if (_pointers.length > 1) {
              _strokeCanceled = true;
              _update(_stroke.clear);
            }
          },
          onPointerUp: (event) => _pointers.remove(event.pointer),
          onPointerCancel: (event) {
            _pointers.remove(event.pointer);
            _strokeCanceled = true;
            _update(_stroke.clear);
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            dragStartBehavior: DragStartBehavior.down,
            onPanStart: (details) {
              _strokeCanceled = _pointers.length > 1;
              _update(() {
                _stroke.clear();
                _stroke.add(details.localPosition);
              });
            },
            onPanUpdate: (details) {
              if (!_strokeCanceled) {
                _update(() => _stroke.add(details.localPosition));
              }
            },
            onPanEnd: (_) => _saveStroke(size),
            onPanCancel: () => _update(_stroke.clear),
            child: CustomPaint(
              painter: _PdfStrokePainter(
                List.of(_stroke),
                adapter.color,
                adapter.strokeWidth * scale,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        );
      }
      final rects = adapter.annotationRects(widget.pageIndex);
      final selected = adapter.activePageIndex == widget.pageIndex
          ? adapter.selectedAnnotationIndex
          : null;
      final selection = adapter.activePageIndex == widget.pageIndex
          ? adapter.placement
          : null;
      return Listener(
        onPointerDown: (event) => _pointers.add(event.pointer),
        onPointerUp: (event) {
          _pointers.remove(event.pointer);
          // ScaleGestureRecognizer may not emit a final onEnd after the
          // pointer count changes without another move event.
          scheduleMicrotask(() => _finish(size));
        },
        onPointerCancel: (event) {
          _pointers.remove(event.pointer);
          _update(() {
            _preview = null;
            _gestureIndex = null;
          });
        },
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: widget.tool == PdfCanvasTool.area
                    ? HitTestBehavior.opaque
                    : HitTestBehavior.translucent,
                dragStartBehavior: DragStartBehavior.down,
                onPanStart: widget.tool != PdfCanvasTool.area
                    ? null
                    : (details) => _update(() {
                        _areaStart = _areaEnd = details.localPosition;
                      }),
                onPanUpdate: widget.tool != PdfCanvasTool.area
                    ? null
                    : (details) =>
                          _update(() => _areaEnd = details.localPosition),
                onPanEnd: widget.tool != PdfCanvasTool.area
                    ? null
                    : (_) => _finishArea(size),
                onPanCancel: widget.tool != PdfCanvasTool.area
                    ? null
                    : () => _update(() {
                        _areaStart = _areaEnd = null;
                      }),
                onTapUp: widget.tool != PdfCanvasTool.note
                    ? null
                    : (details) {
                        if (!mounted || !_active) return;
                        final point = pdfPlacementPoint(
                          details.localPosition,
                          size,
                          crop,
                          rotation,
                        );
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          if (mounted &&
                              _active &&
                              widget.tool == PdfCanvasTool.note) {
                            widget.onNoteRequested?.call(
                              widget.pageIndex,
                              point,
                            );
                          }
                        });
                        WidgetsBinding.instance.ensureVisualUpdate();
                      },
                onTap: widget.tool == PdfCanvasTool.note
                    ? null
                    : () {
                        if (!mounted || !_active) return;
                        adapter.clearSelection();
                        _update(() {});
                        _scheduleUpdate(selected: true);
                      },
                onLongPressStart: widget.tool != PdfCanvasTool.select
                    ? null
                    : (details) => _update(() {
                        _areaStart = _areaEnd = details.localPosition;
                      }),
                onLongPressMoveUpdate: widget.tool != PdfCanvasTool.select
                    ? null
                    : (details) =>
                          _update(() => _areaEnd = details.localPosition),
                onLongPressEnd: widget.tool != PdfCanvasTool.select
                    ? null
                    : (_) {
                        if (!mounted || !_active) return;
                        if (_areaStart != null &&
                            _areaEnd != null &&
                            (_areaEnd! - _areaStart!).distance > 4) {
                          adapter.selectPlacement(
                            widget.pageIndex,
                            pdfPlacementRect(
                              _areaStart!,
                              _areaEnd!,
                              size,
                              crop,
                              rotation,
                            ),
                          );
                          _scheduleUpdate(selected: true);
                        }
                        _update(() {
                          _areaStart = _areaEnd = null;
                        });
                      },
              ),
            ),
            for (var index = 0; index < rects.length; index++)
              Positioned.fromRect(
                // Keep the gesture target stationary until the gesture ends.
                rect: pdfDisplayRect(
                  rects[index],
                  size,
                  crop,
                  rotation,
                ).inflate(8),
                child: GestureDetector(
                  key: ValueKey('pdf-annotation-$index'),
                  behavior: widget.tool == PdfCanvasTool.area
                      ? HitTestBehavior.translucent
                      : HitTestBehavior.opaque,
                  onTap: () => _select(index),
                  onScaleStart: widget.tool == PdfCanvasTool.area
                      ? null
                      : (_) {
                          _gestureIndex = index;
                          _preview ??= pdfDisplayRect(
                            rects[index],
                            size,
                            crop,
                            rotation,
                          );
                          _lastScale = 1;
                          _select(index);
                        },
                  onScaleUpdate: widget.tool == PdfCanvasTool.area
                      ? null
                      : (details) {
                          final previous = _preview;
                          if (previous == null) return;
                          final factor = details.scale / _lastScale;
                          _lastScale = details.scale;
                          final minScale = math.min(
                            1.0,
                            math.max(12 / previous.width, 12 / previous.height),
                          );
                          final maxScale = math.min(
                            size.width / previous.width,
                            size.height / previous.height,
                          );
                          final scale = factor.clamp(
                            math.min(minScale, maxScale),
                            maxScale,
                          );
                          final width = previous.width * scale;
                          final height = previous.height * scale;
                          final center =
                              previous.center + details.focalPointDelta;
                          _update(
                            () => _preview = Rect.fromLTWH(
                              (center.dx - width / 2).clamp(
                                0.0,
                                size.width - width,
                              ),
                              (center.dy - height / 2).clamp(
                                0.0,
                                size.height - height,
                              ),
                              width,
                              height,
                            ),
                          );
                        },
                  child: const SizedBox.expand(),
                ),
              ),
            if (selected != null && selected >= 0 && selected < rects.length)
              _outline(
                _gestureIndex == selected && _preview != null
                    ? _preview!
                    : pdfDisplayRect(rects[selected], size, crop, rotation),
                context,
              ),
            if (_areaStart != null && _areaEnd != null)
              _outline(Rect.fromPoints(_areaStart!, _areaEnd!), context)
            else if (selection != null)
              _outline(
                pdfDisplayRect(selection, size, crop, rotation),
                context,
              ),
          ],
        ),
      );
    },
  );

  Widget _outline(Rect rect, BuildContext context) => Positioned.fromRect(
    rect: rect,
    child: IgnorePointer(
      child: DecoratedBox(
        key: const ValueKey('pdf-selection-outline'),
        decoration: BoxDecoration(
          border: Border.all(
            color: Theme.of(context).colorScheme.primary,
            width: 2,
          ),
        ),
      ),
    ),
  );
}

class _PdfStrokePainter extends CustomPainter {
  const _PdfStrokePainter(this.points, this.color, this.width);
  final List<Offset> points;
  final Color color;
  final double width;
  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (final point in points.skip(1)) {
      path.lineTo(point.dx, point.dy);
    }
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..strokeWidth = width
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PdfStrokePainter oldDelegate) => true;
}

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
