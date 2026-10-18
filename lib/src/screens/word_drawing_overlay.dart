import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'word_drawing_hit_region.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_layer.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_model.dart';
import 'package:document_app/engines/docx/src/drawing/word_drawing_geometry.dart';

class WordDrawingOverlay extends StatefulWidget {
  const WordDrawingOverlay({
    super.key,
    required this.isDrawMode,
    required this.isDrawingEnabled,
    required this.drawColor,
    required this.strokeWidth,
    required this.drawingModel,
    required this.onDrawingChanged,
    this.anchors = const [],
    this.enabled = true,
    this.paintStoredInk = true,
  });
  final bool isDrawMode, isDrawingEnabled, enabled, paintStoredInk;
  final Color drawColor;
  final double strokeWidth;
  final WordDrawingModel drawingModel;
  final VoidCallback onDrawingChanged;
  final List<WordDrawingAnchor> anchors;
  @override
  State<WordDrawingOverlay> createState() => _WordDrawingOverlayState();
}

class _WordDrawingOverlayState extends State<WordDrawingOverlay>
    with WidgetsBindingObserver {
  WordDrawingStroke? _stroke, _original;
  WordDrawingAnchor? _anchor;
  Offset? _start;
  Rect? _originalBounds;
  int? _handle, _pointer;
  final _focus = FocusNode();
  WordDrawingModel get model => widget.drawingModel;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _focus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _cancel();
      if (mounted) setState(() {});
    }
  }

  WordDrawingAnchor? _nearest(Offset p) {
    final size = context.size;
    if (size == null || !(Offset.zero & size).contains(p)) return null;
    // Native fallback has one continuous content surface, no invented pages.
    final candidates = widget.anchors
        .where((a) => a.pageBounds?.contains(p) ?? true)
        .toList();
    if (candidates.isEmpty) return null;
    double distance(WordDrawingAnchor a) {
      final r = a.hitBounds ?? a.bounds;
      final dx = p.dx < r.left
          ? r.left - p.dx
          : p.dx > r.right
          ? p.dx - r.right
          : 0.0;
      final dy = p.dy < r.top
          ? r.top - p.dy
          : p.dy > r.bottom
          ? p.dy - r.bottom
          : 0.0;
      return dx * dx + dy * dy;
    }

    return candidates.reduce((a, b) => distance(a) <= distance(b) ? a : b);
  }

  void _cancel() {
    final original = _original;
    if (original != null) {
      final i = model.strokes.indexWhere((s) => s.id == original.id);
      if (i >= 0) model.strokes[i] = original;
    }
    _stroke = null;
    _original = null;
    _anchor = null;
    _pointer = null;
    _start = null;
    model.repaint();
  }

  @override
  void didUpdateWidget(covariant WordDrawingOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isDrawMode && !oldWidget.isDrawMode) _focus.requestFocus();
    if (widget.isDrawMode != oldWidget.isDrawMode ||
        widget.isDrawingEnabled != oldWidget.isDrawingEnabled ||
        !widget.enabled ||
        (_anchor != null &&
            !widget.anchors.any(
              (a) =>
                  a.id == _anchor!.id &&
                  a.position == _anchor!.position &&
                  a.bounds == _anchor!.bounds &&
                  a.scale == _anchor!.scale,
            ))) {
      _cancel();
    }
  }

  void _finishStroke() {
    final s = _stroke;
    _stroke = null;
    if (s == null) return;
    model.strokes.add(s);
    model.select(s.id);
    widget.onDrawingChanged();
    setState(() {});
  }

  void _draw(Offset p) {
    final next = _nearest(p);
    if (_stroke != null && (_anchor?.page != next?.page || next == null)) {
      _finishStroke();
    }
    if (next == null) {
      _anchor = null;
      model.repaint();
      return;
    }
    if (_stroke == null) {
      _anchor = next;
      _stroke = WordDrawingStroke(
        paragraph: next.id,
        position: next.position,
        points: [next.toDocument(p)],
        color: widget.drawColor,
        strokeWidth: widget.strokeWidth,
      );
      setState(() {});
    } else {
      _stroke!.points.add(_anchor!.toDocument(p));
      model.repaint();
    }
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focus,
    onFocusChange: (focused) {
      if (!focused) {
        _cancel();
        if (mounted) setState(() {});
      }
    },
    onKeyEvent: (_, event) {
      if (widget.isDrawMode &&
          event is KeyDownEvent &&
          (event.logicalKey == LogicalKeyboardKey.delete ||
              event.logicalKey == LogicalKeyboardKey.backspace)) {
        model.deleteSelected();
        widget.onDrawingChanged();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    },
    child: _buildOverlay(context),
  );

  Widget _buildOverlay(BuildContext context) {
    final painting = WordDrawingLayer(
      model: model,
      anchors: widget.anchors,
      current: _stroke,
      showSelection: widget.isDrawMode,
      paintStoredInk: widget.paintStoredInk,
    );
    if (!widget.isDrawMode || !widget.enabled) {
      return IgnorePointer(child: painting);
    }
    if (widget.isDrawingEnabled) {
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) {
          if (_pointer != null) return;
          _focus.requestFocus();
          _pointer = e.pointer;
          _draw(e.localPosition);
        },
        onPointerMove: (e) {
          if (_pointer == e.pointer) _draw(e.localPosition);
        },
        onPointerUp: (e) {
          if (_pointer != e.pointer) return;
          _finishStroke();
          _pointer = null;
          setState(() {});
        },
        onPointerCancel: (_) {
          _cancel();
          setState(() {});
        },
        child: painting,
      );
    }
    bool hit(Offset p) =>
        drawingHandleAt(model, widget.anchors, p) != null ||
        drawingHitTest(model, widget.anchors, p) != null;
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (e) {
        if (!hit(e.localPosition)) {
          model.select(null);
          return;
        }
        _focus.requestFocus();
        _handle = drawingHandleAt(model, widget.anchors, e.localPosition);
        if (_handle == null) {
          model.select(drawingHitTest(model, widget.anchors, e.localPosition));
        }
        _start = e.localPosition;
      },
      onPointerCancel: (_) {
        _cancel();
        setState(() {});
      },
      child: WordDrawingHitRegion(
        contains: hit,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: (d) {
            final selected = model.selected;
            if (selected == null) return;
            _original = selected.copy();
            _anchor = drawingAnchor(selected, widget.anchors);
            _originalBounds = strokeViewportBounds(selected, widget.anchors);
          },
          onPanUpdate: (d) {
            final s = model.selected,
                original = _original,
                a = _anchor,
                start = _start;
            if (s == null || original == null || a == null || start == null) {
              return;
            }
            if (_handle != null && _originalBounds != null) {
              resizeDrawing(
                s,
                original,
                a,
                _originalBounds!,
                _handle!,
                d.localPosition,
              );
            } else {
              final delta = (d.localPosition - start) / a.scale;
              for (var i = 0; i < s.points.length; i++) {
                s.points[i] = original.points[i] + delta;
              }
            }
            model.repaint();
          },
          onPanEnd: (_) {
            final s = model.selected, original = _original;
            if (s != null &&
                original != null &&
                (s.strokeWidth != original.strokeWidth ||
                    s.points.indexed.any(
                      (p) => p.$2 != original.points[p.$1],
                    ))) {
              widget.onDrawingChanged();
            }
            _original = null;
            _anchor = null;
            _start = null;
          },
          onPanCancel: () {
            _cancel();
            setState(() {});
          },
          child: painting,
        ),
      ),
    );
  }
}
