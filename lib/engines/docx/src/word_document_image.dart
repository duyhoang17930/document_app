import 'package:document_app/design_system/design_system.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'docx_document.dart';

class WordDocumentImage extends StatefulWidget {
  const WordDocumentImage({
    required this.image,
    required this.selected,
    required this.onSelected,
    this.onMove,
    this.scale = 1,
    super.key,
  });
  final DocxImage image;
  final bool selected;
  final VoidCallback onSelected;
  final ValueChanged<Offset>? onMove;
  final double scale;
  @override
  State<WordDocumentImage> createState() => _WordDocumentImageState();
}

class _WordDocumentImageState extends State<WordDocumentImage> {
  Offset _drag = Offset.zero;
  Offset? _start;
  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: _drag,
    child: GestureDetector(
      onTap: widget.onSelected,
      dragStartBehavior: DragStartBehavior.down,
      onPanStart: widget.onMove == null
          ? null
          : (d) {
              widget.onSelected();
              _start = d.globalPosition;
            },
      onPanUpdate: widget.onMove == null
          ? null
          : (d) {
              if (_start != null) {
                setState(() => _drag = d.globalPosition - _start!);
              }
            },
      onPanEnd: widget.onMove == null
          ? null
          : (_) {
              final delta = _drag;
              setState(() {
                _drag = Offset.zero;
                _start = null;
              });
              if (delta != Offset.zero) widget.onMove!(delta);
            },
      onPanCancel: () => setState(() {
        _drag = Offset.zero;
        _start = null;
      }),
      child: Container(
        margin: widget.image.isDrawingObject
            ? EdgeInsets.zero
            : const EdgeInsets.symmetric(vertical: 4),
        foregroundDecoration: BoxDecoration(
          border: Border.all(
            color: widget.selected
                ? Theme.of(context).colorScheme.primary
                : Colors.transparent,
            width: 2,
          ),
        ),
        child: Image.memory(
          widget.image.bytes,
          width: widget.image.width * widget.scale,
          height: widget.image.height * widget.scale,
          fit: BoxFit.contain,
          semanticLabel: widget.image.alt,
          errorBuilder: (_, _, _) =>
              const AppIconifyMaterial(Icons.broken_image_outlined),
        ),
      ),
    ),
  );
}
