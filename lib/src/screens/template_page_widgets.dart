part of 'app_pages.dart';

class _TemplateKindChip extends StatelessWidget {
  const _TemplateKindChip({
    required this.label,
    required this.kind,
    required this.selected,
    required this.onTap,
    required this.color,
  });

  final String label;
  final String kind;
  final bool selected;
  final VoidCallback onTap;
  final DocumentSemanticColor color;

  @override
  Widget build(BuildContext context) {
    final resolved = color.resolve(Theme.of(context).colorScheme);
    final letter = switch (kind) {
      'docx' => 'W',
      'xlsx' => 'X',
      _ => 'P',
    };
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: Colors.transparent,
        borderRadius: AppRadius.pill,
        child: AnimatedContainer(
          duration: AppMotion.resolve(
            context,
            const Duration(milliseconds: 180),
          ),
          decoration: BoxDecoration(
            color: selected
                ? const Color(0xFFD9E9FF)
                : Theme.of(context).colorScheme.surfaceContainerLowest,
            borderRadius: AppRadius.pill,
          ),
          child: AppPressable(
            onTap: onTap,
            borderRadius: AppRadius.pill,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: resolved,
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Center(
                        child: Text(
                          letter,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            height: 1,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    label,
                    style: TextStyle(
                      color: selected
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.onSurface,
                      fontSize: 15,
                      fontWeight: FontWeight.w400,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TemplateCard extends StatelessWidget {
  const _TemplateCard({
    required this.template,
    required this.onTap,
    this.showFileName = false,
  });

  final LocalTemplateDefinition template;
  final VoidCallback onTap;
  final bool showFileName;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 116,
      child: AppPressable(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final titleFontSize =
                14 * MediaQuery.textScalerOf(context).scale(1);
            final titleHeight = titleFontSize * 1.25 * 2;
            final previewHeight = constraints.maxHeight.isFinite
                ? (constraints.maxHeight - 12 - titleHeight)
                      .clamp(48.0, 160.0)
                      .toDouble()
                : 160.0;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                SizedBox(
                  height: previewHeight,
                  child: _TemplatePreviewPaper(template: template),
                ),
                const SizedBox(height: 10),
                Text(
                  showFileName
                      ? '${template.fileName}.${template.extension}'
                      : template.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: AppTypography.textFamily,
                    fontFamilyFallback: AppTypography.fallbackFamilies,
                    fontSize: 14,
                    height: 1.25,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TemplatePreviewPaper extends StatelessWidget {
  const _TemplatePreviewPaper({required this.template});

  final LocalTemplateDefinition template;

  @override
  Widget build(BuildContext context) {
    final officeDocument =
        template.type == DocumentFileType.docx ||
        template.type == DocumentFileType.xlsx;
    if (template.previewAsset != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: ColoredBox(
          color: Colors.white,
          child: Image.asset(
            template.previewAsset!,
            fit: officeDocument ? BoxFit.contain : BoxFit.cover,
            width: double.infinity,
            height: double.infinity,
            filterQuality: FilterQuality.high,
            errorBuilder: (context, error, stackTrace) =>
                _TemplatePreviewFallback(template: template),
          ),
        ),
      );
    }
    return _TemplatePreviewFallback(template: template);
  }
}

class _TemplatePreviewFallback extends StatelessWidget {
  const _TemplatePreviewFallback({required this.template});

  final LocalTemplateDefinition template;

  @override
  Widget build(BuildContext context) {
    final color = _templateColor(
      template.type,
    ).resolve(Theme.of(context).colorScheme);
    final title = template.previewLines.firstOrNull ?? template.title;
    final slides = template.type == DocumentFileType.pptx;
    final background = switch (template.id) {
      'business-presentation' => const Color(0xFF93A9E7),
      'project-proposal-pptx' => const Color(0xFFFBFAF8),
      'company-profile' => const Color(0xFFFBFAF8),
      'quarterly-report' => const Color(0xFFFBECEC),
      'pitch-deck' => const Color(0xFFFDF5F6),
      _ => Theme.of(context).colorScheme.surface,
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          border: Border.all(color: color.withValues(alpha: .22)),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (template.id == 'business-presentation')
              Positioned(
                left: -30,
                right: -30,
                bottom: -32,
                height: 104,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFF88A3E6),
                    borderRadius: BorderRadius.circular(80),
                  ),
                ),
              ),
            if (template.id == 'project-proposal-pptx')
              Positioned(
                right: -28,
                bottom: -24,
                width: 150,
                height: 72,
                child: Transform.rotate(
                  angle: -.3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xFFB7E9D3),
                      borderRadius: BorderRadius.circular(50),
                    ),
                  ),
                ),
              ),
            if (template.id == 'quarterly-report' ||
                template.id == 'pitch-deck')
              Positioned(
                right: -24,
                top: -24,
                width: 108,
                height: 108,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4D9DD),
                    borderRadius: BorderRadius.circular(60),
                  ),
                ),
              ),
            if (!slides)
              Positioned(
                right: 8,
                top: 8,
                child: _TemplateTypeBadge(type: template.type, compact: true),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (slides)
                    Text(
                      template.id == 'business-presentation'
                          ? 'Presentation'
                          : template.category,
                      style: TextStyle(
                        color: template.id == 'business-presentation'
                            ? Colors.white.withValues(alpha: .9)
                            : color,
                        fontSize: 8,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  const Spacer(),
                  Text(
                    title,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: template.id == 'business-presentation'
                          ? Colors.white
                          : Theme.of(context).colorScheme.onSurface,
                      fontSize: template.id == 'business-presentation'
                          ? 18
                          : 15,
                      fontWeight: FontWeight.w600,
                      height: 1.05,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    template.previewLines.length > 1
                        ? template.previewLines[1]
                        : template.extension.toUpperCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: template.id == 'business-presentation'
                          ? Colors.white.withValues(alpha: .85)
                          : color.withValues(alpha: .72),
                      fontSize: 8,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TemplateTypeBadge extends StatelessWidget {
  const _TemplateTypeBadge({required this.type, this.compact = false});

  final DocumentFileType type;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = _templateColor(type).resolve(Theme.of(context).colorScheme);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 8,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        type.extension.toUpperCase(),
        style: TextStyle(
          color: color,
          fontSize: compact ? 9 : 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

DocumentSemanticColor _templateColor(DocumentFileType type) => switch (type) {
  DocumentFileType.docx => DocumentSemanticColor.word,
  DocumentFileType.xlsx => DocumentSemanticColor.sheet,
  DocumentFileType.pptx => DocumentSemanticColor.slide,
  _ => DocumentSemanticColor.pdf,
};

class _DocumentTypeIcon extends StatelessWidget {
  const _DocumentTypeIcon(this.type, {this.size = 30});

  final DocumentFileType type;
  final double size;

  @override
  Widget build(BuildContext context) {
    final semantic = switch (type) {
      DocumentFileType.docx => DocumentSemanticColor.word,
      DocumentFileType.xlsx => DocumentSemanticColor.sheet,
      DocumentFileType.pptx => DocumentSemanticColor.slide,
      DocumentFileType.pdf => DocumentSemanticColor.pdf,
      DocumentFileType.image => DocumentSemanticColor.image,
      DocumentFileType.zip ||
      DocumentFileType.unknown => DocumentSemanticColor.unknown,
    };
    return DocumentTypeBadge(type: semantic, size: size);
  }
}
