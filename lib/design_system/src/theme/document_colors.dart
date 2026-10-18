import 'package:flutter/material.dart';

enum DocumentSemanticColor { word, sheet, slide, pdf, image, unknown }

extension DocumentSemanticColorX on DocumentSemanticColor {
  /// Header pair for the upcoming editor shell. Kept separate from badge accents
  /// so white header controls have sufficient contrast, including on orange.
  Color editorHeader(ColorScheme scheme) {
    final base = switch (this) {
      DocumentSemanticColor.word => const Color(0xFF1D4ED8),
      DocumentSemanticColor.sheet => const Color(0xFF16743B),
      DocumentSemanticColor.slide => const Color(0xFFC2410C),
      DocumentSemanticColor.pdf => const Color(0xFFB91C1C),
      DocumentSemanticColor.image => const Color(0xFF6D28D9),
      DocumentSemanticColor.unknown => const Color(0xFF475569),
    };
    return scheme.brightness == Brightness.dark
        ? Color.lerp(base, Colors.black, .15)!
        : base;
  }

  Color get onEditorHeader => Colors.white;

  Color resolve(ColorScheme scheme) {
    return switch (this) {
      DocumentSemanticColor.word => const Color(0xFF2563EB),
      DocumentSemanticColor.sheet => const Color(0xFF16A34A),
      DocumentSemanticColor.slide => const Color(0xFFF97316),
      DocumentSemanticColor.pdf => const Color(0xFFDC2626),
      DocumentSemanticColor.image => const Color(0xFF7C3AED),
      DocumentSemanticColor.unknown => scheme.outline,
    };
  }
}
