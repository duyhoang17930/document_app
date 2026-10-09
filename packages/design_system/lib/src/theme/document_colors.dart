import 'package:flutter/material.dart';

enum DocumentSemanticColor { word, sheet, slide, pdf, image, unknown }

extension DocumentSemanticColorX on DocumentSemanticColor {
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
