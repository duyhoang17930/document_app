import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../theme/document_colors.dart';

/// Also usable for tools by providing an icon and the tool's document family.
class DocumentTypeBadge extends StatelessWidget {
  const DocumentTypeBadge({
    required this.type,
    this.icon,
    this.label,
    this.size = 28,
    super.key,
  });

  final DocumentSemanticColor type;
  final IconData? icon;
  final String? label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = type.resolve(scheme);
    final foreground = scheme.brightness == Brightness.dark
        ? Color.lerp(accent, Colors.white, .45)!
        : accent;
    return Semantics(
      label: label,
      image: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: accent.withValues(alpha: .12),
          borderRadius: AppRadius.button,
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: Icon(
            icon ??
                switch (type) {
                  DocumentSemanticColor.word => Icons.description_outlined,
                  DocumentSemanticColor.sheet => Icons.table_chart_outlined,
                  DocumentSemanticColor.slide => Icons.slideshow_outlined,
                  DocumentSemanticColor.pdf => Icons.picture_as_pdf_outlined,
                  DocumentSemanticColor.image => Icons.image_outlined,
                  DocumentSemanticColor.unknown =>
                    Icons.insert_drive_file_outlined,
                },
            size: size,
            color: foreground,
          ),
        ),
      ),
    );
  }
}
