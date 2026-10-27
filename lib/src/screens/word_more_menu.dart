import 'package:flutter/material.dart';
import 'word_ui_tokens.dart';
import 'word_asset_icon.dart';
import '../l10n/word_localizations.dart';

class WordMoreMenu extends StatelessWidget {
  const WordMoreMenu({
    super.key,
    required this.onAction,
    this.canSave = true,
    this.showPageRailToggle = false,
  });

  final bool canSave;
  final bool showPageRailToggle;
  final ValueChanged<String> onAction;

  static Future<String?> show(
    BuildContext context, {
    bool canSave = true,
    bool showPageRailToggle = false,
  }) {
    return showGeneralDialog<String>(
      context: context,
      requestFocus: false,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black.withValues(alpha: 0.03),
      transitionDuration: WordUi.motion(context),
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        final top =
            MediaQuery.of(dialogContext).padding.top + kToolbarHeight + 2;
        return Stack(
          children: [
            Positioned(
              top: top,
              right: 14,
              child: Material(
                color: Colors.transparent,
                child: WordMoreMenu(
                  canSave: canSave,
                  showPageRailToggle: showPageRailToggle,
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
    return Container(
      width: (MediaQuery.sizeOf(context).width * .53).clamp(208.0, 300.0),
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
        color: Theme.of(context).brightness == Brightness.light
            ? Colors.white.withValues(alpha: 0.94)
            : WordUi.surface(context),
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 24,
            spreadRadius: 1,
            offset: const Offset(0, 8),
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
              wordStrings(context).wordSave,
              'menu-save',
              'save',
              enabled: canSave,
            ),
            if (showPageRailToggle) ...[
              _divider(),
              _buildItem(
                context,
                WordLocalizations.of(context).wordPageNavigation,
                'menu-go-to-page',
                'pageRail',
              ),
            ],
            _divider(),
            _buildItem(
              context,
              wordStrings(context).wordSaveAs,
              'menu-save-as',
              'saveAs',
            ),
            _divider(),
            _buildItem(
              context,
              WordLocalizations.of(context).wordConvertToPdf,
              'menu-export-pdf',
              'convert',
            ),
            _divider(),
            _buildItem(
              context,
              WordLocalizations.of(context).wordGoToPageTitle,
              'menu-go-to-page',
              'page',
            ),
            _divider(),
            _buildItem(
              context,
              wordStrings(context).wordPrint,
              'menu-print',
              'print',
            ),
            _divider(),
            _buildItem(
              context,
              wordStrings(context).wordShare,
              'menu-share',
              'share',
            ),
            _divider(),
            _buildItem(
              context,
              WordLocalizations.of(context).wordFileInfo,
              'menu-file-info',
              'info',
            ),
            _divider(),
            _buildItem(
              context,
              wordStrings(context).wordDelete,
              'menu-delete',
              'delete',
              isDestructive: true,
            ),
          ],
        ),
      ),
    );
  }

  Widget _divider() =>
      const Divider(height: 1, thickness: 0.5, color: Color(0xFFD8D8DD));

  Widget _buildItem(
    BuildContext context,
    String title,
    String icon,
    String value, {
    bool isDestructive = false,
    bool enabled = true,
  }) {
    final color = !enabled
        ? Colors.grey
        : isDestructive
        ? const Color(0xFFFF453A)
        : Theme.of(context).colorScheme.onSurface;
    return InkWell(
      onTap: enabled ? () => onAction(value) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  title,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'SFProText',
                    fontSize: 15,
                    letterSpacing: 0,
                    fontWeight: FontWeight.w400,
                    color: color,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            WordAssetIcon(
              'word_editor/menu/$icon',
              size: 19,
              color: color,
              fitToBounds: true,
            ),
          ],
        ),
      ),
    );
  }
}
