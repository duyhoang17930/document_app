import 'app_iconify.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'app_icon.dart';
import '../theme/document_colors.dart';

/// Also usable for tools by providing an icon and the tool's document family.
class DocumentTypeBadge extends StatelessWidget {
  const DocumentTypeBadge({
    required this.type,
    this.icon,
    this.label,
    this.size = 24,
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
          borderRadius: AppRadius.badge,
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.sm),
          child: AppIconifyMaterial(
            icon ?? AppIcons.document(type),
            size: size,
            color: foreground,
          ),
        ),
      ),
    );
  }
}
