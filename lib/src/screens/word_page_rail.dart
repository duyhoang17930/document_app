import 'package:flutter/material.dart';
import 'dart:typed_data';
import 'package:document_app/engines/docx/src/drawing/word_drawing_model.dart';
import '../l10n/word_localizations.dart';
import 'word_asset_icon.dart';
import 'word_ui_tokens.dart';

class WordPageRail extends StatefulWidget {
  const WordPageRail({
    super.key,
    required this.current,
    required this.total,
    required this.texts,
    required this.onPage,
    required this.onClose,
    this.onFirstPage,
    this.onLastPage,
    this.isReflow = false,
    this.onToggleReflow,
    this.strokes = const [],
    this.anchors = const [],
    this.images = const {},
    this.useImages = false,
    this.imagesFailed = false,
  });
  final int current, total;
  final List<String> texts;
  final List<WordDrawingStroke> strokes;
  final List<WordDrawingAnchor> anchors;
  final Map<int, Uint8List> images;
  final bool useImages;
  final bool imagesFailed;
  final ValueChanged<int> onPage;
  final VoidCallback onClose;
  final VoidCallback? onFirstPage;
  final VoidCallback? onLastPage;
  final bool isReflow;
  final VoidCallback? onToggleReflow;

  @override
  State<WordPageRail> createState() => _WordPageRailState();
}

