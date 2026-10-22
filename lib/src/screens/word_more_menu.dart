import 'package:flutter/material.dart';
import 'word_ui_tokens.dart';
import '../l10n/word_localizations.dart';

class WordMoreMenu extends StatelessWidget {
  const WordMoreMenu({super.key, required this.onAction, this.canSave = true});

  final bool canSave;
  final ValueChanged<String> onAction;

  static Future<String?> show(BuildContext context, {bool canSave = true}) {
    return showGeneralDialog<String>(
      context: context,
      requestFocus: false,
      barrierDismissible: true,
      barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
      barrierColor: Colors.black.withValues(alpha: 0.15),
      transitionDuration: WordUi.motion(context),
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
                  canSave: canSave,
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
        color: WordUi.surface(context),
        borderRadius: BorderRadius.circular(16),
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
              wordStrings(context).wordSave,
              Icons.save_outlined,
              'save',
              enabled: canSave,
            ),
            _divider(),
            _buildItem(
              context,
              wordStrings(context).wordSaveAs,
              Icons.file_upload_outlined,
              'saveAs',
            ),
            _divider(),
            _buildItem(
              context,
              wordStrings(context).wordConvert,
              Icons.picture_as_pdf_outlined,
              'convert',
            ),
            _divider(),
            _buildItem(
              context,
              WordLocalizations.of(context).wordGoToPageTitle,
              Icons.login_outlined,
              'page',
            ),
            _divider(),
            _buildItem(
              context,
              wordStrings(context).wordPrint,
              Icons.print_outlined,
              'print',
            ),
            _divider(),
            _buildItem(
              context,
              WordLocalizations.of(context).wordMedia('downloadDocx'),
              Icons.download_outlined,
              'download',
            ),
            _divider(),
            _buildItem(
              context,
              wordStrings(context).wordShareDocx,
              Icons.ios_share_outlined,
              'share',
            ),
            _divider(),
            _buildItem(
              context,
              wordStrings(context).wordInfo,
              Icons.info_outline,
              'info',
            ),
            _divider(),
            _buildItem(
              context,
              wordStrings(context).wordDelete,
              Icons.delete_outline,
              'delete',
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
    bool isDestructive = false,
    bool enabled = true,
  }) {
    final color = !enabled
        ? Colors.grey
        : isDestructive
        ? const Color(0xFFEF4444)
        : Theme.of(context).colorScheme.onSurface;
    return InkWell(
      onTap: enabled ? () => onAction(value) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w400,
                  color: color,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Icon(icon, size: 20, color: color),
          ],
        ),
      ),
    );
  }
}
