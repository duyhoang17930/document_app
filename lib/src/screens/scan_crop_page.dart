import 'package:document_app/design_system/design_system.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';

/// Crop coordinates are normalized to the rotated image, not the viewport.
class ScanCropPage extends StatefulWidget {
  const ScanCropPage({
    required this.bytes,
    required this.aspectRatio,
    this.initial = const Rect.fromLTRB(0, 0, 1, 1),
    super.key,
  });
  final Uint8List bytes;
  final double aspectRatio;
  final Rect initial;
  @override
  State<ScanCropPage> createState() => _ScanCropPageState();
}

class _ScanCropPageState extends State<ScanCropPage> {
  late Rect crop = widget.initial;
  void _drag(int corner, Offset delta, Size size) {
    var left = crop.left,
        top = crop.top,
        right = crop.right,
        bottom = crop.bottom;
    final dx = delta.dx / size.width, dy = delta.dy / size.height;
    if (corner == 0 || corner == 3) {
      left = (left + dx).clamp(0, right - .03);
    } else {
      right = (right + dx).clamp(left + .03, 1);
    }
    if (corner < 2) {
      top = (top + dy).clamp(0, bottom - .03);
    } else {
      bottom = (bottom + dy).clamp(top + .03, 1);
    }
    setState(() => crop = Rect.fromLTRB(left, top, right, bottom));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Crop'),
      actions: [
        TextButton(
          onPressed: () =>
              setState(() => crop = const Rect.fromLTRB(0, 0, 1, 1)),
          child: const Text('Reset'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, crop),
          child: const Text('Apply'),
        ),
      ],
    ),
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: AspectRatio(
            aspectRatio: widget.aspectRatio,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final size = constraints.biggest;
                final bounds = Rect.fromLTRB(
                  crop.left * size.width,
                  crop.top * size.height,
                  crop.right * size.width,
                  crop.bottom * size.height,
                );
                final corners = [
                  bounds.topLeft,
                  bounds.topRight,
                  bounds.bottomRight,
                  bounds.bottomLeft,
                ];
                return Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      child: Image.memory(widget.bytes, fit: BoxFit.fill),
                    ),
                    Positioned.fromRect(
                      rect: bounds,
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.blue, width: 3),
                          ),
                        ),
                      ),
                    ),
                    for (var i = 0; i < 4; i++)
                      Positioned(
                        left: corners[i].dx - 24,
                        top: corners[i].dy - 24,
                        child: Semantics(
                          label: 'Crop corner ${i + 1}',
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onPanUpdate: (d) => _drag(i, d.delta, size),
                            child: const SizedBox(
                              width: 48,
                              height: 48,
                              child: Center(
                                child: AppIconifyMaterial(
                                  Icons.crop_free,
                                  color: Colors.blue,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
}
