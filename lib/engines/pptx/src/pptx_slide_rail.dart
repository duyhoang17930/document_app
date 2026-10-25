part of 'pptx_engine.dart';

class _PresentationSlideRail extends StatelessWidget {
  const _PresentationSlideRail({
    required this.controller,
    required this.document,
    required this.parts,
    required this.selectedPart,
    required this.slideRatio,
    required this.onSelect,
    required this.onClose,
  });

  final ScrollController controller;
  final PresentationDocument document;
  final List<String> parts;
  final String? selectedPart;
  final double slideRatio;
  final ValueChanged<String> onSelect;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surface,
    elevation: 8,
    child: Column(
      children: [
        SizedBox(
          height: 42,
          child: Row(
            children: [
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  AppLocalizations.of(context).uiSlides,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
              IconButton(
                key: const ValueKey('pptx-slide-rail-close'),
                onPressed: onClose,
                icon: const Icon(Icons.close, size: 18),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            controller: controller,
            itemCount: parts.length,
            itemExtent: 82,
            padding: const EdgeInsets.symmetric(vertical: 4),
            itemBuilder: (context, index) {
              final part = parts[index];
              final selected = part == selectedPart;
              final active = Theme.of(context).colorScheme.primary;
              return InkWell(
                key: ValueKey('pptx-slide-preview-${index + 1}'),
                onTap: () => onSelect(part),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 3, 8, 5),
                  child: Column(
                    children: [
                      Expanded(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(
                              color: selected
                                  ? active
                                  : const Color(0xFFD1D1D1),
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(1),
                            child: ClipRect(
                              child: AspectRatio(
                                aspectRatio: slideRatio,
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.surface,
                                  ),
                                  child: IgnorePointer(
                                    child: SlideCanvas(
                                      document: document,
                                      selectedSlide: part,
                                      thumbnailSlide: part,
                                      readOnly: true,
                                      compact: true,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 12,
                        child: Text(
                          '${index + 1}',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _PptxPicture extends StatelessWidget {
  const _PptxPicture({
    required this.bytes,
    this.isSvg = false,
    required this.cropLeft,
    required this.cropTop,
    required this.cropRight,
    required this.cropBottom,
  });

  final Uint8List bytes;
  final bool isSvg;
  final double cropLeft, cropTop, cropRight, cropBottom;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final height = constraints.maxHeight;
      final pixelRatio = MediaQuery.devicePixelRatioOf(context);
      final visibleWidth = (1 - cropLeft - cropRight).clamp(.02, 1.0);
      final visibleHeight = (1 - cropTop - cropBottom).clamp(.02, 1.0);
      final imageWidth = width / visibleWidth;
      final imageHeight = height / visibleHeight;
      final horizontalCrop = cropLeft + cropRight;
      final verticalCrop = cropTop + cropBottom;
      final alignmentX = horizontalCrop == 0
          ? 0.0
          : (2 * cropLeft / horizontalCrop) - 1;
      final alignmentY = verticalCrop == 0
          ? 0.0
          : (2 * cropTop / verticalCrop) - 1;
      return ClipRect(
        child: OverflowBox(
          alignment: Alignment(alignmentX, alignmentY),
          minWidth: imageWidth,
          maxWidth: imageWidth,
          minHeight: imageHeight,
          maxHeight: imageHeight,
          child: isSvg
              ? SvgPicture.memory(
                  bytes,
                  width: imageWidth,
                  height: imageHeight,
                  fit: BoxFit.fill,
                  placeholderBuilder: (_) => const Center(
                    child: SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              : Image.memory(
                  bytes,
                  width: imageWidth,
                  height: imageHeight,
                  cacheWidth: (imageWidth * pixelRatio)
                      .round()
                      .clamp(1, 2048)
                      .toInt(),
                  cacheHeight: (imageHeight * pixelRatio)
                      .round()
                      .clamp(1, 2048)
                      .toInt(),
                  fit: BoxFit.fill,
                  filterQuality: FilterQuality.medium,
                  gaplessPlayback: true,
                  frameBuilder: (context, child, frame, synchronousLoad) =>
                      frame != null || synchronousLoad
                      ? child
                      : const Center(
                          child: SizedBox.square(
                            dimension: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        ),
                  errorBuilder: (_, _, _) =>
                      const AppIconifyMaterial(Icons.broken_image_rounded),
                ),
        ),
      );
    },
  );
}

PresentationDocument _decodePresentation(Uint8List bytes) {
  final watch = Stopwatch()..start();
  final document = PresentationDocument(OoxmlPackage.open(bytes));
  if (kDebugMode) {
    debugPrint(
      '[PptxOpen] package-decoded elapsedMs=${watch.elapsedMilliseconds}',
    );
  }
  document.prepareInitialPreview();
  if (kDebugMode) {
    debugPrint(
      '[PptxOpen] first-slide-prepared elapsedMs=${watch.elapsedMilliseconds}',
    );
  }
  return document;
}
