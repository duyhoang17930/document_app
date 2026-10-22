export 'word_drawing_overlay.dart';
export 'package:document_app/engines/docx/src/drawing/word_drawing_model.dart';
import 'dart:math' as math;
import 'package:document_app/design_system/design_system.dart';
import '../l10n/app_localizations.dart';
import '../l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:document_app/engines/docx/engine_docx.dart'
    show wordTableActions;
import '../l10n/word_localizations.dart';
import 'word_popup_theme.dart';
import 'word_review_panel.dart' show reviewStrings;
import 'word_editor_assets.dart';

part 'word_editor_edit_controls.dart';
part 'word_editor_drawing_review_controls.dart';

class WordAppBar extends StatelessWidget implements PreferredSizeWidget {
  const WordAppBar({
    super.key,
    required this.mode,
    this.modes = const ['Edit', 'Insert', 'Draw', 'Review'],
    required this.onBack,
    required this.canUndo,
    required this.canRedo,
    required this.onUndo,
    required this.onRedo,
    this.onSelectMode,
    this.onModeChanged,
    required this.onToggleFit,
    required this.onMore,
    required this.documentName,
    required this.hasUnsavedChanges,
    this.isSaving = false,
    this.textScale = 1,
    this.isEditingBlocked = false,
  });

  final String mode;
  final List<String> modes;
  final VoidCallback onBack;
  final bool canUndo;
  final bool canRedo;
  final VoidCallback? onUndo;
  final VoidCallback? onRedo;
  final VoidCallback? onSelectMode;
  final ValueChanged<String>? onModeChanged;
  final VoidCallback onToggleFit;
  final VoidCallback onMore;
  final String documentName;
  final bool hasUnsavedChanges;
  final bool isSaving;
  final double textScale;
  final bool isEditingBlocked;

  @override
  Size get preferredSize =>
      Size.fromHeight(EditorChromeHeader.height(textScale));

  static IconData modeIcon(String m) => switch (m) {
    'Edit' => Icons.edit_rounded,
    'Insert' => Icons.add_circle_outline_rounded,
    'Draw' => Icons.brush_rounded,
    'Review' => Icons.rate_review_rounded,
    _ => Icons.widgets_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final strings = WordLocalizations.of(context);
    final l =
        Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        AppLocalizationsEn();
    return EditorChromeHeader(
      family: DocumentSemanticColor.word,
      toolbarAssetRoot: WordEditorAssets.toolbarRoot,
      toolbarViewAssetName: 'select-format',
      textScale: textScale,
      documentName: documentName,
      status: hasUnsavedChanges ? l.unsavedChanges : l.savedLocally,
      doneLabel: l.done,
      undoLabel: l.editorUndo,
      redoLabel: l.editorRedo,
      moreLabel: l.more,
      viewLabel: strings.wordUi('viewMode'),
      busy: isSaving,
      onDone: onBack,
      onUndo: canUndo && !isEditingBlocked ? onUndo : null,
      onRedo: canRedo && !isEditingBlocked ? onRedo : null,
      onView: isEditingBlocked ? null : onToggleFit,
      onMore: onMore,
      modePicker: EditorModePicker<String>(
        value: mode,
        values: modes,
        label: strings.wordMode,
        tooltip: strings.wordUi('chooseMode'),
        onChanged: isSaving || isEditingBlocked ? null : onModeChanged,
        dropdownAssetPath: WordEditorAssets.toolbar('topbar-dropdown-chevron'),
      ),
    );
  }
}

/// The anchored popup menu shown when tapping `...` in top right (word_menu_1.jpg).
class WordMoreMenu extends StatelessWidget {
  const WordMoreMenu({super.key, required this.onAction});

  final ValueChanged<String> onAction;

  static Future<String?> show(BuildContext context) {
    return showGeneralDialog<String>(
      context: context,
      requestFocus: false,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black.withValues(alpha: 0.15),
      transitionDuration: AppMotion.resolve(context, AppMotion.enter),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final top =
            MediaQuery.of(dialogContext).padding.top + kToolbarHeight - 4;
        return Stack(
          children: [
            Positioned(
              top: top,
              right: 12,
              child: Material(
                color: Colors.transparent,
                child: WordMoreMenu(
                  onAction: (action) => Navigator.pop(dialogContext, action),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = WordLocalizations.of(context);
    return Container(
      width: 236,
      constraints: BoxConstraints(
        maxHeight:
            (MediaQuery.sizeOf(context).height -
                    MediaQuery.viewInsetsOf(context).bottom -
                    MediaQuery.paddingOf(context).top -
                    kToolbarHeight -
                    16)
                .clamp(0.0, 560.0)
                .toDouble(),
      ),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: AppRadius.menu,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildItem(
              context,
              strings.wordUi('viewMode'),
              Icons.fit_screen_rounded,
              'view',
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('save'),
              Icons.file_download_rounded,
              'save',
              assetPath: WordEditorAssets.menu('menu-save'),
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('saveAs'),
              Icons.file_upload_rounded,
              'saveAs',
              assetPath: WordEditorAssets.menu('menu-save-as'),
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('convertPdf'),
              Icons.picture_as_pdf_rounded,
              'convert',
              assetPath: WordEditorAssets.menu('menu-export-pdf'),
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('goToPage'),
              Icons.login_rounded,
              'page',
              assetPath: WordEditorAssets.menu('menu-go-to-page'),
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('print'),
              Icons.print_rounded,
              'print',
              assetPath: WordEditorAssets.menu('menu-print'),
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordMedia('downloadDocx'),
              Icons.download_rounded,
              'download',
              assetPath: WordEditorAssets.menu('menu-save-as'),
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('share'),
              Icons.ios_share_rounded,
              'share',
              assetPath: WordEditorAssets.menu('menu-share'),
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('fileInfo'),
              Icons.info_outline_rounded,
              'info',
              assetPath: WordEditorAssets.menu('menu-file-info'),
            ),
            _divider(),
            _buildItem(
              context,
              strings.wordUi('delete'),
              Icons.delete_outline_rounded,
              'delete',
              assetPath: WordEditorAssets.menu('menu-delete'),
              isDestructive: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _divider() =>
      const Divider(height: 1, thickness: 0.5, color: Color(0xFFEEEEEE));

  Widget _buildItem(
    BuildContext context,
    String title,
    IconData icon,
    String value, {
    String? assetPath,
    bool isDestructive = false,
  }) {
    return EditorMenuRow(
      label: title,
      icon: icon,
      assetPath: assetPath,
      destructive: isDestructive,
      onTap: () => onAction(value),
    );
  }
}

/// 2-row formatting toolbar for "Chỉnh sửa" mode (word_edit.jpg, word_edit_2.jpg).
