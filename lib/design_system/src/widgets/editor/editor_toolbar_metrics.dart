import 'package:flutter/material.dart';

/// Shared geometry for document editing ribbons.
abstract final class EditorToolbarMetrics {
  static const height = 74.0;
  static const iconSize = 18.0;
  static const padding = EdgeInsets.symmetric(horizontal: 8, vertical: 4);

  static double heightFor(BuildContext context) =>
      height +
      ((MediaQuery.textScalerOf(context).scale(12) - 12) * 3).clamp(0.0, 36.0);
}
