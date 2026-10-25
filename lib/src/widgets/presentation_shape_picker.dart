import 'package:flutter/material.dart';
import 'package:document_app/design_system/design_system.dart';
import '../l10n/app_localizations.dart';

Future<String?> showPresentationShapePicker(BuildContext context) {
  final l = AppLocalizations.of(context);
  final shapes = <(String, String, IconData, String)>[
    (
      'Diamond',
      l.shapeDiamond,
      Icons.diamond_rounded,
      'assets/icons/pptx_editor/shapes/shape-diamond.svg',
    ),
    (
      'Round speech bubble',
      l.shapeRoundBubble,
      Icons.chat_bubble_rounded,
      'assets/icons/pptx_editor/shapes/shape-chat-round.svg',
    ),
    (
      'Rectangle speech bubble',
      l.shapeRectBubble,
      Icons.chat_rounded,
      'assets/icons/pptx_editor/shapes/shape-chat-rect.svg',
    ),
    (
      'Pentagon',
      l.shapePentagon,
      Icons.pentagon_rounded,
      'assets/icons/pptx_editor/shapes/shape-pentagon.svg',
    ),
    (
      'Star',
      l.shapeStar,
      Icons.star_rounded,
      'assets/icons/pptx_editor/shapes/shape-star.svg',
    ),
    (
      'Circle',
      l.shapeCircle,
      Icons.circle_rounded,
      'assets/icons/pptx_editor/shapes/shape-circle.svg',
    ),
    (
      'Triangle',
      l.shapeTriangle,
      Icons.change_history_rounded,
      'assets/icons/pptx_editor/shapes/shape-triangle.svg',
    ),
    (
      'Arrow',
      l.shapeArrow,
      Icons.arrow_forward_rounded,
      'assets/icons/pptx_editor/shapes/shape-arrow-right.svg',
    ),
    (
      'Double arrow',
      l.shapeDoubleArrow,
      Icons.swap_horiz_rounded,
      'assets/icons/pptx_editor/shapes/shape-arrow-bidirectional.svg',
    ),
    (
      'Text box',
      l.shapeTextBox,
      Icons.text_fields_rounded,
      'assets/icons/pptx_editor/shapes/shape-placeholder.svg',
    ),
    (
      'Line',
      l.shapeLine,
      Icons.horizontal_rule_rounded,
      'assets/icons/pptx_editor/shapes/shape-line.svg',
    ),
    (
      'Arrow line',
      l.shapeArrowLine,
      Icons.trending_flat_rounded,
      'assets/icons/pptx_editor/shapes/shape-arrow-diagonal.svg',
    ),
    (
      'Square',
      l.shapeSquare,
      Icons.square_rounded,
      'assets/icons/pptx_editor/shapes/shape-square.svg',
    ),
    (
      'Rounded rectangle',
      l.shapeRoundRect,
      Icons.rounded_corner_rounded,
      'assets/icons/pptx_editor/shapes/shape-rounded-square.svg',
    ),
  ];
  return showModalBottomSheet<String>(
    context: context,
    sheetAnimationStyle: AppMotion.sheet(context),
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      final scale = MediaQuery.textScalerOf(context).scale(1);
      return SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .65,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  l.uiInsertShape,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.all(16),
                  gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 170 * scale,
                    mainAxisExtent: 60 + 56 * scale,
                    crossAxisSpacing: 8,
                    mainAxisSpacing: 8,
                  ),
                  itemCount: shapes.length,
                  itemBuilder: (context, index) {
                    final shape = shapes[index];
                    return Material(
                      color: Theme.of(
                        context,
                      ).colorScheme.surfaceContainerHighest,
                      borderRadius: AppRadius.badge,
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => Navigator.pop(context, shape.$1),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AppIconifyMaterial(
                                shape.$3,
                                size: 24,
                                assetPath: shape.$4,
                              ),
                              const SizedBox(height: 8),
                              Text(shape.$2, textAlign: TextAlign.center),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
