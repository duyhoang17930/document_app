import '../app_iconify.dart';
import 'package:flutter/material.dart';
import '../../theme/app_theme.dart';
import '../../theme/document_colors.dart';

/// Presentation only. Callers own document lifecycle and dirty-exit behavior.
class EditorChromeHeader extends StatelessWidget
    implements PreferredSizeWidget {
  const EditorChromeHeader({
    required this.family,
    required this.modePicker,
    required this.documentName,
    required this.status,
    required this.doneLabel,
    required this.undoLabel,
    required this.redoLabel,
    required this.moreLabel,
    required this.viewLabel,
    required this.onDone,
    required this.onUndo,
    required this.onRedo,
    required this.onMore,
    this.onView,
    this.busy = false,
    this.textScale = 1,
    this.toolbarAssetRoot,
    this.toolbarViewAssetName,
    super.key,
  });
  final DocumentSemanticColor family;
  final Widget modePicker;
  final String documentName,
      status,
      doneLabel,
      undoLabel,
      redoLabel,
      moreLabel,
      viewLabel;
  final VoidCallback? onDone, onUndo, onRedo, onMore, onView;
  final bool busy;
  final double textScale;
  final String? toolbarAssetRoot;
  final String? toolbarViewAssetName;

  static double height(double scale) =>
      56 + 34 * scale + (scale > 1.3 ? 56 * scale : 0);
  @override
  Size get preferredSize => Size.fromHeight(height(textScale));

  @override
  Widget build(BuildContext context) {
    final expanded = textScale > 1.3;
    return Material(
      color: family.editorHeader(Theme.of(context).colorScheme),
      child: SafeArea(
        bottom: false,
        child: IconButtonTheme(
          data: IconButtonThemeData(
            style: IconButton.styleFrom(
              foregroundColor: family.onEditorHeader,
              disabledForegroundColor: family.onEditorHeader.withValues(
                alpha: .45,
              ),
              minimumSize: const Size(48, 48),
            ),
          ),
          child: Column(
            children: [
              SizedBox(
                height: 56,
                child: Row(
                  children: [
                    _button(
                      'done',
                      doneLabel,
                      Icons.check_rounded,
                      onDone,
                      assetPath: _toolbarAsset('topbar-check'),
                    ),
                    _button(
                      'undo',
                      undoLabel,
                      Icons.undo_rounded,
                      onUndo,
                      assetPath: _toolbarAsset('topbar-undo'),
                    ),
                    _button(
                      'redo',
                      redoLabel,
                      Icons.redo_rounded,
                      onRedo,
                      assetPath: _toolbarAsset('topbar-redo'),
                    ),
                    if (!expanded)
                      Expanded(child: modePicker)
                    else
                      const Spacer(),
                    if (MediaQuery.sizeOf(context).width >= 600 &&
                        onView != null)
                      _button(
                        'view',
                        viewLabel,
                        Icons.fit_screen_rounded,
                        onView,
                        assetPath: _toolbarAsset(toolbarViewAssetName),
                      ),
                    _button(
                      'more',
                      moreLabel,
                      Icons.more_horiz_rounded,
                      onMore,
                      assetPath: _toolbarAsset('topbar-more-horizontal'),
                    ),
                  ],
                ),
              ),
              if (expanded)
                SizedBox(
                  height: 56 * textScale,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 4,
                    ),
                    child: modePicker,
                  ),
                ),
              SizedBox(
                height: 34 * textScale,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Tooltip(
                    message: '$documentName — $status',
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            documentName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: EditorTypography.caption.copyWith(
                              color: family.onEditorHeader,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (busy)
                          const SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                        Flexible(
                          child: Text(
                            status,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: EditorTypography.caption.copyWith(
                              color: family.onEditorHeader,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _button(
    String id,
    String label,
    IconData icon,
    VoidCallback? callback, {
    String? assetPath,
  }) => IconButton(
    key: ValueKey('editor-$id'),
    tooltip: label,
    onPressed: busy ? null : callback,
    icon: AppIconifyMaterial(
      icon,
      size: EditorGeometry.icon,
      assetPath: assetPath,
    ),
  );

  String? _toolbarAsset(String? name) =>
      toolbarAssetRoot == null || name == null
      ? null
      : '$toolbarAssetRoot/$name.svg';
}