class _WordPageRailState extends State<WordPageRail> {
  final _scrollController = ScrollController();
  final GlobalKey _menuButtonKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _revealCurrentPage();
  }

  @override
  void didUpdateWidget(WordPageRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.current != widget.current ||
        oldWidget.total != widget.total) {
      _revealCurrentPage();
    }
  }

  void _revealCurrentPage() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients || widget.total < 1) return;
      final position = _scrollController.position;
      final top = (widget.current.clamp(1, widget.total) - 1) * 68.0 + 6;
      final bottom = top + 60;
      final target = top < position.pixels
          ? top
          : bottom > position.pixels + position.viewportDimension
          ? bottom - position.viewportDimension
          : position.pixels;
      _scrollController.jumpTo(target.clamp(0.0, position.maxScrollExtent));
    });
  }

  void _showNavigationMenu(BuildContext anchorContext) {
    final renderBox = anchorContext.findRenderObject() as RenderBox?;
    final offset = renderBox?.localToGlobal(Offset.zero) ?? Offset.zero;
    final top = offset.dy + (renderBox?.size.height ?? 36) + 4;

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'WordPageNavigationMenu',
      barrierColor: Colors.black.withValues(alpha: 0.05),
      transitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (ctx, anim1, anim2) {
        return Stack(
          children: [
            Positioned(
              top: top,
              right: 68,
              child: Material(
                color: Colors.transparent,
                child: _WordPageRailMenuCard(
                  isReflow: widget.isReflow,
                  onFirstPage: () {
                    Navigator.of(ctx).pop();
                    if (widget.onFirstPage != null) {
                      widget.onFirstPage!();
                    } else {
                      widget.onPage(1);
                    }
                  },
                  onLastPage: () {
                    Navigator.of(ctx).pop();
                    if (widget.onLastPage != null) {
                      widget.onLastPage!();
                    } else {
                      widget.onPage(widget.total);
                    }
                  },
                  onToggleReflow: () {
                    Navigator.of(ctx).pop();
                    widget.onToggleReflow?.call();
                  },
                ),
              ),
            ),
          ],
        );
      },
      transitionBuilder: (ctx, anim1, anim2, child) {
        final curved = CurvedAnimation(
          parent: anim1,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.95, end: 1.0).animate(curved),
            alignment: Alignment.topRight,
            child: child,
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
    key: const ValueKey('word-page-rail'),
    width: 60,
    color: const Color(0xFFE5E5E5),
    child: Column(
      children: [
        Container(
          key: _menuButtonKey,
          height: 36,
          color: Colors.white,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              key: const ValueKey('word-page-rail-menu-button'),
              onTap: () => _showNavigationMenu(_menuButtonKey.currentContext ?? context),
              child: Center(
                child: WordAssetIcon(
                  'home/filter-sort',
                  color: WordUi.activeColor(context),
                  size: 20,
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            itemCount: widget.total,
            itemExtent: 68,
            padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
            itemBuilder: (context, index) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Tooltip(
                message: WordLocalizations.of(context).wordPageLabel(index + 1),
                child: Semantics(
                  selected: widget.current == index + 1,
                  button: true,
                  child: InkWell(
                    key: ValueKey('word-page-tile-${index + 1}'),
                    onTap: () => widget.onPage(index + 1),
                    child: Container(
                      height: 60,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(
                          color: widget.current == index + 1
                              ? WordUi.activeColor(context)
                              : const Color(0xFFD1D1D1),
                          width: widget.current == index + 1 ? 2 : 1,
                        ),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Stack(
                        children: [
                          if (widget.images[index + 1] case final image?)
                            Positioned.fill(
                              child: Image.memory(
                                image,
                                key: ValueKey('word-page-image-${index + 1}'),
                                fit: BoxFit.contain,
                                gaplessPlayback: true,
                                filterQuality: FilterQuality.medium,
                              ),
                            )
                          else if (widget.useImages && widget.imagesFailed)
                            const Center(
                              child: WordAssetIcon(
                                'word_editor/view/preview',
                                size: 16,
                              ),
                            )
                          else if (widget.useImages)
                            const Center(
                              child: SizedBox.square(
                                dimension: 12,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1,
                                ),
                              ),
                            )
                          else ...[
                            Positioned.fill(
                              child: Padding(
                                padding: const EdgeInsets.all(4),
                                child: ClipRect(
                                  child: Text(
                                    index < widget.texts.length
                                        ? widget.texts[index]
                                        : '',
                                    maxLines: 22,
                                    overflow: TextOverflow.clip,
                                    style: const TextStyle(
                                      color: Colors.black87,
                                      fontSize: 2,
                                      height: 1.25,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned.fill(
                              child: ClipRect(
                                child: CustomPaint(
                                  painter: _PageInkPreview(
                                    index,
                                    widget.strokes,
                                    widget.anchors,
                                  ),
                                ),
                              ),
                            ),
                          ],
                          Positioned(
                            right: 2,
                            bottom: 1,
                            child: Text(
                              '${index + 1}',
                              style: const TextStyle(
                                color: Colors.black,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: IconButton(
            key: const ValueKey('word-page-rail-close'),
            tooltip: WordLocalizations.of(context).close,
            onPressed: widget.onClose,
            icon: const WordAssetIcon(
              'word_editor/view/page-rail-close',
              size: 24,
              preserveColors: true,
            ),
          ),
        ),
      ],
    ),
  );
}

class _PageInkPreview extends CustomPainter {
  const _PageInkPreview(this.page, this.strokes, this.anchors);
  final int page;
  final List<WordDrawingStroke> strokes;
  final List<WordDrawingAnchor> anchors;
  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      final anchor = anchors
          .where(
            (a) =>
                a.page == page &&
                a.id == stroke.paragraph &&
                a.position == stroke.position &&
                a.pageBounds != null,
          )
          .firstOrNull;
      final bounds = anchor?.pageBounds;
      if (anchor == null ||
          bounds == null ||
          bounds.width <= 0 ||
          bounds.height <= 0 ||
          stroke.points.isEmpty) {
        continue;
      }
      final path = Path();
      for (var i = 0; i < stroke.points.length; i++) {
        final point = stroke.points[i];
        final x =
            (anchor.bounds.left + point.dx * anchor.scale - bounds.left) /
            bounds.width *
            size.width;
        final y =
            (anchor.bounds.top + point.dy * anchor.scale - bounds.top) /
            bounds.height *
            size.height;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = stroke.color
          ..strokeWidth =
              (stroke.strokeWidth * anchor.scale * size.width / bounds.width)
                  .clamp(.5, 3)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(_PageInkPreview oldDelegate) => true;
}

class _WordPageRailMenuCard extends StatelessWidget {
  const _WordPageRailMenuCard({
    required this.isReflow,
    required this.onFirstPage,
    required this.onLastPage,
    required this.onToggleReflow,
  });

  final bool isReflow;
  final VoidCallback onFirstPage;
  final VoidCallback onLastPage;
  final VoidCallback onToggleReflow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 236,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 6,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _item(
              context,
              title: 'Trang đầu tiên',
              icon: Icons.arrow_upward_rounded,
              onTap: onFirstPage,
            ),
            const Divider(height: 1, thickness: 1, color: Color(0xFFE5E7EB)),
            _item(
              context,
              title: 'Trang Cuối',
              icon: Icons.arrow_downward_rounded,
              onTap: onLastPage,
            ),
            const Divider(height: 1, thickness: 1, color: Color(0xFFE5E7EB)),
            _item(
              context,
              title: 'Định dạng lại: ${isReflow ? 'Bật' : 'Tắt'}',
              icon: Icons.keyboard_return_rounded,
              onTap: onToggleReflow,
            ),
          ],
        ),
      ),
    );
  }

  Widget _item(
    BuildContext context, {
    required String title,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        child: Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontFamily: 'SFProText',
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                  color: Color(0xFF1F2937),
                  letterSpacing: -0.2,
                ),
              ),
            ),
            Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFF2C2C2E), width: 1.5),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Center(
                child: Icon(
                  icon,
                  size: 16,
                  color: const Color(0xFF2C2C2E),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}