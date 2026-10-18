import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Let the document scroll normally outside the selected ink when the pen is off.
class WordDrawingHitRegion extends SingleChildRenderObjectWidget {
  const WordDrawingHitRegion({
    super.key,
    required this.contains,
    required super.child,
  });
  final bool Function(Offset) contains;
  @override
  RenderObject createRenderObject(BuildContext context) => _HitRegion(contains);
  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderProxyBox renderObject,
  ) {
    (renderObject as _HitRegion).contains = contains;
  }
}

class _HitRegion extends RenderProxyBox {
  _HitRegion(this.contains);
  bool Function(Offset) contains;
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      contains(position) && super.hitTest(result, position: position);
}
